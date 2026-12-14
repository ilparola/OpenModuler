// RIVERBERO: plate secondo la struttura di J. Dattorro, "Effect Design, Part 1" (JAES, 1997):
// pre-delay → filtro di banda → 4 diffusori → "serbatoio" a due rami incrociati con allpass
// modulati, smorzamento e prese d'uscita separate per sinistra e destra (stereo vero).
// Le lunghezze del paper sono a 29761 Hz e qui vengono scalate alla frequenza del Daisy.
// Uscita: segnale diretto intero + riverbero * MIX.
#include <cmath>
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
constexpr Param kParams[] = {
    {"decay", "DECAY", "s", 0.2f, 10, 0.1f, 2.5f, 1, nullptr, 0},
    {"pre", "PRE-DELAY", "ms", 0, 200, 1, 20, 0, nullptr, 0},
    {"tone", "TONE", "%", 0, 100, 1, 55, 0, nullptr, 0},
    {"mix", "MIX", "%", 0, 100, 1, 20, 0, nullptr, 0},
};

// allpass di Schroeder su una DelayBuf: lunghezza fissa (o modulata) e guadagno g
struct Allpass
{
    DelayBuf d;
    float    len = 1.f;
    float    Process(float x, float g)
    {
        const float y = d.Read(size_t(len) - 1);
        const float v = x - g * y;
        d.Write(v);
        return y + g * v;
    }
    float ProcessMod(float x, float g, float l)
    {
        const float y = d.ReadLinear(l - 1.f);
        const float v = x - g * y;
        d.Write(v);
        return y + g * v;
    }
};

struct Line
{
    DelayBuf d;
    size_t   len = 1;
    float    Out() const { return d.Read(len - 1); }
};

class Reverb : public Module
{
  public:
    void Init(float sr, Memory& mem) override
    {
        sr_           = sr;
        const float s = sr / 29761.f;
        auto        L = [&](float n) { return size_t(n * s + 0.5f); };
        pre_.Init(mem, size_t(0.2f * sr) + 2);
        const float in_len[4] = {142, 107, 379, 277};
        for(int i = 0; i < 4; i++)
        {
            in_[i].len = float(L(in_len[i]));
            in_[i].d.Init(mem, L(in_len[i]));
        }
        exc_ = 16.f * s;  // escursione della modulazione
        ap1_[0].len = float(L(672)), ap1_[1].len = float(L(908));
        ap1_[0].d.Init(mem, L(672) + size_t(exc_) + 4);
        ap1_[1].d.Init(mem, L(908) + size_t(exc_) + 4);
        d1_[0].len = L(4453), d1_[1].len = L(4217);
        ap2_[0].len = float(L(1800)), ap2_[1].len = float(L(2656));
        d2_[0].len = L(3720), d2_[1].len = L(3163);
        for(int k = 0; k < 2; k++)
        {
            d1_[k].d.Init(mem, d1_[k].len);
            ap2_[k].d.Init(mem, size_t(ap2_[k].len));
            d2_[k].d.Init(mem, d2_[k].len);
        }
        // prese d'uscita (tabella 2 del paper)
        const int tl[7] = {266, 2974, 1913, 1996, 1990, 187, 1066};
        const int tr[7] = {353, 3627, 1228, 2673, 2111, 335, 121};
        for(int i = 0; i < 7; i++)
        {
            tap_l_[i] = L(float(tl[i]));
            tap_r_[i] = L(float(tr[i]));
        }
        lfo_inc_ = 1.f / sr;  // modulazione lenta, 1 Hz
        ok_      = !mem.Failed();
    }

    void SetParams(const float* p) override
    {
        // tempo di riverbero (RT60) → guadagno del serbatoio: il giro completo dura ~0,725 s
        // e passa QUATTRO volte dal guadagno (due per ramo), quindi decay = 10^(-3 * 0,725 / (4 * RT60))
        const float rt = Clamp(p[0], 0.2f, 10.f);
        decay_         = Clamp(powf(10.f, -0.544f / rt), 0.f, 0.95f);
        pre_len_       = Clamp(p[1], 0.f, 200.f) * 0.001f * sr_;
        // TONE: 0 % scuro (smorza molto gli acuti), 100 % brillante
        const float t = Clamp(p[2], 0.f, 100.f) * 0.01f;
        damp_         = 0.7f - 0.65f * t;
        bw_           = 0.3f + 0.6995f * t;
        mix_          = Clamp(p[3], 0.f, 100.f) * 0.01f;
    }

    void Process(float* l, float* r, size_t n) override
    {
        if(!ok_)
            return;
        for(size_t i = 0; i < n; i++)
        {
            const float x = 0.5f * (l[i] + r[i]);
            pre_.Write(x);
            const float xp = pre_len_ >= 1.f ? pre_.ReadLinear(pre_len_) : x;
            bwf_ += bw_ * (xp - bwf_);
            float v = in_[0].Process(bwf_, 0.75f);
            v       = in_[1].Process(v, 0.75f);
            v       = in_[2].Process(v, 0.625f);
            v       = in_[3].Process(v, 0.625f);

            const float m = Lfo::SinTurn(lfo_.phase) * exc_;
            lfo_.Next(lfo_inc_);
            // i due rami si incrociano: ognuno riceve l'uscita dell'altro
            const float fb_l = d2_[1].Out(), fb_r = d2_[0].Out();
            for(int k = 0; k < 2; k++)
            {
                const float in  = v + decay_ * (k == 0 ? fb_l : fb_r);
                const float a   = ap1_[k].ProcessMod(in, -0.7f, ap1_[k].len + (k ? -m : m));
                const float o1  = d1_[k].Out();
                d1_[k].d.Write(a);
                damp_y_[k]     += (1.f - damp_) * (o1 - damp_y_[k]);
                const float b   = ap2_[k].Process(damp_y_[k] * decay_, 0.5f);
                d2_[k].d.Write(b);
            }
            // prese: rami sinistro (0) e destro (1)
            const float yl = d1_[1].d.Read(tap_l_[0]) + d1_[1].d.Read(tap_l_[1])
                             - ap2_[1].d.Read(tap_l_[2]) + d2_[1].d.Read(tap_l_[3])
                             - d1_[0].d.Read(tap_l_[4]) - ap2_[0].d.Read(tap_l_[5])
                             - d2_[0].d.Read(tap_l_[6]);
            const float yr = d1_[0].d.Read(tap_r_[0]) + d1_[0].d.Read(tap_r_[1])
                             - ap2_[0].d.Read(tap_r_[2]) + d2_[0].d.Read(tap_r_[3])
                             - d1_[1].d.Read(tap_r_[4]) - ap2_[1].d.Read(tap_r_[5])
                             - d2_[1].d.Read(tap_r_[6]);
            l[i] += mix_ * 0.6f * yl;
            r[i] += mix_ * 0.6f * yr;
        }
    }

  private:
    DelayBuf pre_;
    Allpass  in_[4], ap1_[2], ap2_[2];
    Line     d1_[2], d2_[2];
    size_t   tap_l_[7] = {}, tap_r_[7] = {};
    Lfo      lfo_;
    float    sr_ = 48000.f, exc_ = 0.f, lfo_inc_ = 0.f;
    float    decay_ = 0.5f, pre_len_ = 0.f, damp_ = 0.4f, bw_ = 0.9f, mix_ = 0.f;
    float    bwf_ = 0.f, damp_y_[2] = {};
    bool     ok_ = false;
};
}  // namespace

extern const ModuleInfo kInfo_Reverb
    = Describe<Reverb>("REV", "RIVERBERO", "REV", 0x9B5CF6, 24, kParams);
}  // namespace om::fx::modules
