// Modello dati della UI: costanti copiate identiche da simulator/ui.js (T, C, FX, L).
#pragma once
#include <cstdint>
#include "fx/registry.h"

namespace om::ui
{
// ---- tempi (T in ui.js)
namespace T
{
constexpr uint32_t kSongOverlayMs = 1500, kToastMs = 1400;
constexpr uint32_t kDoubleClickMs = 250;  // due click entro questo tempo = ESCI dalla schermata
// volume generale (encoder in LIVE): da kMasterMinDb a kMasterMaxDb, 1 dB a scatto
constexpr int      kMasterMinDb = -30, kMasterMaxDb = 12;
constexpr uint32_t kVolumeOverlayMs = 1500;
constexpr int      kCpuBase = 10, kCpuMax = 100;  // % di CPU: base = UI, USB, I/O
}  // namespace T

// ---- colori (C in ui.js)
namespace C
{
constexpr uint32_t bg = 0x000000, fg = 0xFFFFFF, dim = 0x8A8F98, dark = 0x3A3F47, panel = 0x16191E;
constexpr uint32_t bypass = 0xFF3B30, ok = 0x35D07F, warn = 0xFFB020;
}  // namespace C

// ---- effetti: vengono dal registro dei moduli (src/fx/modules/modules.def), non più da una tabella.
// FxId = indice nel registro; 0 = slot vuoto. L'ordine del registro è l'ordine della LISTA.
using Param  = fx::Param;
using FxInfo = fx::ModuleInfo;
using FxId   = uint8_t;
constexpr FxId kNoFx      = 0;
constexpr int  kMaxParams = fx::kMaxParams;
inline int           FxCount() { return fx::ModuleCount(); }
inline const FxInfo& Info(FxId f) { return fx::GetModule(f); }
inline FxId          FxById(const char* id) { return FxId(fx::FindModule(id)); }

// ---- preset
constexpr int kSlots = 8;
struct Slot
{
    FxId  fx = kNoFx;
    bool  on = false;
    float p[kMaxParams] = {};  // valori nell'ordine di FxInfo::params
};
// limiti della setlist (docs/DESIGN.md §5 e app/docs/PROTOCOLLO.md)
constexpr int kMaxSongs = 99;  // il display mostra 2 cifre
constexpr int kTitleMax = 32;  // caratteri del titolo di un brano
constexpr int kNameMax  = 24;  // caratteri del nome della setlist
constexpr int kMinBpm = 20, kMaxBpm = 300;

struct Song
{
    char     title[kTitleMax + 1];
    uint16_t bpm;
    Slot     slots[kSlots];
};

// la setlist intera: arriva dall'app (USB) e sta in flash (store/setlist_store.h)
struct Setlist
{
    char name[kNameMax + 1];
    int  count;
    Song songs[kMaxSongs];
};

// slot nuovo con i valori di default (newSlot in ui.js)
inline Slot NewSlot(FxId f)
{
    Slot s;
    s.fx = f;
    s.on = true;
    for(int i = 0; i < Info(f).np; i++)
        s.p[i] = Info(f).params[i].def;
    return s;
}

// ---- layout (L in ui.js)
namespace L
{
constexpr float ringR = 98, slotR = 15, slotSelR = 19, slotA0 = -140, slotA1 = 140;
constexpr float exitY = 208, exitW = 56, exitH = 24;
constexpr float knobR = 100, knobW = 14, knobA0 = -135, knobA1 = 135;
constexpr float listY[4] = {70, 112, 140, 180};  // riga sopra · voce · valore · riga sotto
}  // namespace L
inline float SlotAngle(int i) { return L::slotA0 + float(i) * (L::slotA1 - L::slotA0) / float(kSlots - 1); }
}  // namespace om::ui
