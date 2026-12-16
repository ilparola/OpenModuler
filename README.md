<p align="center">
  <img src="docs/logo.png" width="220" alt="OpenModuler logo">
</p>

<h1 align="center">OpenModuler</h1>

<p align="center">
  <b>An open source modulation pedal for guitar, built for playing a setlist live.</b><br>
  Seven stereo effects, eight slots per song, a round display and true bypass.
</p>

<p align="center">
  <img alt="Software license: GPL-3.0" src="https://img.shields.io/badge/software-GPL--3.0-blue">
  <img alt="Hardware license: CERN-OHL-S-2.0" src="https://img.shields.io/badge/hardware-CERN--OHL--S--2.0-orange">
  <img alt="Status: prototype" src="https://img.shields.io/badge/status-prototype-yellow">
  <a href="CONTRIBUTING.md"><img alt="Pull requests welcome" src="https://img.shields.io/badge/PRs-welcome-brightgreen"></a>
</p>

<p align="center">
  <img src="enclosure/anteprime/assemblato.png" width="640" alt="3D model of the pedal: round display, encoder, two footswitches">
</p>

OpenModuler puts your modulation, delay and reverb in one box and organises them by **song**. Step on a switch and the next song in the set is ready, with its own effect chain, settings and tempo. This repository has what you need to study it, build it and change it: circuit, 3D-printable enclosure, firmware and desktop app.

## Features

- **7 effects:** delay, reverb, chorus, phaser, tremolo, vibrato and octaver
- **8 slots per song**, in any order, with the same effect more than once if you like
- **Mono in, stereo out**, processed at 48 kHz
- **Relay true bypass** on both outputs, which also passes the signal when the pedal is off
- **Made for the stage:** next and previous song on a footswitch, large titles, and turning the encoder on the live screen does nothing, so you can't knock a setting by accident
- **A desktop app for your setlists:** keep one setlist per band, load it onto the pedal over USB, and edit sounds live while you play
- **Easy to extend:** an effect is one C++ file, and the pedal's menus and the app find it on their own

<p align="center">
  <img src="docs/pedal-screens.png" width="760" alt="The pedal's round display: live screen, next song, bypass, choosing a slot, choosing a parameter, setting its value">
</p>

## What's in the repository

| Folder | What it is | Built with |
|---|---|---|
| [`hardware/`](hardware/README.md) | **Circuit:** schematic, bill of materials, connections | KiCad 10 |
| [`enclosure/`](enclosure/README.md) | **3D-printable enclosure:** parametric model and ready-to-print STL files | OpenSCAD |
| [`firmware/`](firmware/README.md) | **Firmware:** effects, display, controls | C++17, libDaisy |
| [`app/`](app/README.md) | **Desktop app** for setlists, on macOS, Linux and Windows | Flutter |
| [`simulator/`](simulator/README.md) | The pedal's interface in a browser, no hardware needed | JavaScript |
| [`docs/`](docs/DESIGN.md) | Design document and perfboard assembly guides | |

The PCB layout and Gerber files are not included. You can build the circuit on perfboard or design your own board from the schematic.

## Project status

OpenModuler is a **working prototype in active development**, not a finished product.

| Part | Status |
|---|---|
| Effects, effect chain, display and controls | ✅ implemented |
| Simulator | ✅ implemented |
| Desktop app: setlist library, editor, display preview | ✅ implemented |
| Circuit rev A | 🧪 schematic complete, passes the electrical rules check |
| Enclosure | 🧪 modelled, some dimensions still to be confirmed on real parts |
| Saving the setlist on the pedal (QSPI flash) | ✅ implemented |
| Connecting the app to the pedal over USB: load a setlist, live editing | ✅ implemented, tested on macOS (Linux and Windows still to try) |

## Try it without any hardware

Clone the repository, including the Daisy libraries:

```bash
git clone --recurse-submodules https://github.com/ilparola/OpenModuler.git
cd OpenModuler
```

**Simulator:** open `simulator/index.html` in your browser. Arrow keys turn the encoder, `Enter` clicks it, `B` is bypass and `Space` is next song.

**Desktop app:** with [Flutter](https://docs.flutter.dev/get-started/install) 3.38 or later:

```bash
cd app
flutter pub get
flutter run -d macos   # or: -d linux, -d windows
```

<p align="center">
  <img src="app/docs/finestra.png" width="760" alt="Desktop app: setlist library and songs on the left, effect chain in the middle, display preview on the right">
</p>

## Build the pedal

1. **Circuit.** You need a [Daisy Seed3](https://electro-smith.com/), a 1.28" GC9A01 round display, an EC11 encoder, two momentary footswitches and the parts in the [bill of materials](hardware/README.md#bill-of-materials).
2. **Enclosure.** Print the files in [`enclosure/stl/`](enclosure/stl). PETG is recommended, and no supports are needed. Check the dimensions against your own parts first.
3. **Firmware.** You need `make`, `dfu-util` and the [Arm GNU Toolchain](https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads) (developed with 14.3). Set `GCC_PATH` to the `bin` folder of your toolchain:

```bash
cd firmware
export GCC_PATH=/path/to/arm-gnu-toolchain/bin
make libs                # once: builds libDaisy and DaisySP
make OM_BENCH=0          # for the full circuit; plain `make` is for a bare Daisy on a breadboard
make program-boot        # once: installs the Daisy bootloader (Daisy in DFU mode)
make OM_BENCH=0 flash    # loads the firmware over USB
```

Run `make clean` when you switch between the two variants. The [firmware README](firmware/README.md) explains DFU mode and the breadboard setup.

> **Power:** 9 V DC, **centre negative**. Check the polarity with a multimeter before connecting the Daisy.

## Write your own effect

Add a file to `firmware/src/fx/modules/`, then one line to `modules.def`. Name, colour, parameters and CPU cost are declared in the module, so the menus need no changes. The [module guide](firmware/docs/MODULI.md) has a complete example, and you can test on your computer:

```bash
cd firmware
make test-fx
```

## Contributing

Bug reports, effects, translations and improvements are all welcome. **Anyone can open a pull request**, and the maintainer reviews and approves each one before it is merged. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

The detailed documentation, the code comments and the interface are currently in Italian. Help with translating them is very welcome.

## License

- **Software** (`firmware/`, `app/`, `simulator/`, `tools/`): [GPL-3.0](LICENSE)
- **Hardware and its documentation** (`hardware/`, `enclosure/`, `docs/`): [CERN-OHL-S-2.0](hardware/LICENSE)

You can use, modify and sell what you build from this repository, as long as you share your changes under the same license.

Third-party parts keep their own licenses: [libDaisy](https://github.com/electro-smith/libDaisy) and [DaisySP](https://github.com/electro-smith/DaisySP) (MIT), the [Inter](https://rsms.me/inter/) typeface (OFL), and the KiCad and JLCPCB symbols.

OpenModuler is an independent project, not affiliated with Electrosmith or any other brand mentioned here.
