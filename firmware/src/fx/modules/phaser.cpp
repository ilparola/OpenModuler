// PHASER: catena di 4-12 filtri allpass del primo ordine con frequenza mossa da un LFO
// (scala esponenziale, da 200 Hz verso l'alto in base a DEPTH) e controreazione.
// Uscita: diretto + catena a metà ciascuno, come i phaser analogici (le "tacche").
#include <cmath>
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
const char* const kStages[] = {"4", "6", "8", "12"};
constexpr Param   kParams[] = {
    {"rate", "RATE", "Hz", 0.05f, 5, 0.05f, 0.5f, 2, nullptr, 0},
    {"depth", "DEPTH", "%", 0, 100, 1, 70, 0, nullptr, 0},
    {"fb", "FEEDBACK", "%", 0, 90, 1, 40, 0, nullptr, 0},
    {"stages", "STAGES", "", 0, 3, 1, 1, 0, kStages, 4},
};

class Phaser : public Module
{
  public:
    void Init(float sr, Memory&) override { sr_ = sr; }

    void SetParams(const float* p) override
    {
        inc_    = Clamp(p[0], 0.05f, 5.f) / sr_;
        depth_  = Clamp(p[1], 0.f, 100.f) * 0.01f;
        fb_     = Clamp(p[2], 0.f, 90.f) * 0.01f;
        static const int kN[] = {4, 6, 8, 12};
        stages_ = kN[int(Clamp(p[3], 0.f, 3.f) + 0.5f)];
    }

    void Process(float* l, float* r, size_t n) override
    {
        for(size_t i = 0; i < n; i++)
        {
            // coefficiente ricalcolato ogni 8 campioni (tanf costa)
            if((count_++ & 7) == 0)
            {
                const float lfo = 0.5f + 0.5f * lfo_.Next(inc_ * 8.f);
                const float fc  = 200.f * exp2f(depth_ * 4.f * lfo);  // 200 Hz .. 3,2 kHz
                const float t   = tanf(3.14159265f * fc / sr_);
                a_              = (t - 1.f) / (t + 1.f);
            }
            const float x = 0.5f * (l[i] + r[i]);
            float       y = x + fb_ * last_;
            for(int s = 0; s < stages_; s++)
            {
                // allpass del primo ordine: y = a x + x1 - a y1
                const float o = a_ * y + x1_[s] - a_ * y1_[s];
                x1_[s]        = y;
                y1_[s]        = o;
                y             = o;
            }
            last_         = y;
            const float o = 0.5f * (x + y);
            l[i] = r[i] = o;
        }
    }

  private:
    Lfo      lfo_;
    float    sr_ = 48000.f, inc_ = 0.f, depth_ = 0.f, fb_ = 0.f, a_ = 0.f, last_ = 0.f;
    float    x1_[12] = {}, y1_[12] = {};
    int      stages_ = 6;
    uint32_t count_  = 0;
};
}  // namespace

extern const ModuleInfo kInfo_Phaser = Describe<Phaser>("PHA", "PHASER", "PHA", 0xFF8A1F, 3, kParams);
}  // namespace om::fx::modules
