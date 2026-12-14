# Contributing to OpenModuler

Thanks for helping! Anyone can open an issue or a pull request. Every pull request is reviewed, and has to be approved by the maintainer ([@ilparola](https://github.com/ilparola)) before it is merged.

## Workflow

1. For anything bigger than a small fix, open an issue first so we can agree on the direction.
2. Fork the repository and create a branch from `main`.
3. Keep each pull request about one thing, and explain what changes and how you tested it.
4. Run the tests for the part you touched.

| You changed | Run |
|---|---|
| Firmware | `cd firmware && make test && make test-fx`, and build it for the Daisy if you can |
| An effect module | the above, then `cd app && dart run tool/gen_catalog.dart` and commit the updated catalog |
| Desktop app | `cd app && flutter test` |
| Circuit | the ERC and netlist check in [hardware/README.md](hardware/README.md) |
| Enclosure | `sh enclosure/anteprime.sh`, and commit the updated STL files and previews |

Say whether you tested on real hardware. "Not tested on hardware" is a perfectly fine answer.

Parts of the code comments and documentation are in Italian. Contributions in English are welcome, translations too.

## Good places to start

- **Write an effect.** Each one is a single C++ file plus one line in `modules.def`; the pedal's UI and the app pick it up on their own. See the [module guide](firmware/docs/MODULI.md).
- **Bring up USB MIDI** in the firmware. The [protocol](app/docs/PROTOCOLLO.md) is specified, and the app already speaks it with a simulated pedal.
- **Translate** the interface or the documentation.

## License of your contributions

By opening a pull request you confirm that you wrote the contribution, or have the right to submit it, and that you agree to both of these points:

1. Your contribution is published under the license of the folder it goes into: GPL-3.0 for software, CERN-OHL-S-2.0 for `hardware/`, `enclosure/` and `docs/`.
2. You also grant the maintainer (@ilparola) a perpetual, worldwide, non-exclusive, royalty-free, irrevocable license to use, modify, distribute and sublicense your contribution under other terms, including in commercial products such as assembled boards or PCBs whose layout is not published.

You keep the copyright on your work. The second point lets the maintainer sell hardware to fund the project; it takes nothing away from the open version.

Do not copy code or designs without permission. If you implement a published algorithm, cite it at the top of the file.
