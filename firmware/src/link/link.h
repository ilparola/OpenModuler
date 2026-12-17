// Protocollo app ↔ pedale (app/docs/PROTOCOLLO.md): messaggi SysEx sulla seriale USB.
//
//   F0 7D 4F 4D <ver> <cmd> <seq> <dati a 7 bit> <chk> F7
//
// Gira nel loop principale, MAI nell'interrupt USB: l'interrupt mette i byte in una coda
// (main.cpp), il loop li passa a Feed(). Le righe di log sono testo e non contengono F0/F7,
// quindi viaggiano sulla stessa seriale senza disturbare: l'app le scarta.
// Non dipende dall'hardware: si prova sul Mac (test/test_link.cpp).
#pragma once
#include <cstddef>
#include <cstdint>
#include "ui/ui.h"

namespace om::link
{
constexpr int kProtocolVersion = 1;
constexpr int kMaxSysex        = 512;  // byte di un messaggio completo
constexpr int kMaxPayload      = 384;  // byte grezzi prima dell'impacchettamento

namespace cmd
{
constexpr uint8_t kHello = 0x01, kGetModule = 0x02, kGetSetlist = 0x03, kGetSong = 0x04;
constexpr uint8_t kWriteBegin = 0x10, kWriteSong = 0x11, kWriteCommit = 0x12, kWriteAbort = 0x13;
constexpr uint8_t kPutSong = 0x14, kSetParam = 0x15, kSelectSong = 0x16, kLiveSong = 0x17, kGetLive = 0x18;
constexpr uint8_t kSetMaster = 0x19;
constexpr uint8_t kReply = 0x40, kState = 0x60, kAck = 0x7E;
}  // namespace cmd

namespace status
{
constexpr uint8_t kOk = 0, kBadFormat = 1, kBadIndex = 2, kUnknownModule = 3, kCpuOver = 4,
                  kNoWrite = 5, kFlash = 6, kUnknownCommand = 7, kTooMany = 8;
}

// 8 → 7 bit (gruppi di 7 byte + 1 byte con i bit alti). Restituisce i byte scritti.
size_t Pack7(const uint8_t* in, size_t n, uint8_t* out);
// 7 → 8 bit. Restituisce i byte scritti, -1 se i dati sono troncati.
int Unpack7(const uint8_t* in, size_t n, uint8_t* out);

class Link
{
  public:
    using TxFn   = bool (*)(const uint8_t* data, size_t n);  // invia un SysEx completo
    using SaveFn = bool (*)();                               // salva `live` in flash

    // live: la setlist in uso (la stessa che usa la UI). staging: area per WRITE_BEGIN..COMMIT.
    void Init(ui::Setlist* live, ui::Setlist* staging, ui::Ui* ui, TxFn tx, SaveFn save,
              const char* firmware);

    // un byte arrivato dalla USB (loop principale)
    void Feed(uint8_t b, uint32_t now);
    // da chiamare spesso: manda lo STATO all'app quando cambia brano, bypass, scena o modifiche
    void Poll(uint32_t now);

    // l'app ha parlato negli ultimi secondi (per il log)
    bool HostActive(uint32_t now) const { return host_ && now - last_rx_ < 5000; }

  private:
    void Handle(uint8_t c, uint8_t seq, const uint8_t* d, int n, uint32_t now);
    void Send(uint8_t c, uint8_t seq, const uint8_t* d, size_t n);
    void Ack(uint8_t seq, uint8_t st);
    // decodifica un BRANO: status::kOk o l'errore. idx = indice del brano nel messaggio.
    uint8_t ReadSong(const uint8_t* d, int n, int& idx, ui::Song& out) const;
    size_t  WriteSong(int idx, const ui::Song& s, const ui::Slot* slots, uint8_t* out) const;

    ui::Setlist* live_    = nullptr;
    ui::Setlist* staging_ = nullptr;
    ui::Ui*      ui_      = nullptr;
    TxFn         tx_      = nullptr;
    SaveFn       save_    = nullptr;
    const char*  fw_      = "";

    uint8_t rx_[kMaxSysex];
    int     rx_n_   = 0;
    bool    in_sx_  = false;
    bool    host_   = false;
    uint32_t last_rx_ = 0;

    bool    writing_ = false;
    uint8_t got_[(ui::kMaxSongs + 7) / 8] = {};

    uint64_t state_sig_  = ~0ull;
    uint32_t state_sent_ = 0;
};
}  // namespace om::link
