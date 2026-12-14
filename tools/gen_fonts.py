#!/usr/bin/env python3
"""Converte Inter nei font bitmap del firmware (firmware/src/gfx/fonts.cpp).

Stessa tabella FONTS di simulator/gfx.js: nome, dimensione in px (= em), peso.
Glifi in antialiasing a 4 bit (16 livelli), senza hinting, come il canvas del browser.
Esegui con: tools/.venv/bin/python tools/gen_fonts.py
"""
from pathlib import Path

import freetype

ROOT = Path(__file__).resolve().parent.parent
FONT_DIR = ROOT / "tools" / "fonts"
OUT = ROOT / "firmware" / "src" / "gfx" / "fonts.cpp"

WEIGHT_FILE = {600: "Inter-SemiBold.ttf", 700: "Inter-Bold.ttf", 800: "Inter-ExtraBold.ttf"}

TEXT = list(range(0x20, 0x7F)) + list(range(0xA0, 0x100)) + [0x2014, 0x2026, 0x2192, 0x25CF]
DIGITS = [ord(c) for c in " 0123456789/-"]

# nome, px, peso, caratteri (come FONTS in simulator/gfx.js)
FONTS = [
    ("xs", 10, 700, TEXT),
    ("s", 12, 600, TEXT),
    ("m", 14, 700, TEXT),
    ("l", 18, 800, TEXT),
    ("xl", 24, 800, TEXT),
    ("xxl", 40, 800, TEXT),
    ("huge", 64, 800, DIGITS),  # solo cifre: risparmia flash
]


def convert(name, px, weight, chars):
    face = freetype.Face(str(FONT_DIR / WEIGHT_FILE[weight]))
    face.set_pixel_sizes(0, px)
    upm = face.units_per_EM
    asc, desc = face.ascender, -face.descender
    # textBaseline "middle" del canvas = metà del quadrato em. Chrome lo ricava da
    # ascender/descender normalizzati a 1 em: la baseline sta sotto il centro di (a-d)/2.
    em_asc = asc / (asc + desc)
    mid_to_base = (em_asc - (1 - em_asc)) / 2 * px  # px sotto y

    glyphs, bitmap, missing = [], bytearray(), []
    for cp in sorted(set(chars)):
        gi = face.get_char_index(cp)
        if gi == 0 and cp != 0x20:
            missing.append(cp)
            continue
        face.load_glyph(gi, freetype.FT_LOAD_RENDER | freetype.FT_LOAD_NO_HINTING)
        g = face.glyph
        bm = g.bitmap
        w, h = bm.width, bm.rows
        off = len(bitmap)
        # 4 bit per pixel, due pixel per byte, righe impacchettate di seguito
        nib = []
        for y in range(h):
            for x in range(w):
                nib.append((bm.buffer[y * bm.pitch + x] * 15 + 127) // 255)
        if len(nib) % 2:
            nib.append(0)
        for i in range(0, len(nib), 2):
            bitmap.append((nib[i] << 4) | nib[i + 1])
        adv64 = g.linearHoriAdvance * 64 // 65536  # avanzamento non arrotondato, in 1/64 px
        glyphs.append((cp, off, w, h, g.bitmap_left, g.bitmap_top, adv64))
    return dict(name=name, px=px, weight=weight, glyphs=glyphs, bitmap=bitmap,
                mid64=round(mid_to_base * 64), missing=missing)


def main():
    out = ["// GENERATO da tools/gen_fonts.py: non modificare a mano.",
           "// Inter (c) The Inter Project Authors, SIL Open Font License 1.1 (tools/fonts/Inter-LICENSE.txt)",
           '#include "fonts.h"', "", "namespace om::gfx", "{"]
    total = 0
    for f in map(lambda a: convert(*a), FONTS):
        n = f["name"]
        out.append(f"// {n}: Inter {f['weight']} {f['px']} px, {len(f['glyphs'])} glifi, {len(f['bitmap'])} byte")
        out.append(f"static const uint8_t {n}_bits[] = {{")
        b = f["bitmap"]
        for i in range(0, len(b), 24):
            out.append("    " + ",".join(f"0x{v:02X}" for v in b[i:i + 24]) + ",")
        out.append("};")
        out.append(f"static const Glyph {n}_glyphs[] = {{")
        for cp, off, w, h, l, t, a in f["glyphs"]:
            out.append(f"    {{0x{cp:04X}, {off}, {w}, {h}, {l}, {t}, {a}}},")
        out.append("};")
        out.append(f"const Font kFont_{n} = {{{n}_glyphs, {len(f['glyphs'])}, {n}_bits, {f['px']}, {f['mid64']}}};")
        out.append("")
        total += len(f["bitmap"]) + len(f["glyphs"]) * 12
        if f["missing"]:
            print(f"  {n}: mancano in Inter {[hex(c) for c in f['missing']]}")
        print(f"  {n:5s} {f['px']:3d}px  {len(f['glyphs']):3d} glifi  {len(f['bitmap']):6d} byte")
    out.append("}  // namespace om::gfx")
    OUT.write_text("\n".join(out) + "\n")
    print(f"totale ~{total // 1024} KB -> {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
