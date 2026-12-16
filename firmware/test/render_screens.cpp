// Disegna le schermate del firmware sul Mac e le salva in PNG (build/screens/),
// per confrontarle pixel per pixel con il simulatore. `make screens`
#include <chrono>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>
#include <zlib.h>
#include "gfx/gfx.h"
#include "ui/demo_setlist.h"
#include "ui/ui.h"

static uint16_t fb[240 * 240];

static void Put32(std::vector<uint8_t>& v, uint32_t x)
{
    for(int s = 24; s >= 0; s -= 8)
        v.push_back(uint8_t(x >> s));
}
static void Chunk(FILE* f, const char* type, const std::vector<uint8_t>& data)
{
    std::vector<uint8_t> c;
    Put32(c, uint32_t(data.size()));
    c.insert(c.end(), type, type + 4);
    c.insert(c.end(), data.begin(), data.end());
    Put32(c, uint32_t(crc32(0, c.data() + 4, uInt(c.size() - 4))));
    fwrite(c.data(), 1, c.size(), f);
}
// PNG RGB 8 bit, scala intera senza smoothing come il simulatore
static void SavePng(const std::string& path, int scale)
{
    const int            W = 240 * scale;
    std::vector<uint8_t> raw;
    for(int y = 0; y < W; y++)
    {
        raw.push_back(0);
        for(int x = 0; x < W; x++)
        {
            const uint16_t p = fb[(y / scale) * 240 + x / scale];
            raw.push_back(uint8_t(((p >> 11) & 31) * 255 / 31));
            raw.push_back(uint8_t(((p >> 5) & 63) * 255 / 63));
            raw.push_back(uint8_t((p & 31) * 255 / 31));
        }
    }
    uLongf               zl = compressBound(uLong(raw.size()));
    std::vector<uint8_t> z(zl);
    compress2(z.data(), &zl, raw.data(), uLong(raw.size()), 9);
    z.resize(zl);
    FILE*                f   = fopen(path.c_str(), "wb");
    const uint8_t        sig[] = {0x89, 'P', 'N', 'G', 13, 10, 26, 10};
    fwrite(sig, 1, 8, f);
    std::vector<uint8_t> ihdr;
    Put32(ihdr, uint32_t(W));
    Put32(ihdr, uint32_t(W));
    ihdr.insert(ihdr.end(), {8, 2, 0, 0, 0});
    Chunk(f, "IHDR", ihdr);
    Chunk(f, "IDAT", z);
    Chunk(f, "IEND", {});
    fclose(f);
}

static om::gfx::Gfx* G;
static void Shot(const om::ui::Ui& ui, const char* name)
{
    const auto t0 = std::chrono::steady_clock::now();
    for(int i = 0; i < 20; i++)
        ui.Render(*G);
    const double us = std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - t0).count() / 20;
    printf("%6.0f us  ", us);
    SavePng(std::string("build/screens/") + name + ".png", 2);
    printf("build/screens/%s.png\n", name);
}

int main()
{
    using namespace om::ui;
    using om::FsEvent;
    om::gfx::Gfx g(fb);
    G = &g;
    static Song songs[kDemoCount];
    LoadDemoSetlist(songs);
    // un titolo con accenti per provare il font
    songs[7] = MakeSong("Città già più è", 100, {S("CHO"), S("REV")});

    Ui       ui;
    uint32_t t = 0;
    ui.Init(songs, kDemoCount, t);
    ui.Tick(t);
    Shot(ui, "01_live");
    ui.OnFootswitch(FsEvent::Next, t += 10);
    Shot(ui, "02_overlay_next");
    ui.Tick(t += 2000);
    ui.OnFootswitch(FsEvent::Bypass, t);
    ui.Tick(t);
    Shot(ui, "03_live_bypass");
    ui.OnFootswitch(FsEvent::Bypass, t);
    for(int i = 0; i < 4; i++)
        ui.OnFootswitch(FsEvent::Next, t += 10);  // brano 6: tutti spenti
    ui.Tick(t += 2000);
    Shot(ui, "04_live_nessun_fx");
    for(int i = 0; i < 2; i++)
        ui.OnFootswitch(FsEvent::Next, t += 10);  // brano 8: accenti
    ui.Tick(t += 2000);
    Shot(ui, "05_live_accenti");
    for(int i = 0; i < 9; i++)
        ui.OnFootswitch(FsEvent::Next, t += 10);  // brano 17: titolo lungo
    ui.Tick(t += 2000);
    Shot(ui, "06_live_titolo_lungo");
    ui.OnFootswitch(FsEvent::Scene, t);
    Shot(ui, "07_toast_scena");
    ui.Tick(t += 2000);
    for(int i = 0; i < 4; i++)
        ui.EncRotate(+1, t += 100);
    Shot(ui, "08_volume");
    for(int i = 0; i < 4; i++)
        ui.EncRotate(-1, t += 100);
    ui.Tick(t += 2000);

    // torna al brano 1 e naviga nel BANCO
    for(int i = 0; i < 16; i++)
        ui.OnFootswitch(FsEvent::Prev, t += 10);
    ui.Tick(t += 2000);
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "10_banco_slot1");
    ui.EncRotate(+3, t += 500);
    Shot(ui, "11_banco_vuoto");
    ui.EncRotate(-4, t += 500);  // da 4 a ESCI (gira all'indietro)
    Shot(ui, "12_banco_esci");
    ui.EncRotate(+2, t += 500);  // slot 2: DELAY
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "20_effetto_onoff");
    ui.EncRotate(+1, t += 500);
    Shot(ui, "21_effetto_time");
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "30_knob_time");
    for(int i = 0; i < 10; i++)
        ui.EncRotate(+1, t += 20);  // veloce: accelerazione
    Shot(ui, "31_knob_time_accelerato");
    ui.EncClick(t), ui.Tick(t += 300);
    ui.EncRotate(+4, t += 500);
    Shot(ui, "22_effetto_cambia");
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "40_lista_cambia");
    ui.EncRotate(+1, t += 500);
    Shot(ui, "41_lista_riverbero");
    ui.EncRotate(+6, t += 500);
    Shot(ui, "42_lista_nessuno");
    ui.EncRotate(+1, t += 500);
    ui.EncClick(t), ui.Tick(t += 300);  // ANNULLA → torna a EFFETTO
    ui.EncRotate(+5, t += 500);
    ui.EncClick(t), ui.Tick(t += 300);  // ESCI → BANCO
    ui.EncRotate(-2, t += 500);  // ESCI
    Shot(ui, "13_banco_esci_modificato");
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "50_salva");
    ui.EncRotate(+1, t += 500);
    Shot(ui, "51_salva_non_salvare");
    ui.EncRotate(-1, t += 500);
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "52_toast_salvato");
    ui.Tick(t += 2000);

    // TREMOLO del brano 2: parametro a scelta (SHAPE)
    ui.OnFootswitch(FsEvent::Next, t);
    ui.Tick(t += 2000);
    ui.EncClick(t), ui.Tick(t += 300);
    ui.EncClick(t), ui.Tick(t += 300);
    ui.EncRotate(+3, t += 500);
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "32_knob_shape");
    ui.EncClick(t), ui.Tick(t += 300);
    ui.EncRotate(+1, t += 500);  // CAMBIA EFFETTO
    ui.EncClick(t), ui.Tick(t += 300);
    Shot(ui, "43_lista_cambia_tremolo");

    // fine setlist
    for(int i = 0; i < 25; i++)
        ui.OnFootswitch(FsEvent::Next, t += 10);
    Shot(ui, "60_fine_setlist");
    return 0;
}
