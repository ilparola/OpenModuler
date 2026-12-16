// OpenModuler — firmware, tappa 4: effetti a moduli.
//
// Cosa fa:
//   - display GC9A01: tutte le schermate del simulatore (LIVE, BANCO, EFFETTO, MANOPOLA, LISTA, SALVA,
//     cambio brano, toast), con la setlist di prova di simulator/setlist.js
//   - encoder: rotazione e click come nel simulatore; in LIVE la rotazione regola il volume generale
//   - FS1 = bypass, FS2 = NEXT / tenuto PREV, FS2 + FS1 = scena
//   - audio IN1 → catena di 8 slot (moduli in src/fx/modules) → OUT1 (L) e OUT2 (R), stereo;
//     bypass automatico se nel brano non c'è niente acceso
//   - relè su D6 con commutazione senza click, LED D28 acceso quando gli effetti sono attivi
//   - LED del Daisy lampeggia (firmware vivo), log su USB seriale con CPU ed eventi
//   - `make flash` aggiorna il firmware senza toccare i tasti (comando OM:DFU sulla seriale)
//
// OM_BENCH=1: solo il Daisy sulla breadboard, senza PCB. Il relè non c'è,
// quindi il bypass viene simulato facendo uscire il segnale pulito dal Daisy.
// OM_BENCH=0 (default): firmware per la PCB, il segnale pulito passa dal relè.
#include "daisy_seed.h"
#include "daisysp.h"
#include "util/CpuLoadMeter.h"
#include "board.h"
#include "bypass.h"
#include "display/gc9a01.h"
#include "encoder.h"
#include "fx/chain.h"
#include "footswitch.h"
#include "gfx/gfx.h"
#include "ui/demo_setlist.h"
#include "ui/ui.h"

#ifndef OM_BENCH
#define OM_BENCH 0
#endif

using namespace daisy;

namespace
{
DaisySeed           hw;
CpuLoadMeter        cpu;
om::fx::Chain       chain;
om::BypassSwitch    bypass;
om::FootswitchLogic fs;
om::Debouncer       fs1_db, fs2_db;
Encoder             enc;  // solo per il pulsante; la rotazione la decodifica QuadDecoder
GPIO                fs1_pin, fs2_pin, relay_pin, led_pin, enc_a, enc_b;
om::QuadDecoder     enc_quad;

om::ui::Song songs[om::ui::kDemoCount];  // preset "salvati" (in RAM finché non c'è la flash)
om::ui::Ui   ui;

// condivise tra loop principale e callback audio
volatile bool  want_effects = false;
volatile float master_gain  = 1.f;  // volume generale (encoder in LIVE)
// comando "OM:DFU" ricevuto sulla seriale USB: riavvio nel bootloader per l'aggiornamento
volatile bool dfu_request = false;
// passi dell'encoder contati nell'interrupt audio (1 kHz esatto anche mentre si disegna lo schermo)
volatile int32_t enc_steps = 0;

// memoria grande dei moduli: 2 aree da 1 MB per slot nella SDRAM (16 MB su 64)
uint8_t DSY_SDRAM_BSS fx_mem[2 * om::fx::kChainSlots * om::fx::kModuleMemBytes];

// contatore di cicli della CPU (480 MHz): misura quanto costa ogni slot
uint32_t Cycles() { return DWT->CYCCNT; }

// framebuffer 240x240 RGB565 (115 KB) nella RAM D2
uint16_t __attribute__((section(".ram_d2_bss"), aligned(32))) framebuffer[240 * 240];
om::Gc9a01 display;

// Limitatore morbido: oltre ±1 il DAC satura comunque, meglio arrotondare.
inline float SoftClip(float x)
{
    if(x > 1.5f)
        return 1.f;
    if(x < -1.5f)
        return -1.f;
    return x - (4.f / 27.f) * x * x * x;
}

void AudioCallback(AudioHandle::InputBuffer in, AudioHandle::OutputBuffer out, size_t size)
{
    cpu.OnBlockStart();
    // blocco da 48 campioni a 48 kHz = 1 ms: qui si legge la rotazione dell'encoder
    if(const int inc = enc_quad.Update(enc_a.Read(), enc_b.Read()))
        enc_steps = enc_steps + inc;
    bypass.Request(want_effects);

    static float master = 1.f;  // segue master_gain senza scalini (~20 ms)
    const float  target = master_gain;

    float guitar[om::fx::kMaxBlock], wl[om::fx::kMaxBlock], wr[om::fx::kMaxBlock];
    for(size_t i = 0; i < size; i++)
    {
#if OM_BENCH
        guitar[i] = in[0][i];
#else
        // riporta livello e fase della chitarra a quelli del jack d'ingresso
        guitar[i] = in[0][i] * (1.f / om::board::kInputPathGain);
#endif
    }
    chain.Process(guitar, wl, wr, size);
    for(size_t i = 0; i < size; i++)
    {
        master += 0.001f * (target - master);
        const float g = bypass.Process() * master;
#if OM_BENCH
        // senza relè: in bypass esce il segnale pulito dal Daisy
        const bool fx = bypass.RelayOn();
        out[0][i]     = fx ? SoftClip(wl[i]) * g : in[0][i];
        out[1][i]     = fx ? SoftClip(wr[i]) * g : in[0][i];
#else
        out[0][i] = SoftClip(wl[i]) * g;
        out[1][i] = SoftClip(wr[i]) * g;
#endif
    }
    relay_pin.Write(bypass.RelayOn());
    cpu.OnBlockEnd();
}

void InitInput(GPIO& p, Pin pin) { p.Init(pin, GPIO::Mode::INPUT, GPIO::Pull::PULLUP); }

void Log(const char* msg) { hw.PrintLine("%s", msg); }

// dati in arrivo dalla seriale USB (interrupt USB): cerca "OM:DFU" anche spezzato in più pacchetti
void UsbReceive(uint8_t* buf, uint32_t* len)
{
    static const char kCmd[] = "OM:DFU";
    static size_t     match  = 0;
    for(uint32_t i = 0; i < *len; i++)
    {
        const char c = char(buf[i]);
        match        = c == kCmd[match] ? match + 1 : (c == kCmd[0] ? 1 : 0);
        if(match == sizeof(kCmd) - 1)
        {
            dfu_request = true;
            match       = 0;
        }
    }
}

// porta lo stato della UI all'audio: bypass e contenuto degli 8 slot.
// Gira ogni millisecondo: se un cambio di effetto non è ancora stato consegnato, riprova.
void ApplyToAudio()
{
    want_effects = !ui.Bypassed();
    for(int i = 0; i < om::ui::kSlots; i++)
    {
        const om::ui::Slot& s = ui.Work()[i];
        chain.SetSlot(i, s.fx, s.p, s.on);
    }
}

// riga di log: CPU di ogni slot occupato
void LogSlots()
{
    char   line[160] = "FX:";
    size_t n         = 3;
    for(int i = 0; i < om::fx::kChainSlots; i++)
    {
        const int m = chain.SlotModule(i);
        if(!m || n > sizeof(line) - 24)
            continue;
        // cicli per blocco da 1 ms: 480 000 cicli = 100 %, quindi 480 cicli = 0,1 %
        const uint32_t pc10 = chain.SlotCycles(i) / 480;  // decimi di %
        n += size_t(snprintf(line + n, sizeof(line) - n, " %d.%s %lu.%lu%%", i + 1,
                             om::fx::GetModule(m).id, (unsigned long)(pc10 / 10),
                             (unsigned long)(pc10 % 10)));
    }
    hw.PrintLine("%s", line);
}
}  // namespace

int main(void)
{
    hw.Init(true);  // 480 MHz
    hw.SetAudioBlockSize(om::board::kBlockSize);
    hw.SetAudioSampleRate(SaiHandle::Config::SampleRate::SAI_48KHZ);
    const float sr = hw.AudioSampleRate();

    // il relè va a riposo (bypass) prima di tutto il resto
    relay_pin.Init(om::board::kRelay, GPIO::Mode::OUTPUT);
    relay_pin.Write(false);
    led_pin.Init(om::board::kLed, GPIO::Mode::OUTPUT);
    InitInput(fs1_pin, om::board::kFs1);
    InitInput(fs2_pin, om::board::kFs2);
    enc.Init(om::board::kEncA, om::board::kEncB, om::board::kEncSw);
    InitInput(enc_a, om::board::kEncA);
    InitInput(enc_b, om::board::kEncB);

    display.Init({om::board::kDispSck, om::board::kDispMosi, om::board::kDispCs,
                  om::board::kDispDc, om::board::kDispRst, om::board::kDispBlk});
    om::gfx::Gfx gfx(framebuffer);
    gfx.Clear(0x000000);
    display.Flush(framebuffer);
    while(display.Busy())
        display.Update();
    display.Backlight(true);

    hw.StartLog(false);  // non aspetta il PC: il pedale deve partire anche senza USB
    // `make flash` scrive OM:DFU sulla seriale: il firmware si riavvia da solo nel bootloader
    hw.usb_handle.SetReceiveCallback(UsbReceive, UsbHandle::FS_INTERNAL);

    // contatore di cicli per misurare il costo degli effetti
    CoreDebug->DEMCR |= CoreDebug_DEMCR_TRCENA_Msk;
    DWT->CYCCNT = 0;
    DWT->CTRL |= DWT_CTRL_CYCCNTENA_Msk;
    chain.Init(sr, fx_mem);
    chain.SetCycleCounter(Cycles);

    om::ui::LoadDemoSetlist(songs);
    ui.Init(songs, om::ui::kDemoCount, System::GetNow(), Log);
    ApplyToAudio();

    bypass.Init(sr, om::board::kRelaySettleMs, om::board::kFadeMs);
    cpu.Init(sr, hw.AudioBlockSize());
    hw.StartAudio(AudioCallback);

    uint32_t last_ms    = System::GetNow();
    uint32_t last_log   = last_ms;
    uint32_t drawn      = 0;  // versione della UI sullo schermo
    uint32_t render_us  = 0;
    uint32_t render_max = 0;
    int32_t  enc_seen   = 0;

    System::Delay(1500);  // tempo al Mac di aprire la seriale
    hw.PrintLine("OpenModuler fw tappa 4 · %s · %s",
                 hw.CheckBoardVersion() == DaisySeed::BoardVersion::DAISY_SEED_3 ? "Seed3 OK"
                                                                                : "ATTENZIONE: non e' un Seed3",
                 OM_BENCH ? "modalita' BANCO (senza PCB)" : "modalita' PCB");

    while(1)
    {
        display.Update();  // a ogni giro: avanza l'invio del frame senza bloccare
        const uint32_t now = System::GetNow();
        if(now == last_ms)
            continue;
        last_ms = now;  // da qui: una volta al millisecondo

        // footswitch
        om::FsEvent ev[3] = {};
        if(const int e = fs1_db.Update(!fs1_pin.Read()))
            ev[0] = e > 0 ? fs.Down(1, now) : fs.Up(1, now);
        if(const int e = fs2_db.Update(!fs2_pin.Read()))
            ev[1] = e > 0 ? fs.Down(2, now) : fs.Up(2, now);
        ev[2] = fs.Tick(now);
        for(om::FsEvent e : ev)
            ui.OnFootswitch(e, now);

        // encoder
        enc.Debounce();
        for(const int32_t steps = enc_steps; enc_seen != steps;)
        {
            const int d = steps > enc_seen ? 1 : -1;
            enc_seen += d;
            ui.EncRotate(d, now);
        }
        if(enc.RisingEdge())
            ui.EncClick(now);

        ui.Tick(now);
        ApplyToAudio();
        master_gain = ui.MasterGain();
        if(dfu_request)
        {
            // aggiornamento firmware: relè a riposo (bypass, il suono passa), schermo spento,
            // poi il bootloader Daisy resta in attesa del nuovo firmware senza limite di tempo
            hw.PrintLine("Aggiornamento firmware: riavvio nel bootloader");
            want_effects = false;
            System::Delay(40);  // dissolvenza e relè
            relay_pin.Write(false);
            display.Backlight(false);
            System::Delay(20);
            System::ResetToBootloader(System::BootloaderMode::DAISY_INFINITE_TIMEOUT);
        }
        if(ui.Version() != drawn && !display.Busy())
        {
            drawn             = ui.Version();
            const uint32_t t0 = System::GetUs();
            ui.Render(gfx);
            render_us = System::GetUs() - t0;
            if(render_us > render_max)
                render_max = render_us;
            display.Flush(framebuffer);
        }
        led_pin.Write(bypass.RelayOn());
        hw.SetLed((now / 500) % 2);  // battito: il firmware gira

        if(now - last_log >= 5000)
        {
            last_log = now;
            hw.PrintLine("CPU media " FLT_FMT(1) "%% max " FLT_FMT(1) "%% · rele' %s · disegno %lu us (max %lu)",
                         FLT_VAR(1, cpu.GetAvgCpuLoad() * 100.f),
                         FLT_VAR(1, cpu.GetMaxCpuLoad() * 100.f),
                         bypass.RelayOn() ? "EFFETTI" : "BYPASS", (unsigned long)render_us,
                         (unsigned long)render_max);
            LogSlots();
        }
    }
}
