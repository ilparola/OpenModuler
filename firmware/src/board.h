// OpenModuler — mappa dei pin e costanti hardware della PCB rev A.
// Unica fonte di verità per il firmware: corrisponde a hardware/gen_schematic.py (dict DAISY).
#pragma once
#include "daisy_seed.h"

namespace om::board
{
// Display GC9A01 (SPI1, solo trasmissione)
constexpr daisy::Pin kDispRst  = daisy::seed::D2;   // pin fisico 3
constexpr daisy::Pin kDispBlk  = daisy::seed::D3;   // pin 4
constexpr daisy::Pin kDispCs   = daisy::seed::D7;   // pin 8  (SPI1 NSS)
constexpr daisy::Pin kDispSck  = daisy::seed::D8;   // pin 9  (SPI1 SCK)
constexpr daisy::Pin kDispDc   = daisy::seed::D9;   // pin 10 (usato come GPIO, MISO non serve)
constexpr daisy::Pin kDispMosi = daisy::seed::D10;  // pin 11 (SPI1 MOSI)

// Footswitch momentanei verso GND (pull-up interni)
constexpr daisy::Pin kFs1 = daisy::seed::D4;  // pin 5: BYPASS
constexpr daisy::Pin kFs2 = daisy::seed::D5;  // pin 6: NEXT / PREV

// Relè di bypass K1+K2 tramite Q1: alto = effetti, basso = true bypass (anche a riposo)
constexpr daisy::Pin kRelay = daisy::seed::D6;  // pin 7

// Encoder EC11: A, B, pulsante verso GND (pull-up interni)
constexpr daisy::Pin kEncA  = daisy::seed::D15;  // pin 22
constexpr daisy::Pin kEncB  = daisy::seed::D16;  // pin 23
constexpr daisy::Pin kEncSw = daisy::seed::D17;  // pin 24

// LED di stato (anodo tramite R19 220 Ω)
constexpr daisy::Pin kLed = daisy::seed::D28;  // pin 35

// ---- audio
constexpr float kSampleRate = 48000.f;
constexpr size_t kBlockSize = 48;  // 1 ms

// Guadagno del percorso analogico d'ingresso della PCB (stadio da datasheet Seed3 fig. 3.4):
// partitore 3k3 / (4k7 || 10k) ≈ 0.49, poi stadio invertente ×(−1).
// Il firmware lo compensa perché il livello con gli effetti sia uguale al bypass.
// DA MISURARE sulla scheda vera (vedi firmware/README.md).
constexpr float kInputPathGain = -0.49f;

// Tempi della commutazione senza click (docs/montaggio/bypass-rele.md)
constexpr float kRelaySettleMs = 10.f;  // il G6K commuta in ~3 ms: margine
constexpr float kFadeMs        = 15.f;
}  // namespace om::board
