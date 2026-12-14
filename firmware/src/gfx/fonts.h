// Font bitmap del display (Inter, 4 bit per pixel). I dati sono in fonts.cpp, generato da tools/gen_fonts.py.
#pragma once
#include <cstdint>

namespace om::gfx
{
struct Glyph
{
    uint16_t cp;      // codice Unicode
    uint32_t offset;  // in byte dentro bits
    uint8_t  w, h;    // bitmap
    int8_t   left;    // da penna a bordo sinistro della bitmap, px
    int8_t   top;     // da baseline a bordo superiore (positivo = sopra), px
    uint16_t adv64;   // avanzamento della penna, 1/64 px
};

struct Font
{
    const Glyph*   glyphs;  // ordinati per cp
    uint16_t       count;
    const uint8_t* bits;    // 4 bpp, due pixel per byte (nibble alto prima)
    uint8_t        px;
    int16_t        mid64;   // da y (textBaseline "middle") a baseline, 1/64 px verso il basso
};

extern const Font kFont_xs, kFont_s, kFont_m, kFont_l, kFont_xl, kFont_xxl, kFont_huge;
}  // namespace om::gfx
