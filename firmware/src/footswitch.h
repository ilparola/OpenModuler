// Logica dei due footswitch: porting 1:1 di fsDown / fsUp / tick di simulator/ui.js.
// Nessuna dipendenza dall'hardware: si compila anche sul Mac per i test (firmware/test).
//   FS1 alla pressione          → BYPASS (istantaneo)
//   FS2 rilasciato prima di 600 ms → NEXT
//   FS2 tenuto 600 ms           → PREV (scatta mentre lo tieni, non al rilascio)
//   FS2 tenuto + FS1            → SCENA successiva (né bypass né cambio brano)
#pragma once
#include <cstdint>

namespace om
{
enum class FsEvent : uint8_t
{
    None,
    Bypass,
    Next,
    Prev,
    Scene,
};

class FootswitchLogic
{
  public:
    static constexpr uint32_t kLongPressMs = 600;  // = T.LONG_PRESS_MS del simulatore

    // id: 1 = FS1, 2 = FS2. now in millisecondi.
    FsEvent Down(int id, uint32_t now)
    {
        if(id == 1)
        {
            if(fs1_down_)
                return FsEvent::None;
            fs1_down_ = true;
            if(fs2_down_)
            {
                fs2_combo_ = true;
                return FsEvent::Scene;
            }
            return FsEvent::Bypass;
        }
        if(fs2_down_)
            return FsEvent::None;
        fs2_down_  = true;
        fs2_t0_    = now;
        fs2_long_  = false;
        fs2_combo_ = false;
        return FsEvent::None;
    }

    FsEvent Up(int id, uint32_t /*now*/)
    {
        if(id == 1)
        {
            fs1_down_ = false;
            return FsEvent::None;
        }
        if(!fs2_down_)
            return FsEvent::None;
        fs2_down_ = false;
        return (!fs2_long_ && !fs2_combo_) ? FsEvent::Next : FsEvent::None;
    }

    FsEvent Tick(uint32_t now)
    {
        if(fs2_down_ && !fs2_long_ && !fs2_combo_ && now - fs2_t0_ >= kLongPressMs)
        {
            fs2_long_ = true;
            return FsEvent::Prev;
        }
        return FsEvent::None;
    }

  private:
    bool     fs1_down_  = false;
    bool     fs2_down_  = false;
    bool     fs2_long_  = false;
    bool     fs2_combo_ = false;
    uint32_t fs2_t0_    = 0;
};

// Antirimbalzo per un contatto meccanico: lo stato cambia solo dopo kStableMs letture uguali.
class Debouncer
{
  public:
    static constexpr uint8_t kStableMs = 5;

    // Chiamare ogni millisecondo con la lettura grezza (true = premuto).
    // Restituisce +1 alla pressione, -1 al rilascio, 0 altrimenti.
    int Update(bool raw)
    {
        if(raw == state_)
        {
            count_ = 0;
            return 0;
        }
        if(++count_ < kStableMs)
            return 0;
        count_ = 0;
        state_ = raw;
        return state_ ? 1 : -1;
    }
    bool Pressed() const { return state_; }

  private:
    bool    state_ = false;
    uint8_t count_ = 0;
};
}  // namespace om
