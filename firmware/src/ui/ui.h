// Interfaccia del pedale: porting 1:1 della macchina a stati e del disegno di simulator/ui.js.
//   EncRotate / EncClick  ← encoder (doppio click = ESCI / ANNULLA della schermata corrente)
//   OnFootswitch          ← eventi di FootswitchLogic (footswitch.h): BYPASS, NEXT, PREV, SCENA
//   Tick                  ← ogni millisecondo: scadenze di overlay e toast, puntino del tempo
//   Render                → disegna la schermata corrente
// La logica (ui.cpp) non dipende dal display e si prova sul Mac; il disegno sta in ui_draw.cpp.
#pragma once
#include <cstdint>
#include "footswitch.h"
#include "model.h"

namespace om::gfx
{
class Gfx;
}

namespace om::ui
{
enum class Mode : uint8_t
{
    Live,
    Banco,
    Effetto,
    Knob,
    Lista,
    Salva,
};

class Ui
{
  public:
    using EmitFn = void (*)(const char* msg);  // messaggi per il log (emit in ui.js)

    static constexpr int kExit = kSlots;  // voce ESCI nel BANCO

    // songs: preset salvati (modificati da SALVA), fino a kMaxSongs. Restano di chi chiama.
    void Init(Song* songs, int count, uint32_t now, EmitFn emit = nullptr);

    void EncRotate(int d, uint32_t now);
    // pressione del pulsante: in LIVE agisce subito; altrove aspetta kDoubleClickMs per capire
    // se è un doppio click (risolto in Tick)
    void EncClick(uint32_t now);
    void OnFootswitch(FsEvent e, uint32_t now);
    void Tick(uint32_t now);
    void Render(gfx::Gfx& g) const;

    // cresce a ogni cambiamento visibile: se è diverso dall'ultimo disegnato, ridisegna
    uint32_t Version() const { return version_; }

    bool        Bypassed() const { return manual_bypass_ || !AnyOn(); }
    const Slot* Work() const { return work_; }
    Mode        GetMode() const { return mode_; }
    int         SongIndex() const { return song_; }
    int         Scene() const { return scene_; }
    bool        Dirty() const { return dirty_; }
    int         Selected() const { return sel_; }
    int         Item() const { return item_; }
    int         Cpu() const { return Cpu(work_); }
    // volume generale dell'uscita effetti, in dB (encoder in LIVE). Non fa parte dei preset.
    int   MasterDb() const { return master_db_; }
    float MasterGain() const;  // lineare
    void  SetMasterDb(int db, uint32_t now);  // dall'app (limitato a kMasterMinDb..kMasterMaxDb)

    // ---- comandi dall'app (USB, link/link.h). Non contano come modifiche fatte sul pedale.
    // la setlist è cambiata tutta (nuovi brani): riparte dal brano `song` (limitato ai brani presenti)
    void Reload(int count, int song, uint32_t now);
    // passa al brano i (come FS2, con la schermata del numero)
    void SelectSong(int i, uint32_t now);
    // copia di lavoro del brano attuale sostituita dall'app (si sente subito, "NON SALVATO")
    void SetWork(const Slot* slots, uint32_t now);
    // un parametro della copia di lavoro (valore già nei limiti)
    void SetParam(int slot, int param, float v);
    // il preset del brano attuale è stato salvato dall'app: la copia di lavoro lo segue
    void SavedFromApp();

    // contatori per main.cpp: SALVA sul pedale (→ flash) e modifiche fatte con l'encoder (→ app)
    uint32_t SaveCount() const { return save_count_; }
    uint32_t EditCount() const { return edit_count_; }

  private:
    // voci di EFFETTO: 0 = ON/OFF, 1..np = parametri, np+1 = CAMBIA EFFETTO, np+2 = ESCI
    int EffCount() const { return Info(work_[sel_].fx).np + 3; }
    // voci di LISTA: 0..N-1 = moduli in ordine di registro, N = NESSUNO, N+1 = ANNULLA
    static int ListNone() { return FxCount(); }
    static int ListCancel() { return FxCount() + 1; }
    static int ListCount() { return FxCount() + 2; }
    static constexpr int kSalvaCount = 3;  // SALVA · NON SALVARE · ANNULLA

    void Click(uint32_t now);  // click singolo (encClick di ui.js)
    void Back();               // doppio click: la voce ESCI / ANNULLA del contesto
    void LoadSong(int i, uint32_t now);
    void GoSong(int dir, uint32_t now);
    bool AnyOn() const;
    int  Cpu(const Slot* slots) const;
    int  CpuWith(int i, FxId f) const;
    void Toast(const char* msg, uint32_t now, uint32_t color = C::fg);
    void Emit(const char* fmt, ...) const;
    void Changed() { version_++; }

    // disegno (ui_draw.cpp)
    void DrawSlots(gfx::Gfx& g, bool highlight) const;
    void DrawLive(gfx::Gfx& g) const;
    void DrawBanco(gfx::Gfx& g) const;
    void DrawEffetto(gfx::Gfx& g) const;
    void DrawKnob(gfx::Gfx& g) const;
    void DrawLista(gfx::Gfx& g) const;
    void DrawSalva(gfx::Gfx& g) const;
    void DrawOverlay(gfx::Gfx& g) const;
    void DrawVolume(gfx::Gfx& g) const;
    bool ListDisabled(FxId f) const;

    Song*  saved_ = nullptr;
    int    count_ = 0;
    EmitFn emit_  = nullptr;

    Mode mode_ = Mode::Live;
    int  song_ = 0;
    Slot work_[kSlots];  // copia di lavoro del preset corrente
    bool dirty_ = false;
    int  sel_   = 0;      // slot selezionato (o kExit)
    int  item_  = 0;      // voce selezionata nelle liste
    int  param_ = 0;      // parametro in modifica (MANOPOLA)
    Mode list_ret_ = Mode::Banco;
    bool manual_bypass_ = false;
    int  scene_ = 0;
    uint32_t last_detent_ = 0;
    int      master_db_   = 0;
    bool     click_pending_ = false;
    uint32_t click_t0_      = 0;
    uint32_t beat0_ = 0;
    bool     beat_  = false;

    enum class Overlay : uint8_t { None, Song, Volume };
    Overlay  overlay_ = Overlay::None;
    int      overlay_dir_ = 0;
    uint32_t overlay_until_ = 0;

    char     toast_[32] = "";
    uint32_t toast_color_ = 0;
    uint32_t toast_until_ = 0;

    uint32_t version_ = 1;
    uint32_t save_count_ = 0;
    uint32_t edit_count_ = 0;
};

// Testo del valore di un parametro (fmt in ui.js): "625", "0.60", "SINE"
void FormatValue(const Param& q, float v, char* out, int cap);
}  // namespace om::ui
