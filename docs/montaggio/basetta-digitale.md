# DIGITAL board: wiring

The Daisy Seed3 sits on **two 20-pin female headers**, **6 holes** apart (15.24 mm, or 0.6"), so you can remove it without desoldering.
The display, encoder, footswitches and jacks connect with wires soldered to the header pads, on the solder side, next to the pin shown.

## GC9A01 display (8-pin female header on the board, or direct wires)
| Display | Daisy (physical pin) | Name |
|---|---|---|
| VCC | 38 | 3V3 Digital |
| GND | 40 | DGND |
| SCL | 9 | D8 · SPI1 SCK |
| SDA | 11 | D10 · SPI1 MOSI |
| DC | 10 | D9 |
| CS | 8 | D7 |
| RST | 3 | D2 |
| BLK (if present) | 4 | D3 (or 3V3 to keep it always on) |

Keep the display wires **short (< 10 cm)** and away from the audio board.

## Encoder (EC11, 5 pins)
| Encoder | Daisy |
|---|---|
| A | 22 (D15) |
| B | 23 (D16) |
| C (common, middle pin on the 3-pin side) | 40 (DGND) |
| SW (either pin on the 2-pin side) | 24 (D17) |
| SW (the other one) | 40 (DGND) |

The pull-up resistors are the Daisy's internal ones, enabled by the firmware. No extra parts are needed.

## Footswitches (two, momentary)
| Footswitch | Terminal 1 | Terminal 2 |
|---|---|---|
| FS1: BYPASS (left) | 5 (D4) | 40 (DGND) |
| FS2: NEXT/PREV (right) | 6 (D5) | 40 (DGND) |

## Status LED (optional)
Daisy pin 35 (D28) → 1 kΩ resistor → LED anode (long leg). Cathode → DGND.

## Connections to the AUDIO board
| Audio board (pad) | Daisy | Notes |
|---|---|---|
| AIN | 16 (Audio In 1) | short wire, twisted with AGND if possible |
| AOUT | 18 (Audio Out 1) | same |
| AGND | 20 (AGND) | audio signal ground |
| VIN | 39 (VIN) | +9 V after the diode |
| DGND | 40 (DGND) | power ground |

The relay is driven from Daisy pin 7 (D6): see [bypass-rele.md](bypass-rele.md).

## Jacks (panel)
| Jack | Audio board |
|---|---|
| IN, tip | IN pad |
| IN, sleeve | IN_GND pad |
| OUT, tip | OUT pad |
| OUT, sleeve | OUT_GND pad |
| 9 V DC, centre (−) | DC− pad |
| 9 V DC, sleeve (+) | DC+ pad |

> The standard for pedals is **centre negative**. Before connecting the Daisy, check with a multimeter: you should read about **+9 V** between DC+ and DC−.

## Test order
1. **Daisy alone over USB** (no audio board): load "Blink", then test the display, and then the encoder and footswitches.
2. **Audio board alone**, without the Daisy and without the op-amp in its socket. Connect the 9 V supply and measure:
   - socket pin 8: about 8.7 V (9 V minus the diode drop);
   - VIN pad: about 8.7 V;
   - AREF bus (e.g. hole (6,2)): about 4.4 V.
3. Insert the OPA2134 and measure pin 1: about 4.4 V.
4. Connect the Daisy and load a **passthrough** firmware. Try guitar → pedal → ToneX.
5. First effect (tremolo), controlled by the encoder.

> **Bypass:** the jacks go through the relay. See [bypass-rele.md](bypass-rele.md). The direct "Jack → audio board" wiring above is only for testing without the relay.
