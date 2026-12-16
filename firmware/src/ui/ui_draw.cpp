// Disegno delle schermate: porting di drawSlots ... render di simulator/ui.js (coordinate identiche).
#include <cstdio>
#include <cstring>
#include "gfx/gfx.h"
#include "ui.h"

namespace om::ui
{
using gfx::Gfx;
namespace F = gfx;  // font: F::kFont_xs ... F::kFont_huge

namespace
{
constexpr uint32_t kNone = 0xFFFFFFFFu;  // "nessun colore" (null in ui.js)
constexpr const char* kScenes = "ABCD";

// toglie l'ultimo carattere UTF-8 e gli spazi finali
void TrimLast(char* s)
{
    size_t n = strlen(s);
    while(n && (uint8_t(s[n - 1]) & 0xC0) == 0x80)
        n--;
    if(n)
        n--;
    while(n && s[n - 1] == ' ')
        n--;
    s[n] = 0;
}

// a capo su massimo 2 righe; se non ci sta, la seconda finisce con "…" (wrap in ui.js)
int Wrap(const Gfx& g, const char* text, const gfx::Font& f, float max_w, char out[2][64])
{
    char lines[8][64] = {};
    int  n            = 0;
    char cur[64]      = "";
    char buf[128];
    snprintf(buf, sizeof(buf), "%s", text);
    char* save = nullptr;
    for(char* w = strtok_r(buf, " ", &save); w; w = strtok_r(nullptr, " ", &save))
    {
        char t[64];
        snprintf(t, sizeof(t), "%s%s%s", cur, cur[0] ? " " : "", w);
        if(g.TextWidth(t, f) <= max_w || !cur[0])
            snprintf(cur, sizeof(cur), "%s", t);
        else
        {
            if(n < 8)
                snprintf(lines[n++], 64, "%s", cur);
            snprintf(cur, sizeof(cur), "%s", w);
        }
    }
    if(cur[0] && n < 8)
        snprintf(lines[n++], 64, "%s", cur);
    snprintf(out[0], 64, "%s", lines[0]);
    if(n <= 2)
    {
        snprintf(out[1], 64, "%s", n == 2 ? lines[1] : "");
        return n;
    }
    char last[192];
    snprintf(last, sizeof(last), "%s", lines[1]);
    for(int i = 2; i < n; i++)
        snprintf(last + strlen(last), sizeof(last) - strlen(last), " %s", lines[i]);
    char t[200];
    while(strlen(last) > 1)
    {
        snprintf(t, sizeof(t), "%s…", last);
        if(g.TextWidth(t, f) <= max_w)
            break;
        TrimLast(last);
    }
    snprintf(out[1], 64, "%s…", last);
    return 2;
}

bool EndsWithEllipsis(const char* s)
{
    const size_t n = strlen(s);
    return n >= 3 && strcmp(s + n - 3, "…") == 0;
}

// maiuscole, anche delle lettere accentate di Latin-1 (titoli in italiano)
void ToUpper(const char* in, char* out, size_t cap)
{
    size_t o = 0;
    for(const uint8_t* p = (const uint8_t*)in; *p && o + 2 < cap; p++)
    {
        if(*p >= 'a' && *p <= 'z')
            out[o++] = char(*p - 32);
        else if(*p == 0xC3 && p[1] >= 0xA0 && p[1] <= 0xBE && p[1] != 0xB7)
        {
            out[o++] = char(0xC3);
            out[o++] = char(*++p - 0x20);
        }
        else
            out[o++] = char(*p);
    }
    out[o] = 0;
}

// una voce di lista rotativa (labelOf / valueOf / colorOf / disabledOf in ui.js)
struct ListItem
{
    char     label[24] = "";
    uint32_t color     = kNone;
    char     val[32]   = "";
    uint32_t vcolor    = kNone;
    bool     dis       = false;
};

// lista rotativa: voce corrente grande al centro, precedente e successiva piccole (drawList)
template <typename ItemOf>
void DrawList(Gfx& g, int n, int idx, ItemOf item_of)
{
    const float* y = L::listY;
    ListItem     it;
    if(idx > 0)
    {
        it = ListItem();
        item_of(idx - 1, it);
        g.Text(it.label, 120, y[0], F::kFont_m, C::dark);
    }
    if(idx < n - 1)
    {
        it = ListItem();
        item_of(idx + 1, it);
        g.Text(it.label, 120, y[3], F::kFont_m, C::dark);
    }
    it = ListItem();
    item_of(idx, it);
    const gfx::Font& lf = g.TextWidth(it.label, F::kFont_xl) > 170 ? F::kFont_l : F::kFont_xl;
    g.Text(it.label, 120, y[1], lf, it.dis ? C::dark : (it.color != kNone ? it.color : C::fg));
    if(it.val[0])
        g.Text(it.val, 120, y[2], F::kFont_m, it.vcolor != kNone ? it.vcolor : C::dim);
    // indicatore di posizione a destra
    const float span = 50, a0 = 90 - span / 2;
    for(int i = 0; i < n; i++)
    {
        float x, yy;
        Gfx::Polar(108, a0 + (n == 1 ? span / 2 : float(i) * span / float(n - 1)), x, yy);
        g.Circle(x, yy, i == idx ? 3 : 2, i == idx ? C::fg : C::dark);
    }
}

void DrawExit(Gfx& g, bool sel)
{
    const float x = 120 - L::exitW / 2, y = L::exitY - L::exitH / 2;
    if(sel)
    {
        g.RRect(x, y, L::exitW, L::exitH, 12, C::fg);
        g.Text("ESCI", 120, L::exitY + 1, F::kFont_s, 0x000000);
    }
    else
    {
        g.RRect(x, y, L::exitW, L::exitH, 12, C::dark, false, 2);
        g.Text("ESCI", 120, L::exitY + 1, F::kFont_s, C::dim);
    }
}
}  // namespace

void Ui::DrawSlots(Gfx& g, bool highlight) const
{
    const bool bypassed = Bypassed();
    for(int i = 0; i < kSlots; i++)
    {
        const Slot& s = work_[i];
        float       x, y;
        Gfx::Polar(L::ringR, SlotAngle(i), x, y);
        const bool  is_sel     = highlight && sel_ == i;
        const float r          = is_sel ? L::slotSelR : L::slotR;
        const bool  dim_others = highlight && !is_sel;
        if(s.fx == kNoFx)
        {
            if(is_sel)
            {
                g.Ring(x, y, r, 2, C::fg);
                g.Text("+", x, y, F::kFont_m, C::fg);
            }
            else
                g.Circle(x, y, 3, C::dark);
            continue;
        }
        const uint32_t col    = Info(s.fx).color;
        const bool     active = s.on && !bypassed;
        if(active)
        {
            g.Circle(x, y, r, dim_others ? gfx::Shade(col, 0.45f) : col);
            g.Text(Info(s.fx).abbr, x, y + 1, F::kFont_xs, 0x000000);
        }
        else
        {
            g.Circle(x, y, r, C::panel);
            g.Ring(x, y, r - 1, 2,
                   dim_others ? gfx::Shade(col, 0.3f) : gfx::Shade(col, s.on ? 0.55f : 0.75f));
            g.Text(Info(s.fx).abbr, x, y + 1, F::kFont_xs, dim_others ? C::dark : C::dim);
        }
        // bordo di selezione DENTRO la circonferenza dell'icona: 98 + 19 = 117 px < 120
        if(is_sel)
            g.Ring(x, y, r - 1.5f, 3, C::fg);
    }
}

void Ui::DrawLive(Gfx& g) const
{
    const Song& sg       = saved_[song_];
    const bool  bypassed = Bypassed();
    DrawSlots(g, false);
    if(bypassed)
        g.Ring(120, 120, 117, 3, C::bypass);

    char t[64];
    snprintf(t, sizeof(t), "%02d / %d", song_ + 1, count_);
    g.Text(t, 120, 64, F::kFont_s, C::dim);

    // titolo: font xl su max 2 righe; se non ci sta, font l; solo allora "…"
    char up[128];
    ToUpper(sg.title, up, sizeof(up));
    char lines[2][64];
    int  n  = Wrap(g, up, F::kFont_xl, 150, lines);
    bool xl = !EndsWithEllipsis(lines[0]) && !(n == 2 && EndsWithEllipsis(lines[1]));
    const gfx::Font& tf = xl ? F::kFont_xl : F::kFont_l;
    if(!xl)
        n = Wrap(g, up, tf, 164, lines);
    const float lh = xl ? 26 : 21;
    const float y0 = n == 1 ? 112 : 112 - lh / 2;
    for(int i = 0; i < n; i++)
        g.Text(lines[i], 120, y0 + float(i) * lh, tf, C::fg);

    snprintf(t, sizeof(t), "%d BPM · SC. %c", sg.bpm, kScenes[scene_]);
    const float bw = g.TextWidth(t, F::kFont_m);
    g.Circle(120 - bw / 2 - 8, 156, 4, beat_ ? C::fg : C::dark);
    g.Text(t, 120 + 4, 156, F::kFont_m, C::dim);
    if(bypassed)
        g.Text(manual_bypass_ ? "BYPASS" : "BYPASS · NESSUN FX", 120, 182,
               manual_bypass_ ? F::kFont_m : F::kFont_xs, C::bypass);
    else if(dirty_)
        g.Text("● NON SALVATO", 120, 182, F::kFont_xs, C::warn);
}

void Ui::DrawBanco(Gfx& g) const
{
    DrawSlots(g, true);
    DrawExit(g, sel_ == kExit);
    g.Text("BANCO", 120, 60, F::kFont_s, C::dim);
    char t[32];
    if(sel_ == kExit)
    {
        g.Text("ESCI", 120, 108, F::kFont_xl, C::fg);
        g.Text(dirty_ ? "modifiche da salvare" : "torna a LIVE", 120, 136, F::kFont_s,
               dirty_ ? C::warn : C::dim);
    }
    else
    {
        const Slot& s = work_[sel_];
        if(s.fx == kNoFx)
        {
            g.Text("VUOTO", 120, 108, F::kFont_xl, C::dim);
            g.Text("click: aggiungi", 120, 136, F::kFont_s, C::dim);
        }
        else
        {
            const FxInfo& fx = Info(s.fx);
            g.Text(fx.name, 120, 106, strlen(fx.name) > 8 ? F::kFont_l : F::kFont_xl, fx.color);
            g.RRect(100, 124, 40, 20, 10, s.on ? C::ok : C::panel);
            if(!s.on)
                g.RRect(100, 124, 40, 20, 10, C::dark, false, 2);
            g.Text(s.on ? "ON" : "OFF", 120, 135, F::kFont_s, s.on ? 0x000000 : C::dim);
        }
        snprintf(t, sizeof(t), "SLOT %d/%d", sel_ + 1, kSlots);
        g.Text(t, 120, 160, F::kFont_xs, C::dim);
    }
    const int c = Cpu();
    snprintf(t, sizeof(t), "CPU %d%%", c);
    g.Text(t, 120, 176, F::kFont_xs, c > 85 ? C::warn : C::dark);
}

void Ui::DrawEffetto(Gfx& g) const
{
    const Slot&   s  = work_[sel_];
    const FxInfo& fx = Info(s.fx);
    g.Arc(120, 120, 114, 6, -40, 40, fx.color);
    g.Text(fx.name, 120, 34, F::kFont_m, fx.color);
    DrawList(g, EffCount(), item_, [&](int i, ListItem& it) {
        if(i == 0)
        {
            snprintf(it.label, sizeof(it.label), "ON/OFF");
            snprintf(it.val, sizeof(it.val), "%s", s.on ? "ON" : "OFF");
            it.vcolor = s.on ? C::ok : C::bypass;
        }
        else if(i == fx.np + 1)
            snprintf(it.label, sizeof(it.label), "CAMBIA EFFETTO");
        else if(i == fx.np + 2)
        {
            snprintf(it.label, sizeof(it.label), "ESCI");
            snprintf(it.val, sizeof(it.val), "torna al BANCO");
            it.vcolor = C::dim;
        }
        else
        {
            const Param& q = fx.params[i - 1];
            snprintf(it.label, sizeof(it.label), "%s", q.n);
            char v[16];
            FormatValue(q, s.p[i - 1], v, sizeof(v));
            snprintf(it.val, sizeof(it.val), q.u[0] ? "%s %s" : "%s", v, q.u);
            it.vcolor = fx.color;
        }
    });
}

void Ui::DrawKnob(Gfx& g) const
{
    const Slot&   s  = work_[sel_];
    const FxInfo& fx = Info(s.fx);
    const Param&  q  = fx.params[param_];
    const float   v  = s.p[param_];
    const float frac = q.opts ? v / float(q.nopts - 1) : (v - q.min) / (q.max - q.min);
    const float aEnd = L::knobA0 + frac * (L::knobA1 - L::knobA0);
    g.Arc(120, 120, L::knobR, L::knobW, L::knobA0, L::knobA1, C::panel);
    g.Arc(120, 120, L::knobR, L::knobW, L::knobA0, aEnd > L::knobA0 + 0.5f ? aEnd : L::knobA0 + 0.5f,
          fx.color);
    float kx, ky;
    Gfx::Polar(L::knobR, aEnd, kx, ky);
    g.Circle(kx, ky, 9, C::fg);
    g.Text(fx.name, 120, 72, F::kFont_s, fx.color);
    g.Text(q.n, 120, 96, F::kFont_l, C::fg);
    char t[16];
    FormatValue(q, v, t, sizeof(t));
    g.Text(t, 120, 136, q.opts ? F::kFont_xl : F::kFont_xxl, C::fg);
    if(q.u[0])
        g.Text(q.u, 120, 166, F::kFont_m, C::dim);
    g.Text("click = OK", 120, 206, F::kFont_xs, C::dark);
}

bool Ui::ListDisabled(FxId f) const
{
    return work_[sel_].fx != f && CpuWith(sel_, f) > T::kCpuMax;
}

void Ui::DrawLista(Gfx& g) const
{
    const Slot& cur = work_[sel_];
    g.Text(cur.fx != kNoFx ? "CAMBIA EFFETTO" : "AGGIUNGI EFFETTO", 120, 34, F::kFont_s, C::dim);
    DrawList(g, ListCount(), item_, [&](int i, ListItem& it) {
        if(i == ListNone())
        {
            snprintf(it.label, sizeof(it.label), "NESSUNO");
            snprintf(it.val, sizeof(it.val), "svuota lo slot");
            it.vcolor = C::dim;
            return;
        }
        if(i == ListCancel())
        {
            snprintf(it.label, sizeof(it.label), "ANNULLA");
            return;
        }
        const FxId f = FxId(i + 1);
        snprintf(it.label, sizeof(it.label), "%s", Info(f).name);
        it.color = Info(f).color;
        it.dis   = ListDisabled(f);
        if(it.dis)
        {
            snprintf(it.val, sizeof(it.val), "CPU");
            it.vcolor = C::warn;
        }
        else if(cur.fx == f)
        {
            snprintf(it.val, sizeof(it.val), "attuale");
            it.vcolor = C::dim;
        }
        else
        {
            snprintf(it.val, sizeof(it.val), "CPU %d%%", CpuWith(sel_, f));
            it.vcolor = C::dark;
        }
    });
    if(item_ < FxCount())
    {
        const FxId f = FxId(item_ + 1);
        g.Circle(120, 112 - 26, 5, ListDisabled(f) ? C::dark : Info(f).color);
    }
}

void Ui::DrawSalva(Gfx& g) const
{
    g.Text("MODIFICHE", 120, 40, F::kFont_s, C::warn);
    static const char* const kLabels[] = {"SALVA", "NON SALVARE", "ANNULLA"};
    static const char* const kValues[] = {"sovrascrive il preset", "valgono fino al cambio brano",
                                          "torna al BANCO"};
    DrawList(g, kSalvaCount, item_, [&](int i, ListItem& it) {
        snprintf(it.label, sizeof(it.label), "%s", kLabels[i]);
        snprintf(it.val, sizeof(it.val), "%s", kValues[i]);
        it.vcolor = C::dim;
        if(i == 0)
            it.color = C::ok;
    });
}

// volume generale: arco come la MANOPOLA, 0 dB evidenziato
void Ui::DrawVolume(Gfx& g) const
{
    const float span = float(T::kMasterMaxDb - T::kMasterMinDb);
    const auto  ang  = [&](int db) {
        return L::knobA0 + float(db - T::kMasterMinDb) / span * (L::knobA1 - L::knobA0);
    };
    const float aEnd = ang(master_db_);
    g.Arc(120, 120, L::knobR, L::knobW, L::knobA0, L::knobA1, C::panel);
    g.Arc(120, 120, L::knobR, L::knobW, L::knobA0, aEnd > L::knobA0 + 0.5f ? aEnd : L::knobA0 + 0.5f,
          master_db_ > 0 ? C::warn : C::ok);
    float zx, zy, kx, ky;
    Gfx::Polar(L::knobR + L::knobW, ang(0), zx, zy);  // tacca dello 0 dB
    g.Circle(zx, zy, 3, C::dim);
    Gfx::Polar(L::knobR, aEnd, kx, ky);
    g.Circle(kx, ky, 9, C::fg);
    g.Text("VOLUME", 120, 84, F::kFont_l, C::fg);
    char t[16];
    if(master_db_ == 0)
        snprintf(t, sizeof(t), "0");
    else
        snprintf(t, sizeof(t), "%+d", master_db_);
    g.Text(t, 120, 132, F::kFont_xxl, C::fg);
    g.Text("dB", 120, 166, F::kFont_m, C::dim);
}

void Ui::DrawOverlay(Gfx& g) const
{
    g.Clear(C::bg);
    if(overlay_ == Overlay::Volume)
    {
        DrawVolume(g);
        return;
    }
    if(overlay_ == Overlay::Song)
    {
        if(overlay_dir_ > 0)
            g.Tri(112, 40, 112, 60, 130, 50, C::fg);
        else
            g.Tri(128, 40, 128, 60, 110, 50, C::fg);
        char t[16];
        snprintf(t, sizeof(t), "%02d", song_ + 1);
        g.Text(t, 120, 104, F::kFont_huge, C::fg);
        snprintf(t, sizeof(t), "/ %d", count_);
        g.Text(t, 120, 142, F::kFont_m, C::dim);
        char up[128], lines[2][64];
        ToUpper(saved_[song_].title, up, sizeof(up));
        const int n = Wrap(g, up, F::kFont_l, 170, lines);
        for(int i = 0; i < n; i++)
            g.Text(lines[i], 120, 172 + float(i) * 22, F::kFont_l, C::fg);
    }
    else
    {
        g.Text(overlay_ == Overlay::End ? "FINE" : "INIZIO", 120, 110, F::kFont_xxl, C::warn);
        g.Text("SETLIST", 120, 146, F::kFont_m, C::dim);
    }
}

void Ui::Render(Gfx& g) const
{
    g.Clear(C::bg);
    if(overlay_ != Overlay::None)
        DrawOverlay(g);
    else
        switch(mode_)
        {
            case Mode::Live: DrawLive(g); break;
            case Mode::Banco: DrawBanco(g); break;
            case Mode::Effetto: DrawEffetto(g); break;
            case Mode::Knob: DrawKnob(g); break;
            case Mode::Lista: DrawLista(g); break;
            case Mode::Salva: DrawSalva(g); break;
        }
    if(toast_[0])
    {
        float w = g.TextWidth(toast_, F::kFont_s) + 24;
        if(w < 90)
            w = 90;
        g.RRect(120 - w / 2, 188, w, 24, 12, C::panel);
        g.Text(toast_, 120, 200, F::kFont_s, toast_color_);
    }
}
}  // namespace om::ui
