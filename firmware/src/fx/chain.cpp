#include "chain.h"
#include <cstring>
#include "registry.h"

namespace om::fx
{
void Chain::Init(float sample_rate, uint8_t* mem)
{
    sr_       = sample_rate;
    mem_      = mem;
    mix_step_ = 1.f / (0.010f * sample_rate);  // dissolvenza on/off: 10 ms
}

bool Chain::SetSlot(int slot, int module, const float* p, bool on)
{
    Slot& s = slots_[slot];
    if(module != s.module)
    {
        if(s.has_pending)
            return false;  // l'audio non ha ancora preso la consegna precedente
        // posto libero: quello che l'audio NON sta usando
        const int pi = (s.obj[0] && s.obj[0] == s.active) ? 1 : 0;
        if(s.obj[pi])
        {
            s.obj[pi]->~Module();
            s.obj[pi] = nullptr;
        }
        Module* m = nullptr;
        if(module > 0 && module <= ModuleCount())
        {
            m = GetModule(module).create(places_[slot][pi].bytes);
            Memory mem(mem_ + size_t(slot * 2 + pi) * kModuleMemBytes, kModuleMemBytes);
            m->Init(sr_, mem);
            if(mem.Failed())
            {
                m->~Module();  // memoria insufficiente: lo slot resta muto invece di rompersi
                m = nullptr;
            }
            else
                m->SetParams(p);
        }
        s.obj[pi]     = m;
        s.module      = module;
        s.pending     = m;
        s.has_pending = true;
    }
    // parametri: si scrive la copia che l'audio non legge, poi si scambia
    const int cur = s.params_cur;
    if(memcmp(s.params[cur], p, sizeof(float) * kMaxParams) != 0)
    {
        memcpy(s.params[1 - cur], p, sizeof(float) * kMaxParams);
        s.params_cur = 1 - cur;
        s.params_ver = s.params_ver + 1;
    }
    s.on = on;
    return true;
}

void Chain::Process(const float* in, float* out_l, float* out_r, size_t n)
{
    for(size_t i = 0; i < n; i++)
        out_l[i] = out_r[i] = in[i];
    float dry_l[kMaxBlock], dry_r[kMaxBlock];

    for(Slot& s : slots_)
    {
        const uint32_t c0 = cycles_ ? cycles_() : 0;
        if(s.has_pending)
        {
            s.active      = s.pending;
            s.has_pending = false;
        }
        Module* m = s.active;
        if(!m)
        {
            s.mix    = 0.f;
            s.cycles = 0;
            continue;
        }
        if(s.params_ver != s.params_seen)
        {
            s.params_seen = s.params_ver;
            m->SetParams(s.params[s.params_cur]);
        }
        const float target = s.on ? 1.f : 0.f;
        if(s.mix == 0.f && target == 0.f)
        {
            s.cycles = 0;
            continue;  // spento del tutto: non costa niente
        }
        if(s.mix == 1.f && target == 1.f)
            m->Process(out_l, out_r, n);
        else
        {
            // dissolvenza tra segnale che entra nello slot e segnale processato
            memcpy(dry_l, out_l, n * sizeof(float));
            memcpy(dry_r, out_r, n * sizeof(float));
            m->Process(out_l, out_r, n);
            for(size_t i = 0; i < n; i++)
            {
                if(s.mix < target)
                    s.mix = s.mix + mix_step_ > target ? target : s.mix + mix_step_;
                else if(s.mix > target)
                    s.mix = s.mix - mix_step_ < target ? target : s.mix - mix_step_;
                out_l[i] = dry_l[i] + s.mix * (out_l[i] - dry_l[i]);
                out_r[i] = dry_r[i] + s.mix * (out_r[i] - dry_r[i]);
            }
        }
        s.cycles = cycles_ ? cycles_() - c0 : 0;
    }
}
}  // namespace om::fx
