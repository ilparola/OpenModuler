// Primitive di disegno del display: porting 1:1 di simulator/gfx.js.
// Disegna in un framebuffer RGB565 240x240 con antialiasing (copertura per pixel da distanza con segno),
// campionando al centro del pixel come il canvas del browser.
// Nessuna dipendenza dall'hardware: gira anche sul Mac (firmware/test) per confrontare le schermate.
//
// Angoli in gradi: 0 = alto (ore 12), senso ORARIO. Colori 0xRRGGBB come in ui.js.
#pragma once
#include <cstdint>
#include "fonts.h"

namespace om::gfx
{
constexpr int kW = 240, kH = 240;

enum class Align : uint8_t
{
    Left,
    Center,
    Right,
};

class Gfx
{
  public:
    explicit Gfx(uint16_t* fb) : fb_(fb) {}

    void Clear(uint32_t c);
    void Circle(float x, float y, float r, uint32_t c);
    void Ring(float x, float y, float r, float w, uint32_t c);
    void Arc(float x, float y, float r, float w, float a0, float a1, uint32_t c, bool round = true);
    void RRect(float x, float y, float w, float h, float r, uint32_t c, bool fill = true, float lw = 1.f);
    void Tri(float x1, float y1, float x2, float y2, float x3, float y3, uint32_t c);
    void Text(const char* s, float x, float y, const Font& f, uint32_t c, Align a = Align::Center);
    float TextWidth(const char* s, const Font& f) const;

    // punto su un cerchio (angolo 0 = alto, orario)
    static void Polar(float r, float a, float& ox, float& oy, float cx = 120.f, float cy = 120.f);

    uint16_t*       Framebuffer() { return fb_; }
    static uint16_t To565(uint32_t c)
    {
        return uint16_t(((c >> 8) & 0xF800) | ((c >> 5) & 0x07E0) | ((c >> 3) & 0x001F));
    }

  private:
    // Riempie i pixel del rettangolo [x0,x1)x[y0,y1) con copertura = clamp(0.5 - d(px,py)).
    template <typename Dist>
    void Shade(float x0, float y0, float x1, float y1, uint32_t c, Dist d);
    // Come Shade, ma visita solo i pixel della corona rmin..rmax attorno a (cx, cy): stesso risultato,
    // molto più veloce per anelli e archi grandi (evita il quadrato vuoto al centro).
    template <typename Dist>
    void ShadeAnnulus(float cx, float cy, float rmin, float rmax, uint32_t c, Dist d);
    void Blend(int x, int y, uint32_t c, uint32_t a);  // a = 0..256

    uint16_t* fb_;
};

// ombra di un colore (shade() di ui.js): k = 0..1
uint32_t Shade(uint32_t c, float k);
}  // namespace om::gfx
