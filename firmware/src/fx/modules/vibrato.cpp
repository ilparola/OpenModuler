// VIBRATO: intonazione che ondeggia, ottenuta con un ritardo breve modulato da un LFO
// e SOLO segnale ritardato in uscita (nessun diretto, altrimenti diventa un chorus).
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
constexpr Param kParams[] = {
    {"rate", "RATE", "Hz", 0.5f, 10, 0.1f, 5, 1, nullptr, 0},
    {"depth", "DEPTH", "%", 0, 100, 1, 40, 0, nullptr, 0},
};

class Vibrato : public Module
{
  public:
    void Init(float sr, Memory& mem) override
    {
        sr_ = sr;
        buf_.Init(mem, size_t(0.01f * sr));
        smooth_k_ = OnePoleCoeff(20.f, sr);
    }

    void SetParams(const float* p) override
    {
        inc_   = Clamp(p[0], 0.5f, 10.f) / sr_;
        depth_ = Clamp(p[1], 0.f, 100.f) * 0.01f;
    }

    void Process(float* l, float* r, size_t n) override
    {
        if(!buf_.Ok())
            return;
        // escursione massima 2 ms: a 5 Hz circa ±60 cent, a profondità piena
        const float swing = 0.002f * sr_;
        for(size_t i = 0; i < n; i++)
        {
            dep_ += smooth_k_ * (depth_ - dep_);
            buf_.Write(0.5f * (l[i] + r[i]));
            const float d = 2.f + swing * dep_ * (1.f + lfo_.Next(inc_));
            l[i] = r[i] = buf_.ReadHermite(d);
        }
    }

  private:
    DelayBuf buf_;
    Lfo      lfo_;
    float    sr_ = 48000.f, inc_ = 0.f, depth_ = 0.f, dep_ = 0.f, smooth_k_ = 0.f;
};
}  // namespace

extern const ModuleInfo kInfo_Vibrato
    = Describe<Vibrato>("VIB", "VIBRATO", "VIB", 0xFF5FA8, 2, kParams);
}  // namespace om::fx::modules
