<p align="center"><img src="docs/icona.png" width="128" alt="Icona di OpenModuler"></p>

# OpenModuler — app di configurazione

App desktop (Flutter) per preparare le setlist del pedale OpenModuler: brani, BPM e preset di 8 slot effetto, con l'anteprima del display tondo. Gira su **macOS, Linux e Windows**.

![finestra](docs/finestra.png)

## Cosa fa (versione 0.2)
- **Libreria di setlist:** tutte le tue setlist (una per band, una per le prove...) in *Le mie setlist*, a sinistra. Si salvano da sole, come file `.omset` in `Documenti/OpenModuler/Setlist` ([formato](docs/FORMATO-FILE.md)): nuova, duplica, elimina, importa ed esporta un file. Il file prende il nome della setlist.
- **Collegamento al pedale:** attacca il pedale con il cavo USB del Daisy e l'app lo trova da sola (anche dal pulsante *Connetti il pedale*). Legge dal pedale il catalogo degli effetti e la setlist che c'è sopra; nella libreria quella setlist ha l'icona USB.
- **Carica sul pedale:** sostituisce la setlist del pedale con quella aperta e la salva nella sua memoria. Prima chiede conferma e, se quella del pedale non è nella libreria, propone di salvarne una copia. Esempio: con la band 2 attacchi il pedale, apri "BAND 2", *Carica sul pedale*.
- **Dal vivo:** quando sul pedale c'è la setlist aperta, l'app e il pedale restano allineati.
  - Scegli un brano nell'app e il pedale lo suona; cambi brano coi footswitch e l'app lo segue.
  - Muovi un parametro e lo senti subito; dopo un secondo di pausa viene salvato anche sul pedale.
  - Aggiungi, togli o sposti brani e la setlist sul pedale si aggiorna da sola.
  - Giri l'encoder sul pedale e il valore cambia anche nell'app.
  - In alto a destra c'è il **volume generale** del pedale (−30…+12 dB), lo stesso dell'encoder nella schermata LIVE.
- **Preset:** per ognuno degli 8 slot l'effetto (o nessuno), ON/OFF e i parametri con limiti, passi, unità e opzioni **del firmware**. Gli slot si scambiano trascinandoli.
- **CPU stimata** come sul pedale: 10 % di base + il costo di ogni slot occupato, massimo 100 %. Un effetto che sforerebbe il budget non si può scegliere.
- **Anteprima del display** 240×240 (schermate LIVE e BANCO), disegnata con le stesse regole di `simulator/ui.js` e il font Inter: il puntino batte al BPM del brano.
- **Log del pedale** (in basso a destra): le righe che il firmware scrive sulla seriale, utili quando qualcosa non va.
- Scorciatoie: ⌘N nuova setlist, ⌘O importa, ⌘E esporta, ⌘S salva subito (Ctrl su Linux e Windows).
- Senza pedale, il menu ⋮ accanto a *Connetti il pedale* offre un **pedale simulato** che si comporta come quello vero.

Il protocollo con il pedale è in [docs/PROTOCOLLO.md](docs/PROTOCOLLO.md): messaggi SysEx sulla seriale USB, la stessa del log e di `make flash`. Serve il firmware 0.5 o più recente. Mentre l'app è collegata, `make flash` funziona lo stesso: il pedale si riavvia nel bootloader e l'app lo ritrova quando riparte.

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
- **Linux:** `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev`. Per usare la seriale del pedale l'utente deve essere nel gruppo `dialout`: `sudo usermod -aG dialout $USER`, poi rientra nella sessione.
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
| `test/app_state_test.dart` | modifiche, budget CPU, libreria (crea, rinomina, duplica, importa, elimina), caricamento con sovrascrittura e dal vivo con il pedale simulato |
| `test/screens_test.dart` | disegna la finestra (1440×900 e la minima 1100×700, anche col pedale collegato) in `build/screens/*.png`, senza overflow |
| `test/hardware/pedal_live_test.dart` | col **pedale vero**: carica una setlist di prova, cambio brano, parametri dal vivo, brano aggiunto, poi rimette la setlist di prima. Solo con `OM_PEDALE=1 flutter test test/hardware` |

Su macOS l'app non usa la sandbox di Apple (`macos/Runner/*.entitlements`): le serve la seriale USB e la cartella Documenti. Per distribuirla fuori dall'App Store va firmata e autenticata ("notarizzata") con un account sviluppatore Apple.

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
| `lib/model/library.dart` | libreria delle setlist (cartella di file `.omset`), confronto tra setlist |
| `lib/catalog/firmware_parser.dart` | legge `ModuleInfo`/`Param` dai sorgenti C++ del firmware |
| `tool/gen_catalog.dart` | genera `assets/catalog.json` |
| `lib/protocol/sysex.dart` | cornice SysEx, impacchettamento 7 bit, checksum, `SysexAssembler` |
| `lib/protocol/messages.dart` | comandi, esiti, codifica dei messaggi |
| `lib/protocol/transport.dart` | `MidiTransport`: trasporto astratto di messaggi SysEx |
| `lib/protocol/serial_transport.dart` | il pedale vero sulla seriale USB (solo `dart:io`, nessuna libreria nativa), riconoscimento del Daisy |
| `lib/protocol/pedal_client.dart` | richieste al pedale con sequenza e timeout |
| `lib/protocol/fake_pedal.dart` | pedale simulato (riferimento per il firmware) |
| `lib/ui/display_painter.dart` | anteprima del display: porting di `gfx.js` e delle schermate LIVE/BANCO di `ui.js` |
| `lib/ui/home_page.dart`, `preset_editor.dart`, `widgets.dart` | interfaccia |
| `lib/app_state.dart` | stato dell'app: libreria, collegamento, sincronizzazione dal vivo |
| `tool/gen_icons.dart` | icone di macOS, Windows e Linux dal logo (`assets/brand/logo_src.png`) |
| `tool/pedal_probe.dart` | prova veloce da terminale col pedale vero: `dart run tool/pedal_probe.dart` |
| `assets/fonts/` | Inter (SemiBold, Bold, ExtraBold), licenza OFL in `Inter-LICENSE.txt` |

## Prossimi passi
1. Provare la seriale su **Windows** (porte `COMn` aperte come file, riconoscimento da registro): su macOS è provata col pedale vero, su Linux usa lo stesso codice.
2. Preset separati dai brani e scene (`docs/DESIGN.md` §5): alzano la versione del file e del protocollo.
3. Più setlist in memoria sul pedale, da scegliere senza computer.
4. Anteprima anche delle schermate EFFETTO e MANOPOLA; aggiornamento del firmware dall'app.
