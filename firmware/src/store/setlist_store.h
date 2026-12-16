// Setlist in flash: formato dell'immagine salvata nella QSPI e conversione da/verso il modello.
//
// Gli effetti sono salvati con il loro id a 3 lettere ("DLY"), non con l'indice del registro:
// un firmware nuovo con moduli in un altro ordine legge bene i preset vecchi, e un modulo tolto
// diventa uno slot vuoto. I valori dei parametri sono salvati per posizione (ordine di ModuleInfo).
//
// Due copie (A e B) in due aree della flash, con un numero di sequenza e un CRC32: si scrive
// sempre la copia più vecchia, così un'interruzione a metà lascia intatta l'ultima buona.
// Questa parte non tocca la flash e si prova sul Mac (test/test_link.cpp); la scrittura è in main.cpp.
#pragma once
#include <cstddef>
#include <cstdint>
#include "ui/model.h"

namespace om::store
{
constexpr uint32_t kMagic   = 0x4C534D4F;  // "OMSL"
constexpr uint16_t kVersion = 1;

// Aree nella flash QSPI da 8 MB (offset dall'inizio del chip). Il bootloader Daisy usa i primi
// 256 KB e il firmware sta da 0x40000 (al massimo 480 KB): le setlist stanno ben oltre, quindi
// sopravvivono agli aggiornamenti del firmware.
constexpr uint32_t kAreaA    = 0x00600000;
constexpr uint32_t kAreaB    = 0x00610000;
constexpr uint32_t kAreaSize = 0x00010000;  // 64 KB ciascuna

struct StoredSlot
{
    char    id[4];  // "DLY" + 0; tutto 0 = vuoto
    uint8_t on;
    uint8_t np;  // valori salvati
    uint8_t pad[2];
    float   p[ui::kMaxParams];
};

struct StoredSong
{
    char       title[ui::kTitleMax + 1];
    uint8_t    pad;
    uint16_t   bpm;
    StoredSlot slots[ui::kSlots];
};

struct Image
{
    uint32_t   magic;
    uint16_t   version;
    uint16_t   count;
    uint32_t   seq;  // cresce a ogni salvataggio: vince la copia più recente
    char       name[ui::kNameMax + 1];
    uint8_t    pad[3];
    StoredSong songs[ui::kMaxSongs];
    uint32_t   crc;  // CRC32 di tutti i byte prima di questo campo
};
static_assert(sizeof(Image) <= kAreaSize, "l'immagine della setlist non sta nell'area di flash");

uint32_t Crc32(const void* data, size_t n);

// modello → immagine (calcola il CRC)
void Pack(const ui::Setlist& in, uint32_t seq, Image& out);

// immagine → modello. false se l'immagine non è valida (vuota, rovinata, altra versione).
bool Unpack(const Image& in, ui::Setlist& out);

// la copia valida più recente tra A e B: nullptr se nessuna è valida
const Image* Newest(const Image* a, const Image* b);

// porta un brano nei limiti del pedale: titolo terminato, BPM, valori dei parametri, slot vuoti puliti
void Sanitize(ui::Song& s);
}  // namespace om::store
