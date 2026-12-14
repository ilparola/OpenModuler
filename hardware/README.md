# OpenModuler: circuit (rev A)

The complete schematic of the pedal, built around a [Daisy Seed3](https://electro-smith.com/) module: instrument input buffer, stereo output, relay true bypass, power supply and every connection to the controls.

**[View the schematic as PDF](openmoduler-schematic.pdf)**, or open `openmoduler.kicad_pro` in KiCad 10.

> The PCB layout, Gerbers and assembly files are **not** part of this repository. The schematic is everything you need to understand, modify or build the circuit, for example on perfboard: see [Building it](#building-it).

## Files

| File | Contents |
|---|---|
| `openmoduler-schematic.pdf` | schematic, ready to read |
| `openmoduler.kicad_sch`, `openmoduler.kicad_pro` | KiCad 10 project |
| `gen_schematic.py` | **source of the schematic**: parts and nets are defined here |
| `netlist-attesa.json` | expected netlist, written by the generator |
| `check_netlist.py` | compares KiCad's netlist with the expected one |
| `lib/` | schematic symbols for the diodes, relays and transistor (no PCB footprints) |

The schematic uses net labels instead of drawn wires: pins with the same label are connected.

## How it works

- **Input:** high-impedance buffer (1 MΩ) around an OPA1652, so the pickup is not loaded and keeps its treble. A second stage sets the level for the Daisy's line input.
- **Bias:** filtered 10 k / 10 k divider, about 4.5 V.
- **Output:** passive, one per channel: 10 µF in series, 100 Ω, 100 kΩ to ground.
- **True bypass:** two DPDT relays. K1 connects IN directly to OUT L and disconnects the input buffer; K2 sends the clean signal to OUT R as well. With the pedal off, the signal still passes.
- **Power:** 9 V DC, **centre negative**, with reverse-polarity protection (SS14).

## Bill of materials

| Ref | Qty | Part | LCSC |
|---|---|---|---|
| U1 | 1 | OPA1652AIDR, SOIC-8 | C30025 |
| K1, K2 | 2 | Omron G6K-2F-Y DC5 relay | C47190 |
| Q1 | 1 | MMBT3904 | C20526 |
| D1 | 1 | SS14 | C2480 |
| D2, D3 | 2 | 1N4148W | C81598 |
| R1 | 1 | 10 Ω | C22859 |
| R7, R12, R13, R15, R16, R20, R21, R22 | 8 | 100 Ω | C22775 |
| R19 | 1 | 220 Ω | C22962 |
| R17 | 1 | 1 kΩ | C21190 |
| R8 | 1 | 3.3 kΩ | C22978 |
| R9 | 1 | 4.7 kΩ | C23162 |
| R2, R3, R10, R11 | 4 | 10 kΩ | C25804 |
| R14, R18, R23 | 3 | 100 kΩ | C25803 |
| R4, R5, R6 | 3 | 1 MΩ | C22935 |
| C9 | 1 | 100 pF | C14858 |
| C12 | 1 | 330 pF | C1664 |
| C10 | 1 | 1 nF C0G | C106246 |
| C13 | 1 | 33 nF C0G | C2443230 |
| C2, C4, C7, C14 | 4 | 100 nF, 0603 | C14663 |
| C8 | 1 | 100 nF, 0805 | C49678 |
| C5, C11, C15, C16 | 4 | 10 µF, 0805 | C15850 |
| C1, C3, C6 | 3 | 100 µF 25 V electrolytic | C2836443 |

Resistors are 0603. Off-board parts: Daisy Seed3, 1.28" round GC9A01 display (240×240, SPI), EC11 encoder with push button, 2 **momentary** footswitches, 3 mono 6.35 mm jacks, a 9 V DC socket and an LED.

## Connections

| Connector | Pins | Goes to |
|---|---|---|
| J1 PWR | 1 = +9 V, 2 = GND | DC socket (sleeve +, centre −) |
| J2 IN | 1 = tip, 2 = sleeve | input jack |
| J3 OUT L | 1 = tip, 2 = sleeve | left (or mono) output jack |
| J10 OUT R | 1 = tip, 2 = sleeve | right output jack |
| J4 FS1 | 1 = FS1, 2 = GND | BYPASS footswitch |
| J11 FS2 | 1 = FS2, 2 = GND | NEXT/PREV footswitch |
| J5 LED | 1 = anode, 2 = GND | status LED (R19 is its series resistor) |
| J6 ENC | A, C (GND), B, SW, SW (GND), 3V3 | EC11 encoder. On a KY-040 module: CLK→A, DT→B, SW→SW, GND→C, +→3V3 |
| J7 DISPLAY | 3V3, GND, SCL, SDA, DC, CS, RST, BLK | GC9A01 module: match the pin **names**, the order can differ |
| J8, J9 | 1–20, 21–40 | Daisy Seed3 |

Daisy pin assignments live in [`firmware/src/board.h`](../firmware/src/board.h).

## Building it

There is a perfboard version that uses through-hole parts. It differs slightly from the schematic above (OPA2134 op-amp, a single 9 V relay and mono output):

- [Hole-by-hole layout of the audio board](../docs/montaggio/basetta-audio.html) (download it and open it in a browser)
- [Wiring of the digital board](../docs/montaggio/basetta-digitale.md)
- [Relay bypass](../docs/montaggio/bypass-rele.md)
- [Shopping list](../docs/LISTA-ACQUISTI.md)

To try only the firmware you need no circuit at all: see the bench setup in the [firmware README](../firmware/README.md).

## Changing the schematic

Edit `gen_schematic.py`, not the `.kicad_sch`, which is overwritten at every run. The script expects KiCad 10 in the default macOS location. From the repository root:

```bash
python3 hardware/gen_schematic.py
kicad-cli sch erc hardware/openmoduler.kicad_sch -o /tmp/erc.rpt
kicad-cli sch export netlist --format kicadsexpr -o /tmp/openmoduler.net hardware/openmoduler.kicad_sch
python3 hardware/check_netlist.py /tmp/openmoduler.net hardware/netlist-attesa.json
kicad-cli sch export pdf -o hardware/openmoduler-schematic.pdf hardware/openmoduler.kicad_sch
```

## License

[CERN-OHL-S-2.0](LICENSE) (strongly reciprocal). Third-party symbols in `lib/` keep their own terms.
