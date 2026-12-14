# OpenModuler — app di configurazione

App desktop (Flutter) per preparare le setlist del pedale OpenModuler: brani, BPM e preset di 8 slot effetto, con l'anteprima del display tondo. Gira su **macOS, Linux e Windows**.

![finestra](docs/finestra.png)

## Cosa fa (versione 0.1)
- **Setlist:** brani con titolo e BPM (anche col TAP), riordinabili trascinandoli, nuovo, duplica, elimina.
- **Preset:** per ognuno degli 8 slot l'effetto (o nessuno), ON/OFF e i parametri con limiti, passi, unità e opzioni **del firmware**. Gli slot si scambiano trascinandoli.
- **CPU stimata** come sul pedale: 10 % di base + il costo di ogni slot occupato, massimo 100 %. Un effetto che sforerebbe il budget non si può scegliere.
- **Anteprima del display** 240×240 (schermate LIVE e BANCO), disegnata con le stesse regole di `simulator/ui.js` e il font Inter: il puntino batte al BPM del brano.
- **File `.omset`** (JSON leggibile, [formato](docs/FORMATO-FILE.md)): Nuova, Apri, Salva, Salva come. Scorciatoie ⌘N, ⌘O, ⌘S, ⇧⌘S (Ctrl su Linux e Windows).
- **Pedale:** protocollo USB MIDI SysEx [progettato e documentato](docs/PROTOCOLLO.md). Il firmware non lo ha ancora, quindi "Connetti pedale simulato" collega l'app a un pedale finto in memoria che parla lo stesso protocollo: leggi, invia la setlist, suona un brano e ritocca i parametri dal vivo.

## Effetti a moduli: niente elenco cablato
L'app non conosce nessun effetto per nome. Tutto (id, nome, sigla, colore, costo CPU, parametri) viene dal **catalogo**:
- senza pedale: `assets/catalog.json`, generato dai sorgenti del firmware (`firmware/src/fx/modules/*.cpp` e `modules.def`);
- con il pedale collegato: il catalogo che il pedale invia a ogni connessione (comando GET_MODULE). Un modulo aggiunto da altri al firmware compare nell'app senza toccarla.

Dopo aver aggiunto o cambiato un modulo nel firmware ([guida](../firmware/docs/MODULI.md)):
```bash
cd app
dart run tool/gen_catalog.dart
```
Un test (`test/catalog_test.dart`) fallisce se `assets/catalog.json` non è allineato al firmware. Per controllarlo da solo: `dart run tool/gen_catalog.dart --check`.

## Installare Flutter
Serve Flutter 3.38 o più recente (`flutter --version`).
- **macOS:** Xcode e CocoaPods (`brew install cocoapods`).
- **Linux:** `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev`
- **Windows:** Visual Studio 2022 con "Sviluppo di applicazioni desktop con C++".

## Avviare
```bash
cd app
flutter pub get
flutter run -d macos      # oppure -d linux, -d windows
```

## Test
```bash
cd app
flutter test
```
| File | Cosa controlla |
|---|---|
| `test/catalog_test.dart` | catalogo allineato al firmware, parser dei moduli, passi e limiti dei parametri |
| `test/setlist_test.dart` | file JSON: salva/ricarica senza perdite, valori fuori limiti, effetti sconosciuti, file non validi, CPU |
| `test/protocol_test.dart` | impacchettamento 7 bit, cornice SysEx, checksum, tutti i comandi contro il pedale simulato, errori e timeout |
| `test/app_state_test.dart` | modifiche, budget CPU, salvataggio su disco, connessione/invio/lettura con il pedale simulato |
| `test/screens_test.dart` | disegna la finestra (1440×900 e la minima 1100×700) in `build/screens/*.png`, senza overflow |

## Creare l'app da distribuire
```bash
flutter build macos       # build/macos/Build/Products/Release/openmoduler.app
flutter build linux       # build/linux/x64/release/bundle/
flutter build windows     # build\windows\x64\runner\Release\
```
Si compila ogni piattaforma sul proprio sistema operativo.

## Struttura
| Percorso | Contenuto |
|---|---|
| `lib/model/catalog.dart` | catalogo dei moduli: `ParamDef` (passo, limiti, formato come sul display), `ModuleDef`, `Catalog` |
| `lib/model/setlist.dart` | setlist, brani, slot, CPU, controlli; lettura/scrittura JSON |
| `lib/model/setlist_file.dart` | file `.omset` e setlist di esempio (la stessa del simulatore) |
| `lib/catalog/firmware_parser.dart` | legge `ModuleInfo`/`Param` dai sorgenti C++ del firmware |
| `tool/gen_catalog.dart` | genera `assets/catalog.json` |
| `lib/protocol/sysex.dart` | cornice SysEx, impacchettamento 7 bit, checksum, `SysexAssembler` |
| `lib/protocol/messages.dart` | comandi, esiti, codifica dei messaggi |
| `lib/protocol/transport.dart` | `MidiTransport`: trasporto astratto di messaggi SysEx |
| `lib/protocol/pedal_client.dart` | richieste al pedale con sequenza e timeout |
| `lib/protocol/fake_pedal.dart` | pedale simulato (riferimento per il firmware) |
| `lib/ui/display_painter.dart` | anteprima del display: porting di `gfx.js` e delle schermate LIVE/BANCO di `ui.js` |
| `lib/ui/home_page.dart`, `preset_editor.dart`, `widgets.dart` | interfaccia |
| `lib/app_state.dart` | stato dell'app |
| `assets/fonts/` | Inter (SemiBold, Bold, ExtraBold), licenza OFL in `Inter-LICENSE.txt` |

## Prossimi passi
1. **USB MIDI vero:** nel firmware (libDaisy ha la classe USB MIDI) e nell'app un `MidiTransport` reale. Il pacchetto `flutter_midi_command` copre macOS, Linux e Windows, oppure si scrive un piccolo plugin su CoreMIDI/ALSA/WinMM. Al resto pensano già `PedalClient` e `SysexAssembler`.
2. Salvataggio della setlist in flash sul pedale (tappa 5 del firmware), poi il COMMIT del protocollo.
3. Preset separati dai brani e scene (`docs/DESIGN.md` §5): alzano la versione del file e del protocollo.
4. Anteprima anche delle schermate EFFETTO e MANOPOLA; aggiornamento del firmware dall'app.
