// Test della logica indipendente dall'hardware: gira sul Mac con `make test`.
#include <cstdio>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <initializer_list>
#include "bypass.h"
#include "footswitch.h"
#include "encoder.h"
#include "ui/demo_setlist.h"
#include "ui/ui.h"

static int fails = 0;
#define CHECK(c)                                                    \
    do                                                              \
    {                                                               \
        if(!(c))                                                    \
        {                                                           \
            std::printf("FALLITO riga %d: %s\n", __LINE__, #c);     \
            fails++;                                                \
        }                                                           \
    } while(0)

using om::FsEvent;

static void TestFootswitch()
{
    om::FootswitchLogic f;
    // FS1: bypass alla pressione, niente al rilascio
    CHECK(f.Down(1, 0) == FsEvent::Bypass);
    CHECK(f.Up(1, 50) == FsEvent::None);
    // FS2 tap: NEXT al rilascio
    CHECK(f.Down(2, 100) == FsEvent::None);
    CHECK(f.Tick(500) == FsEvent::None);
    CHECK(f.Up(2, 650) == FsEvent::Next);
    // FS2 tenuto: PREV a 600 ms, una sola volta, niente NEXT al rilascio
    f.Down(2, 1000);
    CHECK(f.Tick(1599) == FsEvent::None);
    CHECK(f.Tick(1600) == FsEvent::Prev);
    CHECK(f.Tick(2500) == FsEvent::None);
    CHECK(f.Up(2, 3000) == FsEvent::None);
    // FS2 tenuto + FS1: scena, niente bypass, niente PREV/NEXT
    f.Down(2, 4000);
    CHECK(f.Down(1, 4100) == FsEvent::Scene);
    CHECK(f.Tick(5000) == FsEvent::None);
    CHECK(f.Up(1, 5100) == FsEvent::None);
    CHECK(f.Up(2, 5200) == FsEvent::None);
    // pressione ripetuta senza rilascio ignorata
    CHECK(f.Down(1, 6000) == FsEvent::Bypass);
    CHECK(f.Down(1, 6010) == FsEvent::None);
    f.Up(1, 6100);
}

static void TestDebouncer()
{
    om::Debouncer d;
    int edges = 0;
    // rimbalzi: 1 0 1 0 ... non devono generare eventi
    for(int i = 0; i < 20; i++)
        edges += d.Update(i % 2) != 0;
    CHECK(edges == 0);
    // pressione stabile: un solo fronte entro kStableMs letture
    int rises = 0;
    for(int i = 0; i < om::Debouncer::kStableMs; i++)
        rises += d.Update(true) == 1;
    CHECK(rises == 1 && d.Pressed());
    // un singolo disturbo durante la pressione non genera rilascio
    CHECK(d.Update(false) == 0 && d.Update(true) == 0 && d.Pressed());
}

static void TestBypass()
{
    const float sr = 48000.f;
    om::BypassSwitch b;
    b.Init(sr, 10.f, 15.f);
    CHECK(!b.RelayOn());
    b.Request(true);
    // subito relè ON e uscita muta per 10 ms
    float g = b.Process();
    CHECK(b.RelayOn() && g == 0.f);
    for(int i = 0; i < 479; i++)
        g = b.Process();
    CHECK(g == 0.f);
    // poi fade-in in ~15 ms
    for(int i = 0; i < 721; i++)
        g = b.Process();
    CHECK(g == 1.f && b.GetState() == om::BypassSwitch::State::Active);
    // verso bypass: il relè resta attivo durante il fade-out
    b.Request(false);
    g = b.Process();
    CHECK(b.RelayOn() && g < 1.f && g > 0.9f);
    for(int i = 0; i < 720; i++)
        g = b.Process();
    CHECK(!b.RelayOn() && g == 0.f);
    // cambio idea a metà fade: nessun salto di guadagno
    b.Request(true);
    for(int i = 0; i < 480 + 360; i++)
        g = b.Process();
    float before = g;
    b.Request(false);
    g = b.Process();
    CHECK(g < before && before - g < 0.01f);
}

// Somma i passi di una sequenza di stati "CLK DT" (es. "10") a partire da riposo (11).
static int Feed(om::QuadDecoder& q, std::initializer_list<const char*> states)
{
    int sum = 0;
    for(const char* st : states)
        sum += q.Update(st[0] == '1', st[1] == '1');
    return sum;
}

static void TestEncoder()
{
    om::QuadDecoder q;
    // scatto pulito orario e antiorario (sequenze reali dal log del banco)
    CHECK((Feed(q, {"10", "00", "01", "11"}) == 1));
    CHECK((Feed(q, {"01", "00", "10", "11"}) == -1));
    // rimbalzo a metà strada: avanti e indietro, poi lo scatto finisce
    CHECK((Feed(q, {"10", "00", "10", "00", "01", "11"}) == 1));
    // scatto iniziato e abbandonato: torna a riposo dallo stesso lato, nessun passo
    CHECK((Feed(q, {"10", "11"}) == 0));
    // salto non valido 00 -> 11 (rimbalzo sotto 1 ms): non chiude lo scatto
    CHECK((Feed(q, {"01", "00", "11"}) == 0));
    CHECK((Feed(q, {"10", "11"}) == -1));
    // 17:45:24 del log: rimbalzo 00 -> 01 -> 10 dentro uno scatto antiorario
    CHECK((Feed(q, {"01", "00", "01", "10", "11"}) == -1));
    // giro veloce orario, 10 scatti
    int sum = 0;
    for(int i = 0; i < 10; i++)
        sum += Feed(q, {"10", "00", "01", "11"});
    CHECK(sum == 10);
}

static void TestUi()
{
    using namespace om::ui;
    using om::FsEvent;
    static Song songs[kDemoCount];
    LoadDemoSetlist(songs);
    Ui       ui;
    uint32_t t = 0;
    ui.Init(songs, kDemoCount, t);
    // click singolo: si risolve dopo la finestra del doppio click
    auto click = [&]() {
        ui.EncClick(t);
        t += T::kDoubleClickMs + 50;
        ui.Tick(t);
    };
    auto dbl = [&]() {
        ui.EncClick(t);
        ui.EncClick(t + 120);
        t += T::kDoubleClickMs + 50;
        ui.Tick(t);
    };

    // LIVE: la rotazione regola il volume generale (1 dB a scatto, con limiti), resta in LIVE
    ui.EncRotate(+1, t);
    CHECK(ui.GetMode() == Mode::Live && ui.MasterDb() == 1);
    for(int i = 0; i < 100; i++)
        ui.EncRotate(+1, t);
    CHECK(ui.MasterDb() == T::kMasterMaxDb);
    CHECK(std::fabs(ui.MasterGain() - std::pow(10.f, T::kMasterMaxDb / 20.f)) < 1e-3f);
    for(int i = 0; i < 200; i++)
        ui.EncRotate(-1, t);
    CHECK(ui.MasterDb() == T::kMasterMinDb);
    for(int i = 0; i < -T::kMasterMinDb; i++)
        ui.EncRotate(+1, t);
    CHECK(ui.MasterDb() == 0 && ui.MasterGain() == 1.f);
    // il click durante la schermata del volume apre subito il BANCO
    // click → BANCO sul primo slot pieno; il giro passa da ESCI e torna allo slot 1
    click();
    CHECK(ui.GetMode() == Mode::Banco && ui.Selected() == 0);
    ui.EncRotate(-1, t);
    CHECK(ui.Selected() == Ui::kExit);
    ui.EncRotate(+1, t);
    CHECK(ui.Selected() == 0);
    // EFFETTO del CHORUS: ON/OFF spegne lo slot e segna "non salvato"
    click();
    CHECK(ui.GetMode() == Mode::Effetto && ui.Item() == 0);
    click();
    CHECK(!ui.Work()[0].on && ui.Dirty());
    // MANOPOLA su RATE (0.6 Hz, passo 0.05): uno scatto lento = un passo
    ui.EncRotate(+1, t);
    click();
    CHECK(ui.GetMode() == Mode::Knob);
    ui.EncRotate(+1, t += 500);
    CHECK(std::fabs(ui.Work()[0].p[0] - 0.65f) < 1e-4f);
    // veloce (< 30 ms tra gli scatti): 8 passi per scatto
    ui.EncRotate(+1, t += 10);
    CHECK(std::fabs(ui.Work()[0].p[0] - 1.05f) < 1e-4f);
    // mai oltre il massimo
    for(int i = 0; i < 100; i++)
        ui.EncRotate(+1, t += 10);
    CHECK(ui.Work()[0].p[0] == 5.f);
    click();
    CHECK(ui.GetMode() == Mode::Effetto);
    // ESCI dal BANCO con modifiche → SALVA → ANNULLA torna su ESCI
    ui.EncRotate(+10, t);  // ultima voce: ESCI
    click();
    CHECK(ui.GetMode() == Mode::Banco);
    ui.EncRotate(-1, t);  // slot 1 → ESCI
    CHECK(ui.Selected() == Ui::kExit);
    click();
    CHECK(ui.GetMode() == Mode::Salva);
    ui.EncRotate(+2, t);
    click();
    CHECK(ui.GetMode() == Mode::Banco && ui.Selected() == Ui::kExit);
    // SALVA scrive nel preset
    click();
    click();
    CHECK(ui.GetMode() == Mode::Live && !ui.Dirty() && !songs[0].slots[0].on);

    // slot vuoto → LISTA → RIVERBERO: CPU 10+4+4+18+18 = 54, entra
    click();
    ui.EncRotate(+3, t);  // slot 4, vuoto
    click();
    CHECK(ui.GetMode() == Mode::Lista);
    ui.EncRotate(+1, t);
    click();
    CHECK(ui.GetMode() == Mode::Effetto && ui.Work()[3].fx == FxById("REV") && ui.Work()[3].on);
    // costi presi dai moduli: il test non dipende dalle stime
    const int c_cho = Info(FxById("CHO")).cost, c_dly = Info(FxById("DLY")).cost;
    const int c_rev = Info(FxById("REV")).cost;
    CHECK(ui.Cpu() == T::kCpuBase + c_cho + c_dly + 2 * c_rev);
    // riempire di riverberi finché la CPU stimata non supera il 100 %: l'ultimo non entra
    int expect = ui.Cpu(), last_slot = 3;
    while(last_slot < 7 && expect + c_rev <= T::kCpuMax)
    {
        expect += c_rev;
        last_slot++;
    }
    for(int slot = 4; slot < 8; slot++)
    {
        ui.EncRotate(+10, t);
        click();  // ESCI → BANCO
        ui.EncRotate(+1, t);
        click();  // slot vuoto → LISTA
        ui.EncRotate(+1, t);
        click();  // RIVERBERO
    }
    CHECK(ui.Cpu() == expect && ui.GetMode() == Mode::Lista && ui.Work()[7].fx == kNoFx);
    CHECK(ui.Work()[last_slot].fx == FxById("REV"));

    // footswitch: NEXT scarta le modifiche, FS1 bypass, scena
    ui.OnFootswitch(FsEvent::Next, t);
    CHECK(ui.GetMode() == Mode::Live && ui.SongIndex() == 1 && !ui.Dirty());
    ui.OnFootswitch(FsEvent::Bypass, t);
    CHECK(ui.Bypassed());
    ui.OnFootswitch(FsEvent::Bypass, t);
    CHECK(!ui.Bypassed());
    ui.OnFootswitch(FsEvent::Scene, t);
    CHECK(ui.Scene() == 1);
    // brano 6: tutti gli effetti spenti = bypass automatico
    for(int i = 0; i < 4; i++)
        ui.OnFootswitch(FsEvent::Next, t);
    CHECK(ui.SongIndex() == 5 && ui.Bypassed());
    // la setlist è un anello: dopo l'ultimo torna il primo, prima del primo c'è l'ultimo
    for(int i = 0; i < 30; i++)
        ui.OnFootswitch(FsEvent::Next, t);
    CHECK(ui.SongIndex() == (5 + 30) % kDemoCount);
    while(ui.SongIndex() != 0)
        ui.OnFootswitch(FsEvent::Next, t);
    ui.OnFootswitch(FsEvent::Prev, t);
    CHECK(ui.SongIndex() == kDemoCount - 1);
    ui.OnFootswitch(FsEvent::Next, t);
    CHECK(ui.SongIndex() == 0);

    // doppio click = ESCI / ANNULLA del contesto
    ui.Init(songs, kDemoCount, t);
    click();  // LIVE → BANCO (subito)
    CHECK(ui.GetMode() == Mode::Banco);
    click();  // EFFETTO
    ui.EncRotate(+1, t);
    click();  // MANOPOLA
    CHECK(ui.GetMode() == Mode::Knob);
    dbl();
    CHECK(ui.GetMode() == Mode::Effetto);
    dbl();
    CHECK(ui.GetMode() == Mode::Banco);
    dbl();  // nessuna modifica: torna a LIVE
    CHECK(ui.GetMode() == Mode::Live);
    // con modifiche: BANCO → SALVA, e da SALVA doppio click = ANNULLA (torna su ESCI)
    click();
    click();
    click();  // ON/OFF
    CHECK(ui.Dirty());
    dbl();
    dbl();
    CHECK(ui.GetMode() == Mode::Salva);
    dbl();
    CHECK(ui.GetMode() == Mode::Banco && ui.Selected() == Ui::kExit);
    // LISTA: doppio click = ANNULLA, torna a EFFETTO su CAMBIA EFFETTO
    ui.EncRotate(+1, t);  // slot 1
    click();
    ui.EncRotate(+4, t);  // CAMBIA EFFETTO (CHORUS ha 3 parametri)
    click();
    CHECK(ui.GetMode() == Mode::Lista);
    dbl();
    CHECK(ui.GetMode() == Mode::Effetto && ui.Item() == 4);
    // due click lenti non sono un doppio click
    ui.EncClick(t);
    t += 400;
    ui.Tick(t);
    CHECK(ui.GetMode() == Mode::Lista);

    // testo dei valori come toFixed di JS
    char b[16];
    FormatValue(Info(FxById("CHO")).params[0], 0.6f, b, sizeof(b));
    CHECK(std::strcmp(b, "0.60") == 0);
    FormatValue(Info(FxById("REV")).params[0], 2.5f, b, sizeof(b));
    CHECK(std::strcmp(b, "2.5") == 0);
    FormatValue(Info(FxById("TRM")).params[2], 2, b, sizeof(b));
    CHECK(std::strcmp(b, "SQUARE") == 0);
}

int main()
{
    TestUi();
    TestEncoder();
    TestFootswitch();
    TestDebouncer();
    TestBypass();
    if(fails)
        return EXIT_FAILURE;
    std::printf("tutti i test superati\n");
    return 0;
}
