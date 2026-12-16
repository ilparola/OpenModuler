#include "gc9a01.h"

using namespace daisy;

namespace om
{
namespace
{
constexpr int kW = 240, kH = 240;
constexpr int kLinesPerChunk = 12;  // 12 righe = 5760 byte per buffer
constexpr int kChunkBytes    = kW * kLinesPerChunk * 2;

// Due buffer nella RAM D2 senza cache (raggiungibile dal DMA): mentre uno parte, si riempie l'altro.
uint8_t DMA_BUFFER_MEM_SECTION dma_buf[2][kChunkBytes];

// Sequenza d'inizializzazione del produttore, ripresa dalla libreria Adafruit_GC9A01A (licenza BSD).
// Formato: comando, numero di byte (bit 7 = attesa di 150 ms dopo), dati. 0x00 finale.
const uint8_t kInit[] = {
    0xEF, 0,  0xEB, 1, 0x14, 0xFE, 0,  0xEF, 0, 0xEB, 1, 0x14, 0x84, 1, 0x40, 0x85, 1, 0xFF,
    0x86, 1,  0xFF, 0x87, 1, 0xFF, 0x88, 1, 0x0A, 0x89, 1, 0x21, 0x8A, 1, 0x00, 0x8B, 1, 0x80,
    0x8C, 1,  0x01, 0x8D, 1, 0x01, 0x8E, 1, 0xFF, 0x8F, 1, 0xFF, 0xB6, 2, 0x00, 0x00,
    0x36, 1,  0xE8,                     // MADCTL: MY | MX | MV | BGR = immagine ruotata di 90° antiorari
    0x3A, 1,  0x05,                     // COLMOD: 16 bit per pixel (RGB565)
    0x90, 4,  0x08, 0x08, 0x08, 0x08, 0xBD, 1, 0x06, 0xBC, 1, 0x00, 0xFF, 3, 0x60, 0x01, 0x04,
    0xC3, 1,  0x13, 0xC4, 1, 0x13, 0xC9, 1, 0x22, 0xBE, 1, 0x11, 0xE1, 2, 0x10, 0x0E,
    0xDF, 3,  0x21, 0x0C, 0x02,
    0xF0, 6,  0x45, 0x09, 0x08, 0x08, 0x26, 0x2A, 0xF1, 6, 0x43, 0x70, 0x72, 0x36, 0x37, 0x6F,
    0xF2, 6,  0x45, 0x09, 0x08, 0x08, 0x26, 0x2A, 0xF3, 6, 0x43, 0x70, 0x72, 0x36, 0x37, 0x6F,
    0xED, 2,  0x1B, 0x0B, 0xAE, 1, 0x77, 0xCD, 1, 0x63,
    0xE8, 1,  0x34,
    0x62, 12, 0x18, 0x0D, 0x71, 0xED, 0x70, 0x70, 0x18, 0x0F, 0x71, 0xEF, 0x70, 0x70,
    0x63, 12, 0x18, 0x11, 0x71, 0xF1, 0x70, 0x70, 0x18, 0x13, 0x71, 0xF3, 0x70, 0x70,
    0x64, 7,  0x28, 0x29, 0xF1, 0x01, 0xF1, 0x00, 0x07,
    0x66, 10, 0x3C, 0x00, 0xCD, 0x67, 0x45, 0x45, 0x10, 0x00, 0x00, 0x00,
    0x67, 10, 0x00, 0x3C, 0x00, 0x00, 0x00, 0x01, 0x54, 0x10, 0x32, 0x98,
    0x74, 7,  0x10, 0x85, 0x80, 0x00, 0x00, 0x4E, 0x00,
    0x98, 2,  0x3E, 0x07,
    0x35, 0,                            // TEON
    0x21, 0,                            // INVON: questo pannello ha i colori invertiti
    0x11, 0x80,                         // SLPOUT + 150 ms
    0x29, 0x80,                         // DISPON + 150 ms
    0x00,
};
}  // namespace

void Gc9a01::Init(const Pins& p)
{
    cs_.Init(p.cs, GPIO::Mode::OUTPUT);
    dc_.Init(p.dc, GPIO::Mode::OUTPUT);
    rst_.Init(p.rst, GPIO::Mode::OUTPUT);
    blk_.Init(p.blk, GPIO::Mode::OUTPUT);
    cs_.Write(true);
    blk_.Write(false);  // retroilluminazione spenta finché lo schermo non è pulito

    SpiHandle::Config c;
    c.periph         = SpiHandle::Config::Peripheral::SPI_1;
    c.mode           = SpiHandle::Config::Mode::MASTER;
    c.direction      = SpiHandle::Config::Direction::TWO_LINES_TX_ONLY;
    c.datasize       = 8;
    c.clock_polarity = SpiHandle::Config::ClockPolarity::LOW;
    c.clock_phase    = SpiHandle::Config::ClockPhase::ONE_EDGE;
    c.nss            = SpiHandle::Config::NSS::SOFT;
    c.baud_prescaler = SpiHandle::Config::BaudPrescaler::PS_2;
    c.pin_config.sclk = p.sck;
    c.pin_config.mosi = p.mosi;
    c.pin_config.miso = Pin();
    c.pin_config.nss  = Pin();
    spi_.Init(c);

    // reset hardware
    rst_.Write(true);
    System::Delay(10);
    rst_.Write(false);
    System::Delay(10);
    rst_.Write(true);
    System::Delay(120);

    for(const uint8_t* s = kInit; *s;)
    {
        const uint8_t cmd = *s++, n = *s++;
        Command(cmd, s, n & 0x7F);
        s += n & 0x7F;
        if(n & 0x80)
            System::Delay(150);
    }
}

void Gc9a01::Command(uint8_t cmd, const uint8_t* data, size_t n)
{
    cs_.Write(false);
    dc_.Write(false);
    spi_.BlockingTransmit(&cmd, 1);
    if(n)
    {
        dc_.Write(true);
        spi_.BlockingTransmit(const_cast<uint8_t*>(data), n);
    }
    cs_.Write(true);
}

void Gc9a01::Flush(const uint16_t* fb)
{
    if(Busy())
        return;
    const uint8_t win[] = {0, 0, 0, kW - 1};
    Command(0x2A, win, 4);  // colonne 0..239
    Command(0x2B, win, 4);  // righe 0..239
    // RAMWR: da qui CS resta basso e DC alto per tutti i dati del frame
    const uint8_t ramwr = 0x2C;
    cs_.Write(false);
    dc_.Write(false);
    spi_.BlockingTransmit(const_cast<uint8_t*>(&ramwr), 1);
    dc_.Write(true);
    fb_        = fb;
    next_line_ = 0;
    buf_       = 0;
    dma_busy_  = false;
    Update();
}

void Gc9a01::StartChunk()
{
    // converte le righe in RGB565 big-endian (il display riceve prima il byte alto)
    uint8_t*        dst = dma_buf[buf_];
    const uint16_t* src = fb_ + next_line_ * kW;
    for(int i = 0; i < kW * kLinesPerChunk; i++)
    {
        dst[2 * i]     = uint8_t(src[i] >> 8);
        dst[2 * i + 1] = uint8_t(src[i]);
    }
    next_line_ += kLinesPerChunk;
    dma_busy_ = true;
    spi_.DmaTransmit(dst, kChunkBytes, nullptr, &Gc9a01::DmaDone, this);
    buf_ ^= 1;
}

void Gc9a01::DmaDone(void* ctx, SpiHandle::Result)
{
    static_cast<Gc9a01*>(ctx)->dma_busy_ = false;
}

void Gc9a01::Update()
{
    if(!fb_ || dma_busy_)
        return;
    if(next_line_ < kH)
    {
        StartChunk();
        return;
    }
    // ultimo blocco trasmesso: frame finito
    cs_.Write(true);
    fb_ = nullptr;
}
}  // namespace om
