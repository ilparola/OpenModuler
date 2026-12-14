# Shopping list: perfboard prototype (v2)

**Signal chain:** guitar → **OpenModuler** → (overdrive) → ToneX One.
The Daisy already handles all the digital audio. The only analogue circuit you need is **a high-impedance input buffer**: one op-amp and about twenty passive parts. Without it, a pickup connected directly to the Daisy would lose treble. The output to the ToneX is passive (one capacitor and two resistors). The 9 V supply goes to the Daisy's VIN, which accepts 4 to 17 V.

**You also need (not in the table):** a Daisy Seed3, a GC9A01 display, an EC11 encoder, hook-up wires, perfboards, a 9 V DC socket and mono jacks.

The links go to Amazon.it and were found with a web search. They are examples, not recommendations: **prices and availability have not been checked.**

## To buy

| # | Item | Qty | Link | Notes |
|---|---|---|---|---|
| 1 | **OPA2134PA** DIP-8 | 1 (+ spares) | [Reland Sun, 5 pcs](https://www.amazon.it/Reland-Sun-OPA2134PA-Amplificatori-prestazioni/dp/B09KZLWVP3) | you only need one, the others are spares |
| 2 | DIP-8 socket | 1 | [Oiyagai, 30 pcs](https://www.amazon.it/Oiyagai-Adattatore-presa-saldare-passo/dp/B075CJ9TGW) · alt. [Yongse, 10 pcs](https://www.amazon.it/Socket-Adaptor-Solder-Zoccolo-contatto/dp/B01CEG3XVA) | |
| 3 | Female headers, 2.54 mm, straight, **for square pins, 8.5 mm tall**: 1×20 (Daisy) and 1×8 (display) | 2 + 1 | search for "female pin header 1x20 2.54mm 8.5mm" | **NOT round (machined) holes**: the Daisy's 0.64 mm square pins usually don't fit. The 8.5 mm height lines up the USB-C port with the enclosure |
| 4 | Resistors, 1/4 W 1% | see below | [Healeved kit, 73 values](https://www.amazon.it/Healeved-Fotocamera-Assortimento-Resistenze-Elettronico/dp/B0CQVZBKC1) | it has all the values you need, but check 10 Ω and 3.3 kΩ |
| 5 | Ceramic capacitors | see below | [AUKENIEN 10 pF–100 nF](https://www.amazon.it/AUKENIEN-Condensateur-Kit/dp/B0B6RGQKDR) | |
| 6 | Film capacitor, 33 nF | 1 | [Fasizi film kit](https://www.amazon.it/Fasizi-assortimento-condensatori-poliestere-metallizzati/dp/B09Z2HQ5SQ) | a 33 nF C0G ceramic works too |
| 7 | Electrolytic capacitors, 10 µF and 100 µF (≥ 16 V) | see below | [10–470 µF kit](https://www.amazon.it/condensatore-10uf-470uf-assortimento-condensatori-elettrolitici/dp/B08HMV9KBJ) | |
| 8 | **1N5817** diode | 1 | [HUABAN, 20 pcs](https://www.amazon.it/HUABAN-raddrizzatori-barriera-Schottky-DO-204AL/dp/B08GYHTFQX) | protects the op-amp from a reversed power supply |
| 9 | **Momentary SPST footswitch** | 2 | [Gebildet, 2 pcs](https://www.amazon.it/Gebildet-Momentaneo-Interruttore-Normalmente-Pulsante/dp/B0C5QYKFTC) | BYPASS and NEXT/PREV. **Momentary, NOT latching** |
| 10 | Solid-core wire, 22–24 AWG, coloured | 1 kit | [6 spools](https://www.amazon.it/Solido-Filo-Solido-Diversi-Colorate-Wire-Hook/dp/B0BFMSR1YR) | for jumpers and wiring |
| 11 | USB-C data cable | 1 | [UGREEN C–C](https://www.amazon.it/UGREEN-Supporta-Ricarica-Compatible-MacBook/dp/B07PLSDPYN) | to program the Daisy |
| 12 | 3 mm LED (status) | 1 | [LED kit](https://www.amazon.it/assortimento-Componenti-elettronici-Pacchetto-assortiti/dp/B07WFP5D2R) | optional |
| 13 | **DPDT relay, 9 V coil** (G5V-2-H1-DC9 type) | 1 | [ProTechTrader 9VDC](https://www.amazon.it/Protechtrader-non-latching-non-polarized-elettronico-sensibilit%C3%A0/dp/B01JD35LXU) · alt. [HK19F-DC9V](https://www.amazon.it/DC5V-SHG-HK19F-DC12V-SHG-HK19F-DC24V-SHG-Bobina-Potenza/dp/B0D4KS9G1S) | true bypass ([bypass-rele.md](montaggio/bypass-rele.md)) |
| 14 | 2N3904 / BC547 NPN transistor | 1 | electronics shop or kit | drives the relay coil |
| 15 | 1N4148 diode | 1 | [Chanzon, 100 pcs](https://www.amazon.it/Chanzon-1N4148-commutazione-velocit%C3%A0-confezione/dp/B079KJ91JZ) | protection from the coil's voltage spike |

**Not needed:** an MCP6002 bias buffer (it only withstands 6 V, so 9 V would destroy it), a second input channel or active output stages.

## Exact values (audio board and relay)

| Resistors | Qty | References |
|---|---|---|
| 10 Ω | 1 | R13 |
| 2.2 MΩ | 1 | R1 (input pull-down) |
| 100 Ω | 3 | R3, R8, R11 |
| 3.3 kΩ | 1 | R4 |
| 4.7 kΩ | 1 | R5 |
| 10 kΩ | 4 | R6, R7, R9, R10 |
| 100 kΩ | 2 | R12, R21 (relay) |
| 1 MΩ | 1 | R2 |
| 1 kΩ | 2 | LED, R20 (relay) |

| Capacitors | Qty | References |
|---|---|---|
| 100 pF ceramic | 1 | C2 |
| 330 pF ceramic | 1 | C5 |
| 1 nF ceramic | 1 | C3 |
| 33 nF film | 1 | C6 |
| 100 nF ceramic | 3 | C7, C20, CD1 |
| 10 µF electrolytic | 4 | C1, C4, C8, C10 |
| 100 µF electrolytic | 3 | C9, C11, C21 |

If you are only missing a few values, you don't need the kits: single parts from an electronics shop are enough. A kit makes sense if you plan other projects.

## Perfboards
- **Audio:** one 7×9 cm board (24×30 holes), used in landscape. Hole-by-hole layout: [montaggio/basetta-audio.html](montaggio/basetta-audio.html).
- **Digital:** one 5×7 cm board for the Daisy on female headers. Wiring: [montaggio/basetta-digitale.md](montaggio/basetta-digitale.md).
