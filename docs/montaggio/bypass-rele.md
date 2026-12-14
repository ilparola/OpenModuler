# Relay bypass (true bypass)

> **Rev A schematic:** there are two relays. **K1** handles IN → OUT L and disconnects the buffer. **K2**, identical, sends the clean signal to OUT R as well. The same transistor drives both coils, each with its own 2 × 100 Ω and its own diode. The diagram below describes the single relay of the perfboard version.

**Goal:** with the pedal on, when no effect is active (or when you press bypass), the signal goes **straight from the IN jack to the OUT jack**. It does not pass through the buffer, the converters or the DSP.
A useful side effect: the pedal is also in bypass **when it is off**. If it fails during a gig, your sound still gets through.

## Parts
| Ref | Part | Notes |
|---|---|---|
| K1 | **DPDT signal relay, 9 V coil**, such as Omron G5V-2-H1-DC9 / Fujitsu RY-9W-K | e.g. [ProTechTrader 9VDC DPDT](https://www.amazon.it/Protechtrader-non-latching-non-polarized-elettronico-sensibilit%C3%A0/dp/B01JD35LXU) (405 Ω coil, about 21 mA). Alternative: [HK19F-DC9V-SHG](https://www.amazon.it/DC5V-SHG-HK19F-DC12V-SHG-HK19F-DC24V-SHG-Bobina-Potenza/dp/B0D4KS9G1S) |
| Q1 | Small NPN transistor: 2N3904, BC547 or BC337 | |
| D2 | **1N4148** diode | [Chanzon, 100 pcs](https://www.amazon.it/Chanzon-1N4148-commutazione-velocit%C3%A0-confezione/dp/B079KJ91JZ). Protects Q1 from the coil's voltage spike |
| R20 | 1 kΩ | base resistor |
| R21 | 100 kΩ | base pull-down: during start-up the relay stays at rest, so in bypass |

Assembly: use a small piece of perfboard (e.g. 3×7 cm) near the jacks. The pinout changes from model to model: follow the **diagram printed on the relay** or its datasheet, and check the contacts with a multimeter in continuity mode.

## Diagram
```
                      RELAY K1 (drawn at rest = BYPASS)

 IN jack (tip) ────┬──────────── COM2 ──○ NC2   (unused)
                   │                   └─● NO2 ──────────► IN pad   (audio board, buffer)
                   │
                   └──────────── NC1 ●─┐
 OUT pad (audio board) ────────── NO1 ○─┴── COM1 ─────────► OUT jack (tip)

 ● = contact closed at rest        ○ = open at rest

 Jack grounds: they stay connected to IN_GND / OUT_GND as before.

 Coil drive:
   VIN (+8.7 V, VIN pad) ──┬───────────── K1 coil (+)
                           │                    │
                         D2 1N4148 (cathode towards VIN)
                           │                    │
                           └───────────── K1 coil (−) ── Q1 collector
   Daisy pin 7 (D6) ── R20 1k ──┬── Q1 base
                                R21 100k
                                │
                              DGND ──────────────────────── Q1 emitter
```

| State | Coil | Signal path |
|---|---|---|
| **Bypass** (at rest, also when off) | off | IN → NC1 → COM1 → OUT. The buffer is disconnected from the guitar (NO2 open), so the signal is left untouched |
| **Effects active** | powered (D6 high) | IN → COM2 → NO2 → buffer → Daisy → OUT pad → NO1 → COM1 → OUT |

The second contact (pole 2) disconnects the buffer from the guitar in bypass. This also removes the 1 MΩ load of the input stage.

## Firmware logic
Build the firmware with `make OM_BENCH=0`: the default build is for a bare Daisy with no relay.

- **Automatic bypass:** if every slot in the current preset is OFF, the relay goes to rest and the signal passes straight through. As soon as you turn on an effect, the relay switches on.
- **Manual bypass:** press the left footswitch (FS1). It acts immediately.
- **Click-free switching:**
  - to turn effects on: DSP output muted → relay ON → wait 10 ms (the relay takes about 5 ms to switch) → 15 ms fade-in;
  - to go to bypass: 15 ms fade-out → relay OFF.
- **Delay and reverb tails:** for now they are cut when you go to bypass. A per-preset "tails in bypass" option is an idea for later: the relay would stay on, with the DSP no longer feeding the clean signal to the effects, until the output drops below −60 dB (or for 5 s at most).
- At power-on the relay stays at rest (bypass) until the firmware has started, thanks to R21.

## Extra connections to the digital board
| From | To |
|---|---|
| Daisy pin 7 (D6) | R20 (Q1 base) |
| DGND (Daisy pin 40) | Q1 emitter, R21 |
| VIN pad (audio board) | K1 coil (+), D2 cathode |
