// Test del protocollo con l'app (src/link) e del formato della setlist in flash (src/store), sul Mac.
#include <cassert>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <vector>
#include "link/link.h"
#include "store/setlist_store.h"
#include "ui/demo_setlist.h"

using namespace om;
using Bytes = std::vector<uint8_t>;

static int fails = 0;
#define CHECK(c)                                                         \
    do                                                                   \
    {                                                                    \
        if(!(c))                                                         \
        {                                                                \
            printf("FALLITO %s:%d: %s\n", __FILE__, __LINE__, #c);       \
            fails++;                                                     \
        }                                                                \
    } while(0)

static std::vector<Bytes> sent;
static bool               Tx(const uint8_t* d, size_t n)
{
    sent.emplace_back(d, d + n);
    return true;
}
static int  saves = 0;
static bool Save()
{
    saves++;
    return true;
}

static ui::Setlist live, staging;
static ui::Ui      u;
static link::Link  lk;

static Bytes Frame(uint8_t cmd, uint8_t seq, const Bytes& data)
{
    uint8_t packed[600];
    size_t  pn = link::Pack7(data.data(), data.size(), packed);
    Bytes   body{1, cmd, seq};
    body.insert(body.end(), packed, packed + pn);
    uint8_t chk = 0;
    for(uint8_t b : body)
        chk ^= b;
    Bytes f{0xF0, 0x7D, 0x4F, 0x4D};
    f.insert(f.end(), body.begin(), body.end());
    f.push_back(chk & 0x7F);
    f.push_back(0xF7);
    return f;
}

struct Reply
{
    uint8_t cmd = 0, seq = 0;
    Bytes   data;
};
static Reply Decode(const Bytes& f)
{
    Reply r;
    r.cmd = f[5];
    r.seq = f[6];
    uint8_t out[600];
    int     n = link::Unpack7(f.data() + 7, f.size() - 9, out);
    r.data.assign(out, out + (n < 0 ? 0 : n));
    return r;
}

static Reply Ask(uint8_t cmd, const Bytes& data = {}, uint32_t now = 1000)
{
    sent.clear();
    for(uint8_t b : Frame(cmd, 5, data))
        lk.Feed(b, now);
    assert(sent.size() == 1);
    Reply r = Decode(sent[0]);
    CHECK(r.seq == 5);
    return r;
}

static void PutStr(Bytes& b, const char* s)
{
    b.push_back(uint8_t(strlen(s)));
    b.insert(b.end(), s, s + strlen(s));
}
static void PutF32(Bytes& b, float v)
{
    uint8_t x[4];
    memcpy(x, &v, 4);
    b.insert(b.end(), x, x + 4);
}

// brano con un tremolo nello slot 2
static Bytes SongMsg(int idx, const char* title, int bpm, const char* fx = "TRM", int np = 3, float rate = 7.3f)
{
    Bytes b{uint8_t(idx)};
    PutStr(b, title);
    b.push_back(uint8_t(bpm));
    b.push_back(uint8_t(bpm >> 8));
    b.push_back(8);
    for(int i = 0; i < 8; i++)
    {
        if(i != 2)
        {
            b.insert(b.end(), {0, 0, 0, 0, 0});
            continue;
        }
        b.insert(b.end(), fx, fx + 3);
        b.push_back(1);
        b.push_back(uint8_t(np));
        PutF32(b, rate);
        for(int k = 1; k < np; k++)
            PutF32(b, 0);
    }
    return b;
}

static void TestPack7()
{
    for(int n = 0; n < 30; n++)
    {
        uint8_t in[30], p[40], o[40];
        for(int i = 0; i < n; i++)
            in[i] = uint8_t(i * 37 + 200);
        const size_t pn = link::Pack7(in, size_t(n), p);
        CHECK(pn == size_t(n + (n + 6) / 7));
        for(size_t i = 0; i < pn; i++)
            CHECK(p[i] < 0x80);
        CHECK(link::Unpack7(p, pn, o) == n);
        CHECK(memcmp(in, o, size_t(n)) == 0);
    }
}

static void TestProtocol()
{
    ui::LoadDemoSetlist(live);
    u.Init(live.songs, live.count, 0);
    lk.Init(&live, &staging, &u, Tx, Save, "test");

    // HELLO (stesso esempio di PROTOCOLLO.md)
    sent.clear();
    for(uint8_t b : Bytes{0xF0, 0x7D, 0x4F, 0x4D, 0x01, 0x01, 0x01, 0x01, 0xF7})
        lk.Feed(b, 10);
    CHECK(sent.size() == 1);
    Reply r = Decode(sent[0]);
    CHECK(r.cmd == 0x41 && r.seq == 1);
    CHECK(r.data[0] == 1);                                    // versione
    CHECK(r.data[r.data.size() - 4] == uint8_t(ui::FxCount())); // moduli
    CHECK(r.data[r.data.size() - 3] == 20);                     // brani
    CHECK(int8_t(r.data[r.data.size() - 2]) == ui::T::kMasterMinDb && int8_t(r.data.back()) == ui::T::kMasterMaxDb);

    // il log in mezzo non disturba, un checksum sbagliato viene ignorato
    sent.clear();
    for(char c : std::string("CPU media 3.1% · rele' EFFETTI\r\n"))
        lk.Feed(uint8_t(c), 20);
    Bytes bad = Frame(0x01, 9, {});
    bad[bad.size() - 2] ^= 1;
    for(uint8_t b : bad)
        lk.Feed(b, 20);
    CHECK(sent.empty());

    // GET_MODULE: phaser con le opzioni
    r = Ask(0x02, {3});
    CHECK(r.cmd == 0x42 && r.data[0] == 3);
    CHECK(memcmp(&r.data[1], "PHA", 3) == 0);
    r = Ask(0x02, {uint8_t(ui::FxCount())});
    CHECK(r.cmd == 0x7E && r.data[0] == link::status::kBadIndex);

    // GET_SONG 1: "Ferro e vento", 128 BPM
    r = Ask(0x04, {1});
    CHECK(r.cmd == 0x44 && r.data[0] == 1 && r.data[1] == 13);
    CHECK(memcmp(&r.data[2], "Ferro e vento", 13) == 0);
    CHECK((r.data[15] | r.data[16] << 8) == 128);

    // scrittura atomica di 2 brani
    Bytes begin;
    PutStr(begin, "BAND 2");
    begin.push_back(2);
    CHECK(Ask(0x11, SongMsg(0, "x", 100)).data[0] == link::status::kNoWrite);  // senza BEGIN
    CHECK(Ask(0x10, begin).data[0] == link::status::kOk);
    CHECK(Ask(0x11, SongMsg(0, "Uno", 90)).data[0] == link::status::kOk);
    CHECK(Ask(0x12).data[0] == link::status::kNoWrite);  // manca il brano 1
    CHECK(strcmp(live.name, "TOUR 2026") == 0);          // la setlist in uso non è cambiata
    CHECK(Ask(0x11, SongMsg(1, "Due", 140, "XYZ")).data[0] == link::status::kUnknownModule);
    CHECK(Ask(0x11, SongMsg(1, "Due", 140, "TRM", 2)).data[0] == link::status::kBadFormat);
    CHECK(Ask(0x11, SongMsg(1, "Due", 140)).data[0] == link::status::kOk);
    const int saves0 = saves;
    CHECK(Ask(0x12).data[0] == link::status::kOk);
    CHECK(saves == saves0 + 1);
    CHECK(strcmp(live.name, "BAND 2") == 0 && live.count == 2);
    CHECK(strcmp(live.songs[1].title, "Due") == 0 && live.songs[1].bpm == 140);
    CHECK(live.songs[1].slots[2].fx == ui::FxById("TRM"));
    CHECK(std::fabs(live.songs[1].slots[2].p[0] - 7.3f) < 1e-4f);
    CHECK(u.SongIndex() == 0);

    // SELECT_SONG, SET_PARAM sul brano attuale (passo 0,1 e limiti), GET_LIVE
    CHECK(Ask(0x16, {1}).data[0] == link::status::kOk);
    CHECK(u.SongIndex() == 1);
    Bytes sp{1, 2, 0};
    PutF32(sp, 99.f);
    CHECK(Ask(0x15, sp).data[0] == link::status::kOk);
    CHECK(u.Work()[2].p[0] == 15.f && u.Dirty());
    CHECK(live.songs[1].slots[2].p[0] != 15.f);  // non salvato
    Bytes sp0{0, 2, 0};
    PutF32(sp0, 1.f);
    CHECK(Ask(0x15, sp0).data[0] == link::status::kBadIndex);  // non è il brano attuale
    r = Ask(0x18);
    CHECK(r.cmd == 0x58 && r.data[0] == 1);

    // LIVE_SONG: cambia la copia di lavoro e il titolo, non la flash
    const int saves1 = saves;
    CHECK(Ask(0x17, SongMsg(0, "Uno bis", 95, "TRM", 3, 2.f)).data[0] == link::status::kOk);
    CHECK(u.SongIndex() == 0 && u.Dirty() && saves == saves1);
    CHECK(strcmp(live.songs[0].title, "Uno bis") == 0);
    // PUT_SONG del brano attuale: salva e la copia di lavoro non è più "NON SALVATO"
    CHECK(Ask(0x14, SongMsg(0, "Uno bis", 95, "TRM", 3, 2.f)).data[0] == link::status::kOk);
    CHECK(saves == saves1 + 1 && !u.Dirty());

    // CPU oltre il limite: 8 riverberi
    Bytes full{0};
    PutStr(full, "Pieno");
    full.insert(full.end(), {100, 0, 8});
    for(int i = 0; i < 8; i++)
    {
        full.insert(full.end(), {'R', 'E', 'V', 1, 4});
        for(int k = 0; k < 4; k++)
            PutF32(full, 1.f);
    }
    CHECK(Ask(0x14, full).data[0] == link::status::kCpuOver);
    CHECK(Ask(0x33).data[0] == link::status::kUnknownCommand);

    // volume generale dall'app: limitato, e lo STATO lo riporta (ultimo byte, con segno)
    CHECK(Ask(0x19, {uint8_t(int8_t(-7))}).data[0] == link::status::kOk);
    CHECK(u.MasterDb() == -7);
    CHECK(Ask(0x19, {100}).data[0] == link::status::kOk);
    CHECK(u.MasterDb() == ui::T::kMasterMaxDb);
    CHECK(Ask(0x19, {0}).data[0] == link::status::kOk && u.MasterDb() == 0);

    // STATO spontaneo quando cambia il brano
    sent.clear();
    lk.Poll(2000);
    sent.clear();
    u.SelectSong(1, 2100);
    lk.Poll(2100);
    CHECK(sent.size() == 1 && Decode(sent[0]).cmd == 0x60 && Decode(sent[0]).seq == 0);
    CHECK(Decode(sent[0]).data[0] == 1);
    CHECK(Decode(sent[0]).data.size() == 5);
    sent.clear();
    u.SetMasterDb(-3, 2200);
    lk.Poll(2200);
    CHECK(sent.size() == 1 && int8_t(Decode(sent[0]).data[4]) == -3);
}

static void TestStore()
{
    static ui::Setlist a, b;
    static store::Image im, im2;
    ui::LoadDemoSetlist(a);
    store::Pack(a, 7, im);
    CHECK(store::Unpack(im, b));
    CHECK(b.count == 20 && strcmp(b.name, "TOUR 2026") == 0);
    bool same = true;
    for(int i = 0; i < 20; i++)
    {
        same = same && strcmp(a.songs[i].title, b.songs[i].title) == 0 && a.songs[i].bpm == b.songs[i].bpm;
        for(int k = 0; k < ui::kSlots; k++)
        {
            const ui::Slot &x = a.songs[i].slots[k], &y = b.songs[i].slots[k];
            same = same && x.fx == y.fx && (x.fx == ui::kNoFx || (x.on == y.on && memcmp(x.p, y.p, sizeof(x.p)) == 0));
        }
    }
    CHECK(same);

    // rovinata → non valida; vince la copia valida, poi la più recente
    im2 = im;
    im2.songs[3].bpm ^= 1;
    CHECK(!store::Unpack(im2, b));
    CHECK(store::Newest(&im, &im2) == &im);
    store::Pack(a, 8, im2);
    CHECK(store::Newest(&im, &im2) == &im2);
    store::Pack(a, 0xFFFFFFFFu, im);
    store::Pack(a, 0, im2);  // il contatore ricomincia: 0 è più recente di 0xFFFFFFFF
    CHECK(store::Newest(&im, &im2) == &im2);
    static store::Image empty;
    memset(&empty, 0xFF, sizeof(empty));  // flash cancellata
    CHECK(store::Newest(&empty, &empty) == nullptr);

    // modulo che il firmware non ha più: slot vuoto, il resto resta
    store::Pack(a, 1, im);
    memcpy(im.songs[0].slots[0].id, "ZZZ", 3);
    im.crc = store::Crc32(&im, offsetof(store::Image, crc));
    CHECK(store::Unpack(im, b));
    CHECK(b.songs[0].slots[0].fx == ui::kNoFx && b.songs[0].slots[1].fx == ui::FxById("DLY"));
}

int main()
{
    TestPack7();
    TestProtocol();
    TestStore();
    printf(fails ? "%d test falliti\n" : "link e flash: tutti i test superati\n", fails);
    return fails ? 1 : 0;
}
