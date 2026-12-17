# OpenModuler — firmware

Daisy Seed3 · libDaisy + DaisySP (in `lib/`) · compilatore Arm GNU 14.3 (non incluso nel repository: mettilo in `../tools/arm-gcc`, oppure passa `GCC_PATH=/percorso/bin` a `make`).

## Comandi
```bash
cd firmware
make                 # compila per la PCB
make OM_BENCH=1      # compila per il BANCO (solo Daisy sulla breadboard, senza PCB)
make test            # test della logica sul Mac (footswitch, bypass, encoder, UI)
make test-fx         # prova i moduli effetto sul Mac (stabilita', comportamento, costo)
make screens         # disegna tutte le schermate sul Mac in build/screens/*.png
make program-boot    # UNA VOLTA: installa il bootloader Daisy
make flash           # carica il firmware via USB, senza toccare i tasti
```
Dopo aver cambiato `OM_BENCH`, esegui prima `make clean`.

## Come gira il firmware
La flash interna dello STM32 è di soli 128 KB e il firmware con font e display ne occupa circa 170 KB.
Per questo si usa il **bootloader Daisy** (ufficiale Electro-Smith):
- il bootloader sta nella flash interna;
- il firmware sta nella flash QSPI da 8 MB del Daisy;
- a ogni accensione il bootloader copia il firmware nella RAM da 480 KB e lo avvia. Va veloce come dalla flash interna.

**È reversibile.** La modalità DFU (BOOT + RESET) è nella ROM del chip e non si può cancellare. Da lì si può sempre caricare un firmware "normale" (`APP_TYPE = BOOT_NONE`), che sovrascrive il bootloader.

### Installare il bootloader (una volta sola)
1. Daisy in modalità DFU: tieni premuto **BOOT**, premi e rilascia **RESET**, rilascia BOOT.
2. `make program-boot`

### Caricare il firmware (ogni volta)
Con il pedale collegato via USB e acceso: `make flash`.
Il comando scrive `OM:DFU` sulla seriale USB; il firmware mette il relè a riposo (bypass), spegne lo schermo
e riparte nel bootloader Daisy, che aspetta senza limite di tempo. `make flash` carica il firmware una volta sola
e scrive `Download done.` se è andato tutto bene.

Se il firmware nel Daisy non risponde (è vecchio, senza il comando, oppure incompleto): lancia `make flash`
e poi stacca e riattacca l'alimentazione. A ogni accensione il bootloader ascolta per 2,5 s e `make flash` lo aspetta.
In alternativa, con il Daisy a portata di mano: premi **RESET**, poi **BOOT** mentre il LED pulsa.

Se la scrittura si interrompe a metà, il firmware nel Daisy è incompleto e non parte, ma il bootloader è intatto: rifai da capo.
Con `make program-dfu` il messaggio finale `Error during download get_status` è normale.

### Leggere il log
```bash
screen /dev/cu.usbmodem* 115200
```
Per uscire: `Ctrl+A`, poi `K`, poi `Y`. Appare la versione della scheda (deve dire **Seed3 OK**). Poi, ogni 2 secondi, CPU, stato del relè e tempo di disegno dello schermo, più ogni evento di footswitch ed encoder.

## Collaudo sul banco (senza PCB)
Collegamenti con fili sulla breadboard. I numeri sono i **pin fisici** del Daisy:

| Cosa | Pin Daisy | Note |
|---|---|---|
| Massa | 20 (AGND) e 40 (DGND) | collegale tra loro |
| Ingresso chitarra | 16 (Audio In 1) + massa | l'ingresso è di linea: la chitarra suona un po' più scura, per il test va bene |
| Uscita | 18 (Audio Out 1) + massa | verso ToneX, ampli o scheda audio, volume basso all'inizio |
| FS1 bypass | 5 (D4) → pulsante → massa | basta anche un filo da toccare a massa |
| FS2 next/prev | 6 (D5) → pulsante → massa | |
| Encoder | A → 22 (D15), B → 23 (D16), C → massa, SW → 24 (D17), altro SW → massa | |
| LED effetti | 35 (D28) → resistenza 220 Ω → LED → massa | |
| Relè (solo misura) | 7 (D6) | 3,3 V con effetti attivi, 0 V in bypass: si vede col multimetro |

**Display GC9A01** (il nome del pin è stampato sul modulo):

| Modulo | Pin Daisy |
|---|---|
| VCC | 38 (3V3 digitale) |
| GND | 40 |
| SCL | 9 (D8) |
| SDA | 11 (D10) |
| DC | 10 (D9) |
| CS | 8 (D7) |
| RST | 3 (D2) |
| BLK | 4 (D3) |

Fili corti, sotto i 15 cm: la SPI va a 25 MHz. Alimentazione: basta l'USB.

**Cosa provare (tappe 3 e 4: interfaccia ed effetti):**
- **LIVE**: titolo del brano, puntino che batte il tempo, icone degli effetti attorno. Girando la manopola si regola il **volume generale** dell'uscita effetti (da −30 a +12 dB, 1 dB a scatto, schermata VOLUME per 1,5 s). Il volume non fa parte dei preset, si regola anche dall'app e per ora riparte da 0 dB a ogni accensione.
- **FS2** tap → brano successivo (schermata grande col numero per 1,5 s), tenuto → precedente; FS2 + FS1 → scena. **FS1** → anello rosso BYPASS. La setlist è un anello: dopo l'ultimo brano torna il primo, e indietro dal primo si va all'ultimo.
- **Click in LIVE** → **BANCO**: girando si scorrono gli 8 slot e ESCI.
  - Click su uno slot con effetto → **EFFETTO**: ON/OFF, i parametri, CAMBIA EFFETTO, ESCI.
  - Click su un parametro → **MANOPOLA**: girando cambia il valore (girando veloce accelera), click = OK.
  - Click su uno slot vuoto (o CAMBIA EFFETTO) → **LISTA** degli effetti con la CPU stimata; quelli che non ci stanno sono grigi.
  - **Doppio click** (due click entro 250 ms) = la voce ESCI / ANNULLA della schermata: da MANOPOLA a EFFETTO, da EFFETTO al BANCO, dal BANCO a LIVE (o a SALVA se ci sono modifiche), da LISTA e SALVA = ANNULLA. Per distinguerlo, fuori da LIVE il click singolo parte dopo 250 ms.
  - ESCI con modifiche → **SALVA** / NON SALVARE / ANNULLA. SALVA scrive la setlist nella flash QSPI: resta anche da spento.
- **Suono**: tutti e 7 gli effetti, in stereo (OUT1 = sinistra, OUT2 = destra), con i parametri dello slot. Cambiando un valore nella MANOPOLA si sente subito; accensione, spegnimento e cambio brano non fanno click.
- **Breadboard:** il Daisy tende a sollevarsi dai fori. Se il display si spegne o l'encoder non risponde, prima di tutto premilo giù (meglio: innestalo su una strip femmina).
- Nel log, ogni 5 s: CPU e tempo di disegno dell'ultima schermata e del caso peggiore, poi il costo vero di ogni slot (`FX: 1.CHO 0.9% 2.DLY 1.1% 3.REV 5.2%`).

## Setlist in flash e app
- La setlist (fino a 99 brani) sta nella flash QSPI, in due copie A/B da 64 KB (offset `0x600000` e `0x610000`) con numero progressivo e CRC32: si scrive sempre la copia più vecchia, quindi se manca la corrente a metà resta quella di prima. Alla prima accensione, con la flash vuota, il pedale usa la setlist di prova.
- Ogni salvataggio (SALVA sul pedale, o dall'app) dura circa 0,55 s: display e footswitch si fermano per quel tempo, l'audio no.
- L'[app di configurazione](../app/README.md) parla col pedale sulla stessa seriale USB del log, con messaggi SysEx ([protocollo](../app/docs/PROTOCOLLO.md)). Legge catalogo e setlist, carica una setlist sovrascrivendo quella che c'è, e dal vivo cambia brano e parametri. Nel log compaiono righe come `App -> 2. Ferro e vento`.
- Prova veloce da terminale: `cd ../app && dart run tool/pedal_probe.dart`.

## Struttura
| File | Contenuto |
|---|---|
| `src/board.h` | pin della PCB e costanti hardware: unica fonte, coincide con `hardware/gen_schematic.py` |
| `src/footswitch.h` | logica FS1/FS2, porting 1:1 del simulatore, più l'antirimbalzo |
| `src/encoder.h` | decodifica dell'encoder in quadratura, resistente ai rimbalzi: uno scatto = un passo |
| `src/bypass.h` | commutazione del relè senza click (muto → relè → 10 ms → fade-in 15 ms) |
| `src/fx/module.h` | **interfaccia dei moduli effetto** e strumenti DSP condivisi. Guida: [docs/MODULI.md](docs/MODULI.md) |
| `src/fx/modules/` | i moduli: delay, riverbero (plate di Dattorro), chorus, phaser, tremolo, vibrato, octaver; elenco in `modules.def` |
| `src/fx/registry.*` | registro dei moduli: la UI e i preset li trovano da qui |
| `src/fx/chain.*` | catena audio a 8 slot: cambio di modulo senza blocchi, accensione e spegnimento senza click |
| `src/display/gc9a01.*` | driver del display: SPI1 a 25 MHz con DMA, invio a blocchi che non blocca il loop |
| `src/gfx/gfx.*` | primitive di `simulator/gfx.js` (cerchio, anello, arco, rettangolo, triangolo, testo) con antialiasing |
| `src/gfx/fonts.*` | font Inter generati da `tools/gen_fonts.py` (stesse dimensioni e pesi del simulatore) |
| `src/ui/model.h` | effetti, parametri, colori e layout: copia di `simulator/ui.js` |
| `src/ui/ui.*` | macchina a stati della UI (`ui.cpp`) e disegno delle schermate (`ui_draw.cpp`), porting 1:1 di `simulator/ui.js` |
| `src/ui/demo_setlist.h` | setlist di prova, copia di `simulator/setlist.js` |
| `src/store/setlist_store.*` | formato della setlist in flash (copie A/B, CRC32), controllo dei valori letti |
| `src/link/link.*` | protocollo con l'app (SysEx sulla seriale USB): risposte, scrittura atomica, dal vivo, STATO |
| `src/main.cpp` | programma principale |
| `ld/openmoduler_sram.lds` | linker per il bootloader, con il framebuffer nella RAM D2 |
| `test/` | test della logica, del protocollo e del formato in flash (`test_link.cpp`), disegno delle schermate sul Mac |

## Da sapere
- **Livello d'ingresso sulla PCB:** il buffer d'ingresso dimezza circa il segnale e ne inverte la fase. `kInputPathGain` in `board.h` (−0,49) lo compensa. Va misurato sulla scheda vera: stesso volume con effetti a zero e in bypass.
- **Font:** per cambiarli, modifica `tools/gen_fonts.py` e rigenera con `tools/.venv/bin/python tools/gen_fonts.py`.

## Prossime tappe
1. ~~Porting del resto di `simulator/ui.js`~~ (tappa 3, fatto).
2. ~~Effetti a moduli~~ (tappa 4, fatto: da ascoltare con i jack o sulla PCB e regolare i costi CPU misurati).
3. ~~Setlist salvata in QSPI e collegamento con l'app~~ (tappa 5, fatto).
4. Preset separati dai brani, scene, più setlist sul pedale.
