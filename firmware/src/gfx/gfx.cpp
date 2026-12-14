#include "gfx.h"
#include <cmath>

namespace om::gfx
{
namespace
{
constexpr float kPi = 3.14159265358979f;

inline float Clamp01(float v) { return v < 0.f ? 0.f : (v > 1.f ? 1.f : v); }
inline float Len(float x, float y) { return sqrtf(x * x + y * y); }
inline float Max(float a, float b) { return a > b ? a : b; }
inline float Min(float a, float b) { return a < b ? a : b; }

// Decodifica UTF-8: restituisce il codice e avanza il puntatore.
uint32_t NextCp(const char*& s)
{
    const uint8_t c = uint8_t(*s++);
    if(c < 0x80)
        return c;
    int      n  = c >= 0xF0 ? 3 : c >= 0xE0 ? 2 : 1;
    uint32_t cp = c & (0x3F >> n);
    while(n-- && (uint8_t(*s) & 0xC0) == 0x80)
        cp = (cp << 6) | (uint8_t(*s++) & 0x3F);
    return cp;
}

const Glyph* Find(const Font& f, uint32_t cp)
{
    int lo = 0, hi = f.count - 1;
    while(lo <= hi)
    {
        const int m = (lo + hi) / 2;
        if(f.glyphs[m].cp == cp)
            return &f.glyphs[m];
        if(f.glyphs[m].cp < cp)
            lo = m + 1;
        else
            hi = m - 1;
    }
    return nullptr;
}
}  // namespace

uint32_t Shade(uint32_t c, float k)
{
    auto ch = [&](int sh) { return uint32_t(lroundf(float((c >> sh) & 255) * k)) << sh; };
    return ch(16) | ch(8) | ch(0);
}

void Gfx::Polar(float r, float a, float& ox, float& oy, float cx, float cy)
{
    const float t = a * kPi / 180.f;
    ox            = cx + r * sinf(t);
    oy            = cy - r * cosf(t);
}

void Gfx::Blend(int x, int y, uint32_t c, uint32_t a)
{
    uint16_t& p = fb_[y * kW + x];
    if(a >= 256)
    {
        p = To565(c);
        return;
    }
    // espande il pixel a 8 bit per canale, mescola, ricomprime
    const uint32_t pr = (((p >> 11) & 31) * 527 + 23) >> 6, pg = (((p >> 5) & 63) * 259 + 33) >> 6,
                   pb = ((p & 31) * 527 + 23) >> 6;
    const uint32_t r = (((c >> 16) & 255) * a + pr * (256 - a)) >> 8;
    const uint32_t g = (((c >> 8) & 255) * a + pg * (256 - a)) >> 8;
    const uint32_t b = ((c & 255) * a + pb * (256 - a)) >> 8;
    p                = To565((r << 16) | (g << 8) | b);
}

template <typename Dist>
void Gfx::Shade(float x0, float y0, float x1, float y1, uint32_t c, Dist d)
{
    const int ix0 = int(Max(floorf(x0), 0.f)), iy0 = int(Max(floorf(y0), 0.f));
    const int ix1 = int(Min(ceilf(x1), float(kW))), iy1 = int(Min(ceilf(y1), float(kH)));
    for(int py = iy0; py < iy1; py++)
        for(int px = ix0; px < ix1; px++)
        {
            const float cov = Clamp01(0.5f - d(px + 0.5f, py + 0.5f));
            if(cov > 0.f)
                Blend(px, py, c, uint32_t(cov * 256.f + 0.5f));
        }
}

template <typename Dist>
void Gfx::ShadeAnnulus(float cx, float cy, float rmin, float rmax, uint32_t c, Dist d)
{
    if(rmin < 0.f)
        rmin = 0.f;
    // margine di 1 px: un pixel tocca la corona se il suo centro dista meno di 0,71 px dal bordo
    const float ro = rmax + 1.f, ri = rmin > 1.f ? rmin - 1.f : 0.f;
    const int   iy0 = int(Max(floorf(cy - ro), 0.f)), iy1 = int(Min(ceilf(cy + ro), float(kH)));
    for(int py = iy0; py < iy1; py++)
    {
        const float dy = float(py) + 0.5f - cy, ody = ro * ro - dy * dy;
        if(ody <= 0.f)
            continue;
        const float outer = sqrtf(ody);
        const float idy   = ri * ri - dy * dy;
        const float inner = idy > 0.f ? sqrtf(idy) : -1.f;
        // due tratti per riga: sinistro e destro (uno solo se la riga non taglia il buco)
        const float spans[2][2] = {{cx - outer, inner > 0.f ? cx - inner : cx + outer},
                                   {cx + inner, cx + outer}};
        for(int k = 0; k < (inner > 0.f ? 2 : 1); k++)
        {
            const int ix0 = int(Max(floorf(spans[k][0] - 0.5f), 0.f));
            const int ix1 = int(Min(ceilf(spans[k][1] + 0.5f), float(kW)));
            for(int px = ix0; px < ix1; px++)
            {
                const float cov = Clamp01(0.5f - d(px + 0.5f, py + 0.5f));
                if(cov > 0.f)
                    Blend(px, py, c, uint32_t(cov * 256.f + 0.5f));
            }
        }
    }
}

void Gfx::Clear(uint32_t c)
{
    const uint16_t v = To565(c);
    for(int i = 0; i < kW * kH; i++)
        fb_[i] = v;
}

void Gfx::Circle(float x, float y, float r, uint32_t c)
{
    Shade(x - r - 1, y - r - 1, x + r + 1, y + r + 1, c,
          [=](float px, float py) { return Len(px - x, py - y) - r; });
}

void Gfx::Ring(float x, float y, float r, float w, uint32_t c)
{
    ShadeAnnulus(x, y, r - w / 2, r + w / 2, c,
                 [=](float px, float py) { return fabsf(Len(px - x, py - y) - r) - w / 2; });
}

void Gfx::Arc(float x, float y, float r, float w, float a0, float a1, uint32_t c, bool round)
{
    if(a1 <= a0)
        return;
    if(a1 - a0 >= 360.f)
    {
        Ring(x, y, r, w, c);
        return;
    }
    float ex0, ey0, ex1, ey1;
    Polar(r, a0, ex0, ey0, x, y);
    Polar(r, a1, ex1, ey1, x, y);
    const float span = a1 - a0;
    const float t0 = a0 * kPi / 180.f, t1 = a1 * kPi / 180.f;
    const float u0x = sinf(t0), u0y = -cosf(t0), u1x = sinf(t1), u1y = -cosf(t1);
    ShadeAnnulus(x, y, r - w / 2, r + w / 2, c, [=](float px, float py) {
        const float dx = px - x, dy = py - y;
        const float dist = Len(dx, dy);
        const float ring = fabsf(dist - r) - w / 2;
        // fuori dalla corona la copertura è zero in ogni caso (anche sugli estremi arrotondati)
        if(ring >= 0.5f)
            return ring;
        const float ang  = atan2f(dx, -dy) * 180.f / kPi;           // 0 = alto, orario
        const float rel  = fmodf(ang - a0 + 720.f, 360.f);
        const bool  in   = rel <= span;
        if(round)
            return in ? ring
                      : Min(Len(px - ex0, py - ey0), Len(px - ex1, py - ey1)) - w / 2;
        // estremi tagliati: distanza dalle due rette radiali degli estremi
        const float p0 = fabsf(u0x * dy - u0y * dx), p1 = fabsf(u1x * dy - u1y * dx);
        return in ? Max(ring, -Min(p0, p1)) : Max(ring, Min(p0, p1));
    });
}

void Gfx::RRect(float x, float y, float w, float h, float r, uint32_t c, bool fill, float lw)
{
    const float cx = x + w / 2, cy = y + h / 2, bx = w / 2, by = h / 2;
    r              = Min(r, Min(bx, by));
    auto sd        = [=](float px, float py) {
        const float qx = fabsf(px - cx) - bx + r, qy = fabsf(py - cy) - by + r;
        return Len(Max(qx, 0.f), Max(qy, 0.f)) + Min(Max(qx, qy), 0.f) - r;
    };
    const float e = (fill ? 0.f : lw / 2) + 1;
    if(fill)
        Shade(x - e, y - e, x + w + e, y + h + e, c, sd);
    else
        Shade(x - e, y - e, x + w + e, y + h + e, c,
              [=](float px, float py) { return fabsf(sd(px, py)) - lw / 2; });
}

void Gfx::Tri(float x1, float y1, float x2, float y2, float x3, float y3, uint32_t c)
{
    // orientamento coerente: distanze con segno positivo all'esterno
    const float area = (x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1);
    if(area == 0.f)
        return;
    const float s  = area > 0.f ? 1.f : -1.f;
    auto        ed = [=](float ax, float ay, float bx, float by, float px, float py) {
        const float ex = bx - ax, ey = by - ay;
        return s * ((px - ax) * ey - (py - ay) * ex) / Len(ex, ey);
    };
    Shade(Min(x1, Min(x2, x3)) - 1, Min(y1, Min(y2, y3)) - 1, Max(x1, Max(x2, x3)) + 1,
          Max(y1, Max(y2, y3)) + 1, c, [=](float px, float py) {
              return Max(ed(x1, y1, x2, y2, px, py),
                         Max(ed(x2, y2, x3, y3, px, py), ed(x3, y3, x1, y1, px, py)));
          });
}

float Gfx::TextWidth(const char* s, const Font& f) const
{
    int32_t w = 0;
    while(*s)
        if(const Glyph* g = Find(f, NextCp(s)))
            w += g->adv64;
    return float(w) / 64.f;
}

void Gfx::Text(const char* s, float x, float y, const Font& f, uint32_t c, Align a)
{
    float pen = x;
    if(a == Align::Center)
        pen -= TextWidth(s, f) / 2;
    else if(a == Align::Right)
        pen -= TextWidth(s, f);
    const int base = int(floorf(y + float(f.mid64) / 64.f + 0.5f));
    while(*s)
    {
        const Glyph* g = Find(f, NextCp(s));
        if(!g)
            continue;
        const int      gx = int(floorf(pen + 0.5f)) + g->left;
        const int      gy = base - g->top;
        const uint8_t* b  = f.bits + g->offset;
        for(int j = 0, i = 0; j < g->h; j++)
            for(int k = 0; k < g->w; k++, i++)
            {
                const uint32_t v = (i & 1) ? (b[i >> 1] & 15) : (b[i >> 1] >> 4);
                const int      px = gx + k, py = gy + j;
                if(v && px >= 0 && px < kW && py >= 0 && py < kH)
                    Blend(px, py, c, v * 256 / 15);
            }
        pen += float(g->adv64) / 64.f;
    }
}
}  // namespace om::gfx
