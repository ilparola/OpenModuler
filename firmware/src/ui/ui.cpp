// Macchina a stati della UI: porting di encRotate / encClick / fsDown / fsUp / tick di simulator/ui.js.
#include "ui.h"
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstring>

namespace om::ui
{
namespace
{
template <typename V>
V Clamp(V v, V a, V b)
{
    return v < a ? a : (v > b ? b : v);
}
constexpr const char* kScenes = "ABCD";
}  // namespace

void FormatValue(const Param& q, float v, char* out, int cap)
{
    if(q.opts)
    {
        snprintf(out, size_t(cap), "%s", q.opts[Clamp(int(lroundf(v)), 0, q.nopts - 1)]);
        return;
    }
    // printf di newlib-nano non stampa i float: si arrotonda a intero scalato (toFixed di JS)
    long scale = 1;
    for(int i = 0; i < q.dec; i++)
        scale *= 10;
    const long m   = lroundf(v * float(scale));
    const long a   = m < 0 ? -m : m;
    const char* sg = m < 0 ? "-" : "";
    if(q.dec)
        snprintf(out, size_t(cap), "%s%ld.%0*ld", sg, a / scale, int(q.dec), a % scale);
    else
        snprintf(out, size_t(cap), "%s%ld", sg, a);
}

void Ui::Init(Song* songs, int count, uint32_t now, EmitFn emit)
{
    saved_ = songs;
    count_ = count;
    emit_  = emit;
    LoadSong(0, now);
}

void Ui::LoadSong(int i, uint32_t now)
{
    song_ = i;
    memcpy(work_, saved_[i].slots, sizeof(work_));
    dirty_ = false;
    scene_ = 0;
    beat0_ = now;
    Changed();
}

bool Ui::AnyOn() const
{
    for(const Slot& s : work_)
        if(s.fx != kNoFx && s.on)
            return true;
    return false;
}

int Ui::Cpu(const Slot* slots) const
{
    int c = T::kCpuBase;
    for(int i = 0; i < kSlots; i++)
        c += Info(slots[i].fx).cost;
    return c;
}

int Ui::CpuWith(int i, FxId f) const
{
    Slot w[kSlots];
    memcpy(w, work_, sizeof(w));
    w[i].fx = f;
    return Cpu(w);
}

void Ui::Toast(const char* msg, uint32_t now, uint32_t color)
{
    snprintf(toast_, sizeof(toast_), "%s", msg);
    toast_color_ = color;
    toast_until_ = now + T::kToastMs;
}

void Ui::Emit(const char* fmt, ...) const
{
    if(!emit_)
        return;
    char    buf[128];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    emit_(buf);
}

void Ui::GoSong(int dir, uint32_t now)
{
    // la setlist è un anello: dopo l'ultimo brano torna il primo, prima del primo l'ultimo
    const int  n         = ((song_ + dir) % count_ + count_) % count_;
    const bool was_dirty = dirty_;
    mode_                = Mode::Live;
    Changed();
    LoadSong(n, now);
    overlay_       = Overlay::Song;
    overlay_dir_   = dir;
    overlay_until_ = now + T::kSongOverlayMs;
    Emit("%s -> %d. %s%s", dir > 0 ? "NEXT" : "PREV", n + 1, saved_[n].title,
         was_dirty ? " (modifiche non salvate scartate)" : "");
}

// -------------------------------------------------- comandi dall'app
void Ui::Reload(int count, int song, uint32_t now)
{
    count_         = count;
    mode_          = Mode::Live;
    overlay_       = Overlay::None;
    click_pending_ = false;
    LoadSong(Clamp(song, 0, count_ - 1), now);
}

void Ui::SelectSong(int i, uint32_t now)
{
    if(i < 0 || i >= count_)
        return;
    const int dir  = i >= song_ ? +1 : -1;
    mode_          = Mode::Live;
    click_pending_ = false;
    LoadSong(i, now);
    overlay_       = Overlay::Song;
    overlay_dir_   = dir;
    overlay_until_ = now + T::kSongOverlayMs;
    Emit("App -> %d. %s", i + 1, saved_[i].title);
}

void Ui::SetWork(const Slot* slots, uint32_t)
{
    // se sul pedale si stava modificando uno slot che ora ha un altro effetto, si torna in LIVE
    const bool same = sel_ < kSlots && slots[sel_].fx == work_[sel_].fx;
    if(!((mode_ == Mode::Effetto || mode_ == Mode::Knob || mode_ == Mode::Banco) && (same || mode_ == Mode::Banco)))
        mode_ = Mode::Live;
    memcpy(work_, slots, sizeof(work_));
    dirty_ = true;
    Changed();
}

void Ui::SetParam(int slot, int param, float v)
{
    if(slot < 0 || slot >= kSlots || work_[slot].fx == kNoFx || param < 0 || param >= Info(work_[slot].fx).np)
        return;
    work_[slot].p[param] = v;
    dirty_               = true;
    Changed();
}

void Ui::SavedFromApp()
{
    memcpy(work_, saved_[song_].slots, sizeof(work_));
    dirty_ = false;
    Changed();
}

float Ui::MasterGain() const { return powf(10.f, float(master_db_) / 20.f); }

void Ui::SetMasterDb(int db, uint32_t now)
{
    db = Clamp(db, T::kMasterMinDb, T::kMasterMaxDb);
    if(db == master_db_)
        return;
    master_db_ = db;
    if(mode_ == Mode::Live)  // come girando l'encoder: la schermata del volume per un attimo
    {
        overlay_       = Overlay::Volume;
        overlay_until_ = now + T::kVolumeOverlayMs;
    }
    Changed();
    Emit("Volume %+d dB (app)", db);
}

// -------------------------------------------------- encoder
void Ui::EncRotate(int d, uint32_t now)
{
    const uint32_t dt = now - last_detent_;
    last_detent_      = now;
    switch(mode_)
    {
        case Mode::Live:  // volume generale
        {
            const int db = Clamp(master_db_ + d, T::kMasterMinDb, T::kMasterMaxDb);
            overlay_       = Overlay::Volume;
            overlay_until_ = now + T::kVolumeOverlayMs;
            if(db != master_db_)
            {
                master_db_ = db;
                Emit("Volume %+d dB", db);
            }
            break;
        }
        case Mode::Banco: sel_ = (sel_ + d + 2 * (kSlots + 1)) % (kSlots + 1); break;
        case Mode::Effetto: item_ = Clamp(item_ + d, 0, EffCount() - 1); break;
        case Mode::Lista: item_ = Clamp(item_ + d, 0, ListCount() - 1); break;
        case Mode::Salva: item_ = Clamp(item_ + d, 0, kSalvaCount - 1); break;
        case Mode::Knob:
        {
            Slot&        s = work_[sel_];
            const Param& q = Info(s.fx).params[param_];
            float&       v = s.p[param_];
            if(q.opts)
                v = float(Clamp(int(lroundf(v)) + d, 0, q.nopts - 1));
            else
            {
                const int acc = dt < 30 ? 8 : dt < 60 ? 4 : dt < 120 ? 2 : 1;  // accelerazione
                const float nv = v + float(d) * q.step * float(acc);
                v = Clamp(roundf(nv / q.step) * q.step, q.min, q.max);
            }
            dirty_ = true;
            edit_count_++;
            break;
        }
    }
    Changed();
}

void Ui::EncClick(uint32_t now)
{
    if(mode_ == Mode::Live && (overlay_ == Overlay::None || overlay_ == Overlay::Volume))
    {
        click_pending_ = false;
        overlay_       = Overlay::None;  // il click chiude anche il volume
        Click(now);  // in LIVE non c'è niente da cui uscire: nessuna attesa
        return;
    }
    if(click_pending_ && now - click_t0_ <= T::kDoubleClickMs)
    {
        click_pending_ = false;
        Back();
        return;
    }
    click_pending_ = true;
    click_t0_      = now;
}

void Ui::Back()
{
    Changed();
    switch(mode_)
    {
        case Mode::Live: break;
        case Mode::Banco:  // = ESCI
            sel_ = kExit;
            if(dirty_)
            {
                mode_ = Mode::Salva;
                item_ = 0;
            }
            else
                mode_ = Mode::Live;
            break;
        case Mode::Effetto: mode_ = Mode::Banco; break;  // = ESCI
        case Mode::Knob: mode_ = Mode::Effetto; break;    // = OK (il valore è già applicato)
        case Mode::Lista:                                 // = ANNULLA
            mode_ = work_[sel_].fx != kNoFx ? list_ret_ : Mode::Banco;
            if(mode_ == Mode::Effetto)
                item_ = Info(work_[sel_].fx).np + 1;  // torna su CAMBIA EFFETTO
            break;
        case Mode::Salva:  // = ANNULLA
            mode_ = Mode::Banco;
            sel_  = kExit;
            break;
    }
    Emit("Doppio click: indietro");
}

void Ui::Click(uint32_t now)
{
    Changed();
    switch(mode_)
    {
        case Mode::Live:
        {
            mode_ = Mode::Banco;
            sel_  = 0;
            for(int i = 0; i < kSlots; i++)
                if(work_[i].fx != kNoFx)
                {
                    sel_ = i;
                    break;
                }
            break;
        }
        case Mode::Banco:
            if(sel_ == kExit)
            {
                if(dirty_)
                {
                    mode_ = Mode::Salva;
                    item_ = 0;
                }
                else
                    mode_ = Mode::Live;
            }
            else if(work_[sel_].fx == kNoFx)
            {
                mode_     = Mode::Lista;
                list_ret_ = Mode::Banco;
                item_     = 0;
            }
            else
            {
                mode_ = Mode::Effetto;
                item_ = 0;
            }
            break;
        case Mode::Effetto:
        {
            Slot&     s  = work_[sel_];
            const int np = Info(s.fx).np;
            if(item_ == 0)
            {
                const bool before = Bypassed();
                s.on              = !s.on;
                dirty_            = true;
                edit_count_++;
                Emit("%s %s", Info(s.fx).name, s.on ? "ON" : "OFF");
                if(before != Bypassed())
                    Emit(Bypassed() ? "Rele' -> BYPASS (nessun effetto attivo)" : "Rele' -> EFFETTI");
            }
            else if(item_ == np + 1)
            {
                mode_     = Mode::Lista;
                list_ret_ = Mode::Effetto;
                item_     = int(s.fx) - 1;
            }
            else if(item_ == np + 2)
                mode_ = Mode::Banco;
            else
            {
                mode_  = Mode::Knob;
                param_ = item_ - 1;
            }
            break;
        }
        case Mode::Knob: mode_ = Mode::Effetto; break;
        case Mode::Lista:
        {
            Slot& cur = work_[sel_];
            if(item_ == ListCancel())
            {
                mode_ = cur.fx != kNoFx ? list_ret_ : Mode::Banco;
                break;
            }
            if(item_ == ListNone())
            {
                if(cur.fx != kNoFx)
                {
                    cur    = Slot();
                    dirty_ = true;
                    edit_count_++;
                    Emit("Slot %d svuotato", sel_ + 1);
                }
                mode_ = Mode::Banco;
                break;
            }
            const FxId f = FxId(item_ + 1);
            if(cur.fx == f)
            {
                mode_ = Mode::Effetto;
                item_ = 0;
                break;
            }
            if(CpuWith(sel_, f) > T::kCpuMax)
            {
                Toast("CPU insufficiente", now, C::warn);
                break;
            }
            Slot ns = NewSlot(f);
            if(cur.fx != kNoFx)
            {
                ns.on = cur.on;
                Emit("Slot %d: %s -> %s", sel_ + 1, Info(cur.fx).name, Info(f).name);
            }
            else
                Emit("Slot %d: %s", sel_ + 1, Info(f).name);
            cur    = ns;
            dirty_ = true;
            edit_count_++;
            mode_  = Mode::Effetto;
            item_  = 0;
            break;
        }
        case Mode::Salva:
            if(item_ == 0)
            {
                memcpy(saved_[song_].slots, work_, sizeof(work_));
                dirty_ = false;
                save_count_++;
                edit_count_++;
                mode_  = Mode::Live;
                Toast("SALVATO", now, C::ok);
                Emit("Preset \"%s\" salvato", saved_[song_].title);
            }
            else if(item_ == 1)
            {
                mode_ = Mode::Live;
                Toast("NON SALVATO", now, C::dim);
            }
            else
            {
                mode_ = Mode::Banco;
                sel_  = kExit;
            }
            break;
    }
}

// -------------------------------------------------- footswitch (la temporizzazione è in FootswitchLogic)
void Ui::OnFootswitch(FsEvent e, uint32_t now)
{
    if(e != FsEvent::None)
        click_pending_ = false;  // un footswitch riporta in LIVE: il click in sospeso non vale più
    switch(e)
    {
        case FsEvent::Bypass:
            manual_bypass_ = !manual_bypass_;  // istantaneo, alla pressione
            mode_          = Mode::Live;
            Emit(manual_bypass_ ? "FS1: BYPASS ON (rele' a riposo)" : "FS1: BYPASS OFF");
            break;
        case FsEvent::Scene:
        {
            scene_ = (scene_ + 1) % 4;
            mode_  = Mode::Live;
            char t[16];
            snprintf(t, sizeof(t), "SCENA %c", kScenes[scene_]);
            Toast(t, now);
            Emit("SCENA -> %c (FS2 + FS1)", kScenes[scene_]);
            break;
        }
        case FsEvent::Next: GoSong(+1, now); break;
        case FsEvent::Prev: GoSong(-1, now); break;
        default: return;
    }
    Changed();
}

void Ui::Tick(uint32_t now)
{
    if(click_pending_ && now - click_t0_ > T::kDoubleClickMs)
    {
        click_pending_ = false;
        Click(now);
    }
    if(overlay_ != Overlay::None && now > overlay_until_)
    {
        overlay_ = Overlay::None;
        Changed();
    }
    if(toast_[0] && now > toast_until_)
    {
        toast_[0] = 0;
        Changed();
    }
    // puntino del tempo: acceso nei primi 90 ms di ogni battito (si vede solo in LIVE)
    const uint32_t period = 60000u / saved_[song_].bpm;
    const bool     beat   = (now - beat0_) % period < 90;
    if(beat != beat_)
    {
        beat_ = beat;
        if(mode_ == Mode::Live && overlay_ == Overlay::None)
            Changed();
    }
}
}  // namespace om::ui
