// Commutazione true bypass senza click (docs/montaggio/bypass-rele.md).
//   Verso EFFETTI: uscita DSP muta → relè ON → attesa assestamento → fade-in
//   Verso BYPASS:  fade-out → relè OFF
// Gira nella callback audio, campione per campione. Nessuna dipendenza dall'hardware:
// il relè si legge con RelayOn() e lo scrive chi chiama.
#pragma once
#include <cstdint>

namespace om
{
class BypassSwitch
{
  public:
    enum class State : uint8_t
    {
        Bypass,     // relè a riposo, DSP muto
        Settling,   // relè appena attivato, DSP ancora muto
        FadingIn,
        Active,     // relè attivo, DSP a pieno volume
        FadingOut,  // relè ancora attivo, DSP verso zero
    };

    void Init(float sample_rate, float settle_ms, float fade_ms)
    {
        settle_samples_ = uint32_t(sample_rate * settle_ms / 1000.f);
        fade_step_      = 1000.f / (sample_rate * fade_ms);
        state_          = State::Bypass;
        gain_           = 0.f;
        counter_        = 0;
    }

    // Stato richiesto (true = effetti). Si può chiamare in qualsiasi momento,
    // anche a metà di una transizione: riparte dal guadagno attuale, senza salti.
    void Request(bool effects) { want_effects_ = effects; }

    // Da chiamare una volta per campione. Restituisce il guadagno da applicare all'uscita DSP.
    float Process()
    {
        // 1) transizioni
        switch(state_)
        {
            case State::Bypass:
                if(want_effects_)
                {
                    state_   = State::Settling;
                    counter_ = 0;
                }
                break;
            case State::Settling:
                if(!want_effects_)
                    state_ = State::Bypass;
                else if(++counter_ >= settle_samples_)
                    state_ = State::FadingIn;
                break;
            case State::FadingIn:
            case State::Active:
                if(!want_effects_)
                    state_ = State::FadingOut;
                break;
            case State::FadingOut:
                if(want_effects_)
                    state_ = State::FadingIn;
                break;
        }
        // 2) rampa del guadagno, già nello stesso campione della transizione
        if(state_ == State::FadingIn && (gain_ += fade_step_) >= 1.f)
        {
            gain_  = 1.f;
            state_ = State::Active;
        }
        else if(state_ == State::FadingOut && (gain_ -= fade_step_) <= 0.f)
        {
            gain_  = 0.f;
            state_ = State::Bypass;
        }
        return gain_;
    }

    bool  RelayOn() const { return state_ != State::Bypass; }
    State GetState() const { return state_; }

  private:
    State    state_          = State::Bypass;
    bool     want_effects_   = false;
    float    gain_           = 0.f;
    float    fade_step_      = 0.f;
    uint32_t settle_samples_ = 0;
    uint32_t counter_        = 0;
};
}  // namespace om
