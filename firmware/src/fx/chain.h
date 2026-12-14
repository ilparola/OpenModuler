// Catena audio: 8 slot in serie, ognuno con un modulo del registro (o vuoto).
//
// Due mondi:
//   - loop principale: SetSlot() a ogni cambio della UI. Se il tipo di effetto cambia, il modulo
//     nuovo viene costruito e inizializzato QUI, in un posto libero dello slot, e poi consegnato.
//   - interrupt audio: Process() prende in consegna i moduli nuovi e i parametri a inizio blocco.
// Niente lock: ogni slot ha due posti (A/B) e due copie dei parametri; l'audio usa sempre l'altra.
// Accendere o spegnere uno slot fa una dissolvenza di 10 ms (niente click).
#pragma once
#include <cstddef>
#include <cstdint>
#include "module.h"

namespace om::fx
{
constexpr int kChainSlots = 8;
constexpr int kMaxBlock   = 64;

class Chain
{
  public:
    // mem: 2 * kChainSlots aree da kModuleMemBytes (SDRAM sul Daisy)
    void Init(float sample_rate, uint8_t* mem);

    // dal loop principale. module = indice del registro (0 = vuoto). p = kMaxParams valori.
    // Restituisce false se lo slot sta ancora aspettando la consegna precedente: riprovare.
    bool SetSlot(int slot, int module, const float* p, bool on);

    // dall'interrupt audio: mono in, stereo out. n <= kMaxBlock.
    void Process(const float* in, float* out_l, float* out_r, size_t n);

    // cicli CPU dell'ultimo blocco per slot (0 se non misurati: vedi SetCycleCounter)
    uint32_t SlotCycles(int slot) const { return slots_[slot].cycles; }
    void     SetCycleCounter(uint32_t (*counter)()) { cycles_ = counter; }
    int      SlotModule(int slot) const { return slots_[slot].module; }

  private:
    struct alignas(8) Place
    {
        uint8_t bytes[kModuleMaxBytes];
    };
    struct Slot
    {
        // lato loop principale
        int     module = 0;
        Module* obj[2] = {nullptr, nullptr};  // modulo costruito in place[i]
        int     param_buf = 0;
        // condivisi
        Module* volatile active  = nullptr;
        Module* volatile pending = nullptr;
        volatile bool    has_pending = false;
        volatile bool    on          = false;
        float            params[2][kMaxParams] = {};
        volatile int     params_cur  = 0;
        volatile uint32_t params_ver = 0;
        // lato audio
        uint32_t params_seen = 0;
        float    mix         = 0.f;  // 0 = slot spento, 1 = acceso
        uint32_t cycles      = 0;
    };

    float     sr_   = 48000.f;
    uint8_t*  mem_  = nullptr;
    float     mix_step_ = 0.f;
    uint32_t  (*cycles_)() = nullptr;
    Slot      slots_[kChainSlots];
    Place     places_[kChainSlots][2];
};
}  // namespace om::fx
