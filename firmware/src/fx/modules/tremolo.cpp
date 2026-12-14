// TREMOLO: volume modulato da un LFO sinusoidale, triangolare o quadro.
// L'onda quadra è arrotondata (~2 ms) per non fare click.
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
const char* const kShapes[] = {"SINE", "TRI", "SQUARE"};
constexpr Param   kParams[] = {
    {"rate", "RATE", "Hz", 0.5f, 15, 0.1f, 5, 1, nullptr, 0},
    {"depth", "DEPTH", "%", 0, 100, 1, 60, 0, nullptr, 0},
    {"shape", "SHAPE", "", 0, 2, 1, 0, 0, kShapes, 3},
};

class Tremolo : public Module
{
  public:
    void Init(float sr, Memory&) override
    {
        sr_       = sr;
        smooth_k_ = OnePoleCoeff(80.f, sr);
    }

    void SetParams(const float* p) override
    {
        inc_   = Clamp(p[0], 0.5f, 15.f) / sr_;
        depth_ = Clamp(p[1], 0.f, 100.f) * 0.01f;
        shape_ = int(Clamp(p[2], 0.f, 2.f) + 0.5f);
    }

    void Process(float* l, float* r, size_t n) override
    {
        for(size_t i = 0; i < n; i++)
        {
            phase_ += inc_;
            if(phase_ >= 1.f)
                phase_ -= 1.f;
            float w;  // 0..1
            if(shape_ == 0)
                w = 0.5f + 0.5f * Lfo::SinTurn(phase_);
            else if(shape_ == 1)
                w = phase_ < 0.5f ? 2.f * phase_ : 2.f - 2.f * phase_;
            else
                w = phase_ < 0.5f ? 1.f : 0.f;
            const float g = 1.f - depth_ * w;
            gain_ += smooth_k_ * (g - gain_);
            l[i] *= gain_;
            r[i] *= gain_;
        }
    }

  private:
    float sr_ = 48000.f, inc_ = 0.f, depth_ = 0.f, phase_ = 0.f, gain_ = 1.f, smooth_k_ = 0.f;
    int   shape_ = 0;
};
}  // namespace

extern const ModuleInfo kInfo_Tremolo
    = Describe<Tremolo>("TRM", "TREMOLO", "TRM", 0xFFD21F, 1, kParams);
}  // namespace om::fx::modules
