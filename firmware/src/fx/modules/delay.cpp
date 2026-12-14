// DELAY: eco digitale con ripetizioni che si scuriscono (TONE nel feedback).
// Cambiando TIME il ritardo scivola dolcemente al nuovo valore (come un nastro), senza scatti.
// Uscita: segnale diretto intero + eco * MIX.
#include <cmath>
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
constexpr Param kParams[] = {
    {"time", "TIME", "ms", 20, 2000, 5, 420, 0, nullptr, 0},
    {"fb", "FEEDBACK", "%", 0, 95, 1, 35, 0, nullptr, 0},
    {"mix", "MIX", "%", 0, 100, 1, 25, 0, nullptr, 0},
    {"tone", "TONE", "%", 0, 100, 1, 60, 0, nullptr, 0},
};

class Delay : public Module
{
  public:
    void Init(float sr, Memory& mem) override
    {
        sr_ = sr;
        buf_.Init(mem, size_t(sr * 2.05f));
        glide_k_ = OnePoleCoeff(3.f, sr);  // scivolamento del tempo: ~50 ms
    }

    void SetParams(const float* p) override
    {
        target_ = Clamp(p[0], 20.f, 2000.f) * 0.001f * sr_;
        fb_     = Clamp(p[1], 0.f, 95.f) * 0.01f;
        mix_    = Clamp(p[2], 0.f, 100.f) * 0.01f;
        // TONE 0..100 % → taglio delle ripetizioni da 800 Hz a 12 kHz (scala esponenziale)
        const float t = Clamp(p[3], 0.f, 100.f) * 0.01f;
        tone_k_       = OnePoleCoeff(800.f * powf(15.f, t), sr_);
        if(time_ <= 0.f)
            time_ = target_;  // primo valore: subito, senza scivolare
    }

    void Process(float* l, float* r, size_t n) override
    {
        if(!buf_.Ok())
            return;
        for(size_t i = 0; i < n; i++)
        {
            time_ += glide_k_ * (target_ - time_);
            const float x    = 0.5f * (l[i] + r[i]);
            const float echo = tone_.Process(buf_.ReadLinear(time_), tone_k_);
            // saturazione morbida nel feedback: anche al 95 % non esplode
            float fbs = x + fb_ * echo;
            fbs       = fbs / (1.f + 0.25f * (fbs < 0.f ? -fbs : fbs));
            buf_.Write(fbs);
            l[i] += mix_ * echo;
            r[i] += mix_ * echo;
        }
    }

  private:
    DelayBuf buf_;
    OnePole  tone_;
    float    sr_ = 48000.f, time_ = 0.f, target_ = 0.f, glide_k_ = 0.f;
    float    fb_ = 0.f, mix_ = 0.f, tone_k_ = 1.f;
};
}  // namespace

extern const ModuleInfo kInfo_Delay = Describe<Delay>("DLY", "DELAY", "DLY", 0x2F7DF6, 2, kParams);
}  // namespace om::fx::modules
