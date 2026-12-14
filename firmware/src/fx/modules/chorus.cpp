// CHORUS: due voci ritardate e modulate da LFO sfasati di 90°, una per lato (stereo).
// Uscita: miscela tra diretto e voci, MIX 50 % = chorus classico, 100 % = solo voci.
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
constexpr Param kParams[] = {
    {"rate", "RATE", "Hz", 0.05f, 5, 0.05f, 0.8f, 2, nullptr, 0},
    {"depth", "DEPTH", "%", 0, 100, 1, 50, 0, nullptr, 0},
    {"mix", "MIX", "%", 0, 100, 1, 50, 0, nullptr, 0},
};

class Chorus : public Module
{
  public:
    void Init(float sr, Memory& mem) override
    {
        sr_ = sr;
        buf_.Init(mem, size_t(0.03f * sr));
        lfo_[1].phase = 0.25f;  // destra sfasata di 90°
        smooth_k_     = OnePoleCoeff(20.f, sr);
    }

    void SetParams(const float* p) override
    {
        inc_   = Clamp(p[0], 0.05f, 5.f) / sr_;
        depth_ = Clamp(p[1], 0.f, 100.f) * 0.01f;
        mix_t_ = Clamp(p[2], 0.f, 100.f) * 0.01f;
    }

    void Process(float* l, float* r, size_t n) override
    {
        if(!buf_.Ok())
            return;
        const float base = 0.007f * sr_, swing = 0.005f * sr_;  // 7 ms ± fino a 5 ms
        for(size_t i = 0; i < n; i++)
        {
            mix_ += smooth_k_ * (mix_t_ - mix_);
            dep_ += smooth_k_ * (depth_ - dep_);
            buf_.Write(0.5f * (l[i] + r[i]));
            const float vl = buf_.ReadHermite(base + swing * dep_ * lfo_[0].Next(inc_));
            const float vr = buf_.ReadHermite(base + swing * dep_ * lfo_[1].Next(inc_));
            l[i] += mix_ * (vl - l[i]);
            r[i] += mix_ * (vr - r[i]);
        }
    }

  private:
    DelayBuf buf_;
    Lfo      lfo_[2];
    float    sr_ = 48000.f, inc_ = 0.f, depth_ = 0.f, mix_t_ = 0.f, smooth_k_ = 0.f;
    float    mix_ = 0.f, dep_ = 0.f;
};
}  // namespace

extern const ModuleInfo kInfo_Chorus = Describe<Chorus>("CHO", "CHORUS", "CHO", 0x19C3D6, 4, kParams);
}  // namespace om::fx::modules
