// OCTAVER analogico (stile anni '80): per strumento monofonico, una nota alla volta.
//   SUB -1: il segnale filtrato viene moltiplicato per un'onda quadra a metà frequenza,
//           ottenuta da un flip-flop che cambia stato a ogni ciclo della nota (con isteresi).
//   UP +1:  raddrizzatore a doppia semionda (|x|) senza la componente continua: raddoppia la frequenza.
//   DRY:    livello del segnale pulito.
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
constexpr Param kParams[] = {
    {"sub", "SUB -1", "%", 0, 100, 1, 60, 0, nullptr, 0},
    {"up", "UP +1", "%", 0, 100, 1, 0, 0, nullptr, 0},
    {"dry", "DRY", "%", 0, 100, 1, 70, 0, nullptr, 0},
};

class Octaver : public Module
{
  public:
    void Init(float sr, Memory&) override
    {
        k_detect_ = OnePoleCoeff(700.f, sr);   // pulisce le armoniche per contare i cicli
        k_sub_    = OnePoleCoeff(1200.f, sr);  // ammorbidisce il sub
        k_env_    = OnePoleCoeff(15.f, sr);
        k_dc_     = OnePoleCoeff(30.f, sr);
        k_smooth_ = OnePoleCoeff(20.f, sr);
    }

    void SetParams(const float* p) override
    {
        sub_t_ = Clamp(p[0], 0.f, 100.f) * 0.01f;
        up_t_  = Clamp(p[1], 0.f, 100.f) * 0.01f;
        dry_t_ = Clamp(p[2], 0.f, 100.f) * 0.01f;
    }

    void Process(float* l, float* r, size_t n) override
    {
        for(size_t i = 0; i < n; i++)
        {
            sub_ += k_smooth_ * (sub_t_ - sub_);
            up_ += k_smooth_ * (up_t_ - up_);
            dry_ += k_smooth_ * (dry_t_ - dry_);
            const float x = 0.5f * (l[i] + r[i]);
            // rilevamento dei cicli: due poli passa-basso + isteresi proporzionale all'inviluppo
            const float f   = lp2_.Process(lp1_.Process(x, k_detect_), k_detect_);
            const float a   = f < 0.f ? -f : f;
            const float env = env_.Process(a, k_env_);
            const float th  = 0.15f * env + 1e-5f;
            if(!high_ && f > th)
            {
                high_ = true;
                flip_ = -flip_;  // un cambio per ciclo → metà frequenza
            }
            else if(high_ && f < -th)
                high_ = false;
            const float sub = sub_lp_.Process(f * flip_, k_sub_) * 1.6f;
            // ottava sopra: |x| meno la sua media (la continua)
            const float ax = x < 0.f ? -x : x;
            const float up = (ax - dc_.Process(ax, k_dc_)) * 1.4f;
            const float o  = dry_ * x + sub_ * sub + up_ * up;
            l[i] = r[i] = o;
        }
    }

  private:
    OnePole lp1_, lp2_, env_, sub_lp_, dc_;
    float   k_detect_ = 0.f, k_sub_ = 0.f, k_env_ = 0.f, k_dc_ = 0.f, k_smooth_ = 0.f;
    float   sub_t_ = 0.f, up_t_ = 0.f, dry_t_ = 1.f, sub_ = 0.f, up_ = 0.f, dry_ = 1.f;
    float   flip_ = 1.f;
    bool    high_ = false;
};
}  // namespace

extern const ModuleInfo kInfo_Octaver
    = Describe<Octaver>("OCT", "OCTAVER", "OCT", 0x35D07F, 2, kParams);
}  // namespace om::fx::modules
