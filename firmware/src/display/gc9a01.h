// Driver del display tondo GC9A01 (240x240, SPI1 solo trasmissione, DMA).
// L'invio del framebuffer non blocca: Flush() avvia, Update() va chiamato a ogni giro del loop
// e passa al DMA un blocco di righe alla volta. Così footswitch e audio non aspettano mai il display.
#pragma once
#include <cstdint>
#include "daisy_seed.h"

namespace om
{
class Gc9a01
{
  public:
    struct Pins
    {
        daisy::Pin sck, mosi, cs, dc, rst, blk;
    };

    void Init(const Pins& p);
    void Backlight(bool on) { blk_.Write(on); }

    // Inizia l'invio di un frame RGB565 240x240 (ordine dei byte nativo). Il framebuffer
    // non va modificato finché Busy() è vero.
    void Flush(const uint16_t* fb);
    bool Busy() const { return fb_ != nullptr; }
    void Update();  // da chiamare spesso: avanza l'invio

  private:
    void Command(uint8_t cmd, const uint8_t* data = nullptr, size_t n = 0);
    void StartChunk();
    static void DmaDone(void* ctx, daisy::SpiHandle::Result r);

    daisy::SpiHandle spi_;
    daisy::GPIO      cs_, dc_, rst_, blk_;
    const uint16_t*  fb_         = nullptr;  // frame in invio
    int              next_line_  = 0;        // prima riga non ancora preparata
    int              buf_        = 0;        // buffer DMA da riempire
    volatile bool    dma_busy_   = false;
};
}  // namespace om
