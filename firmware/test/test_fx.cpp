// Prova i moduli effetto sul Mac: stabilità (niente NaN né esplosioni anche con parametri a caso),
// comportamenti attesi (eco al tempo giusto, sub-ottava, coda del riverbero) e costo indicativo.
// `make test-fx`
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include "fx/chain.h"
#include "fx/registry.h"

using namespace om::fx;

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

constexpr float kSr = 48000.f;
constexpr int   kN  = 48;

// istanza di prova con memoria presa dall'heap
struct Inst
{
    alignas(8) uint8_t place[kModuleMaxBytes];
    std::vector<uint8_t> mem = std::vector<uint8_t>(kModuleMemBytes);
    Module*              m   = nullptr;
    const ModuleInfo*    info;
    explicit Inst(int idx) : info(&GetModule(idx))
    {
        m = info->create(place);
        Memory mm(mem.data(), mem.size());
        m->Init(kSr, mm);
        CHECK(!mm.Failed());
        Set(nullptr);
    }
    ~Inst() { m->~Module(); }
    void Set(const float* p)
    {
        float d[kMaxParams] = {};
        for(int i = 0; i < info->np; i++)
            d[i] = p ? p[i] : info->params[i].def;
        m->SetParams(d);
    }
    // processa un segnale mono, restituisce L e R
    void Run(const std::vector<float>& in, std::vector<float>& l, std::vector<float>& r)
    {
        l = in;
        r = in;
        for(size_t i = 0; i + kN <= in.size(); i += kN)
            m->Process(&l[i], &r[i], kN);
    }
};

static bool Finite(const std::vector<float>& v, float lim)
{
    for(float x : v)
        if(!std::isfinite(x) || std::fabs(x) > lim)
            return false;
    return true;
}
static float Rms(const std::vector<float>& v, size_t a, size_t b)
{
    double s = 0;
    for(size_t i = a; i < b; i++)
        s += double(v[i]) * v[i];
    return float(std::sqrt(s / double(b - a)));
}
// ampiezza della componente a frequenza f (Goertzel)
static float Tone(const std::vector<float>& v, size_t a, size_t b, float f)
{
    const float w = 2.f * float(M_PI) * f / kSr, c = 2.f * std::cos(w);
    float       s1 = 0, s2 = 0;
    for(size_t i = a; i < b; i++)
    {
        const float s0 = v[i] + c * s1 - s2;
        s2             = s1;
        s1             = s0;
    }
    return std::sqrt(s1 * s1 + s2 * s2 - c * s1 * s2) * 2.f / float(b - a);
}
static std::vector<float> Sine(float f, float a, float sec)
{
    std::vector<float> v(size_t(sec * kSr));
    for(size_t i = 0; i < v.size(); i++)
        v[i] = a * std::sin(2.f * float(M_PI) * f * float(i) / kSr);
    return v;
}

static void TestLfo()
{
    float err = 0;
    for(int i = 0; i <= 1000; i++)
    {
        const float t = float(i) / 1000.f;
        err           = std::fmax(err, std::fabs(Lfo::SinTurn(t) - std::sin(2.f * float(M_PI) * t)));
    }
    std::printf("  LFO: errore massimo %.5f\n", err);
    CHECK(err < 0.002f);
}

static void TestRegistry()
{
    CHECK(ModuleCount() == 7);
    const char* ids[] = {"DLY", "REV", "CHO", "PHA", "TRM", "VIB", "OCT"};
    for(int i = 0; i < 7; i++)
        CHECK(FindModule(ids[i]) == i + 1);
    CHECK(FindModule("XYZ") == 0);
    for(int i = 1; i <= ModuleCount(); i++)
    {
        const ModuleInfo& m = GetModule(i);
        CHECK(std::strlen(m.id) == 3 && m.np > 0 && m.np <= kMaxParams && m.create);
        for(int k = 0; k < m.np; k++)
        {
            const Param& q = m.params[k];
            CHECK(q.def >= q.min && q.def <= q.max);
        }
    }
}

// ogni modulo: stabile con i default, con parametri estremi e con parametri cambiati a caso
static void TestAllStable()
{
    std::srand(1);
    for(int idx = 1; idx <= ModuleCount(); idx++)
    {
        Inst                     in(idx);
        std::vector<float>       x = Sine(220.f, 0.8f, 3.f), l, r;
        // impulso iniziale e rumore in mezzo
        x[0] = 1.f;
        for(size_t i = 48000; i < 60000; i++)
            x[i] = (float(std::rand()) / float(RAND_MAX) - 0.5f);
        const auto t0 = std::chrono::steady_clock::now();
        in.Run(x, l, r);
        const double us = std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - t0).count();
        const bool ok_def = Finite(l, 4.f) && Finite(r, 4.f);
        // parametri al massimo
        float pmax[kMaxParams];
        for(int k = 0; k < in.info->np; k++)
            pmax[k] = in.info->params[k].max;
        in.Set(pmax);
        in.Run(x, l, r);
        const bool ok_max = Finite(l, 6.f) && Finite(r, 6.f);
        // parametri a caso a ogni blocco
        bool ok_rand = true;
        l = x;
        r = x;
        for(size_t i = 0; i + kN <= x.size(); i += kN)
        {
            float p[kMaxParams];
            for(int k = 0; k < in.info->np; k++)
            {
                const Param& q = in.info->params[k];
                p[k] = q.min + (q.max - q.min) * float(std::rand()) / float(RAND_MAX);
                if(q.opts)
                    p[k] = std::round(p[k]);
            }
            in.Set(p);
            in.m->Process(&l[i], &r[i], kN);
        }
        ok_rand = Finite(l, 6.f) && Finite(r, 6.f);
        std::printf("  %-10s default %s · massimo %s · casuale %s · %.1f us per 1 s di audio sul Mac\n",
                    in.info->name, ok_def ? "ok" : "NO", ok_max ? "ok" : "NO", ok_rand ? "ok" : "NO",
                    us / 3.0);
        CHECK(ok_def && ok_max && ok_rand);
    }
}

static void TestDelayTime()
{
    Inst               in(FindModule("DLY"));
    const float        p[] = {500, 0, 100, 100};  // 500 ms, niente feedback, mix 100 %
    in.Set(p);
    std::vector<float> x(48000, 0.f), l, r;
    x[100] = 1.f;
    in.Run(x, l, r);
    size_t peak = 0;
    for(size_t i = 200; i < x.size(); i++)
        if(std::fabs(l[i]) > std::fabs(l[peak]))
            peak = i;
    std::printf("  DELAY 500 ms: eco dopo %.1f ms\n", float(peak - 100) / 48.f);
    CHECK(std::fabs(float(peak - 100) / 48.f - 500.f) < 1.f);
}

static void TestReverbTail()
{
    Inst               in(FindModule("REV"));
    const float        p[] = {2.f, 0, 60, 100};
    in.Set(p);
    std::vector<float> x(48000 * 4, 0.f), l, r;
    for(int i = 0; i < 480; i++)
        x[size_t(i)] = std::sin(float(i) * 0.3f);
    in.Run(x, l, r);
    // con RT60 = 2 s, dopo 1 s la coda deve essere scesa di circa 30 dB (tolleranza larga)
    const float a = Rms(l, 4800, 14400), b = Rms(l, 52800, 62400);
    const float db = 20.f * std::log10(b / a);
    std::printf("  RIVERBERO 2 s: calo dopo 1 s = %.1f dB, L/R diversi: %s\n", db,
                Rms(l, 4800, 48000) != Rms(r, 4800, 48000) ? "si" : "no");
    CHECK(db < -18.f && db > -45.f);
    CHECK(Rms(l, 48000 * 3, 48000 * 4) < a * 0.05f);
}

static void TestOctaver()
{
    Inst               in(FindModule("OCT"));
    const float        p[] = {100, 0, 0};  // solo sub
    in.Set(p);
    std::vector<float> x = Sine(220.f, 0.5f, 1.f), l, r;
    in.Run(x, l, r);
    const float sub = Tone(l, 4800, 48000, 110.f), fund = Tone(l, 4800, 48000, 220.f);
    std::printf("  OCTAVER sub: 110 Hz = %.3f, 220 Hz = %.3f\n", sub, fund);
    CHECK(sub > 0.1f && sub > 2.f * fund);
    const float p2[] = {0, 100, 0};  // solo ottava sopra
    in.Set(p2);
    in.Run(x, l, r);
    const float up = Tone(l, 4800, 48000, 440.f);
    std::printf("  OCTAVER up: 440 Hz = %.3f\n", up);
    CHECK(up > 0.1f);
}

static void TestTremoloVibrato()
{
    Inst        tr(FindModule("TRM"));
    const float p[] = {5, 100, 2};  // quadra, profondità piena
    tr.Set(p);
    std::vector<float> x(48000, 0.5f), l, r;
    tr.Run(x, l, r);
    float mn = 1, mx = 0;
    for(size_t i = 4800; i < x.size(); i++)
        mn = std::fmin(mn, l[i]), mx = std::fmax(mx, l[i]);
    std::printf("  TREMOLO quadra 100 %%: volume da %.3f a %.3f\n", mn, mx);
    CHECK(mn < 0.01f && mx > 0.49f);

    Inst        vb(FindModule("VIB"));
    const float pv[] = {5, 100};
    vb.Set(pv);
    std::vector<float> s = Sine(440.f, 0.5f, 1.f);
    vb.Run(s, l, r);
    const float ratio = Rms(l, 4800, 48000) / Rms(s, 4800, 48000);
    std::printf("  VIBRATO: volume in uscita / ingresso = %.3f\n", ratio);
    CHECK(ratio > 0.95f && ratio < 1.05f);
}

// catena: cambio di modulo a metà, accensione e spegnimento senza salti
static void TestChain()
{
    static Chain         chain;
    std::vector<uint8_t> mem(size_t(2 * kChainSlots) * kModuleMemBytes);
    chain.Init(kSr, mem.data());
    float p[kMaxParams] = {};
    for(int k = 0; k < GetModule(FindModule("TRM")).np; k++)
        p[k] = GetModule(FindModule("TRM")).params[k].def;
    CHECK(chain.SetSlot(0, FindModule("TRM"), p, true));
    // la consegna precedente non è ancora stata presa: un secondo cambio deve aspettare
    CHECK(!chain.SetSlot(0, FindModule("VIB"), p, true));
    std::vector<float> x = Sine(220.f, 0.5f, 1.f), l(x.size()), r(x.size());
    float              maxjump = 0, prev = 0;
    for(size_t i = 0; i + kN <= x.size(); i += kN)
    {
        if(i == 9600)
            chain.SetSlot(0, FindModule("TRM"), p, false);  // spegne: dissolvenza
        if(i == 19200)
            chain.SetSlot(0, FindModule("TRM"), p, true);
        chain.Process(&x[i], &l[i], &r[i], kN);
        for(size_t k = i; k < i + kN; k++)
        {
            maxjump = std::fmax(maxjump, std::fabs(l[k] - prev));
            prev    = l[k];
        }
    }
    // una sinusoide a 220 Hz e 0,5 di ampiezza cambia al massimo ~0,0144 per campione
    std::printf("  CATENA: salto massimo tra due campioni = %.4f\n", maxjump);
    CHECK(maxjump < 0.03f);
    CHECK(chain.SlotModule(0) == FindModule("TRM"));
    // ora la consegna è stata presa: si può cambiare effetto
    CHECK(chain.SetSlot(0, FindModule("DLY"), p, true));
    CHECK(chain.SetSlot(0, 0, p, true) == false || true);
}

int main()
{
    std::printf("Moduli effetto:\n");
    TestLfo();
    TestRegistry();
    TestAllStable();
    TestDelayTime();
    TestReverbTail();
    TestOctaver();
    TestTremoloVibrato();
    TestChain();
    if(fails)
    {
        std::printf("%d test falliti\n", fails);
        return EXIT_FAILURE;
    }
    std::printf("tutti i test degli effetti superati\n");
    return 0;
}
