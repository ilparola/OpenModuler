# Simulatore UI/UX — OpenModuler

Simula il display tondo GC9A01 (240×240), l'encoder con click e i due footswitch, per provare il flusso dell'interfaccia prima di avere l'hardware.

## Avvio
- Doppio click su `index.html`. Funziona anche offline: senza internet il font Inter è sostituito da quello di sistema.
- In alternativa, con un server locale: `python3 -m http.server 8765 --directory simulator`, poi apri http://localhost:8765

## Comandi
| Controllo | Mouse | Tastiera |
|---|---|---|
| Encoder: rotazione | rotella sopra la manopola, oppure trascina in cerchio (18° = 1 scatto, come un EC11 da 20 scatti) | `←` `→` |
| Encoder: click | click sulla manopola | `Invio` |
| Encoder: doppio click = ESCI / ANNULLA | due click entro 250 ms | `Invio` due volte |
| FS1 – bypass | click (istantaneo) | `B` |
| FS2 – brani | click = NEXT, tieni premuto ≥ 600 ms = PREV | `Spazio` |
| Scena | tieni premuto FS2 e premi FS1 | `Spazio` tenuto + `B` |

Pannello laterale: stato del relè di bypass, modifiche non salvate, stima CPU, setlist, registro eventi.
"Salva PNG" esporta la schermata 240×240 esatta, utile come riferimento per il firmware.

## File
| File | Contenuto | Sul pedale diventa |
|---|---|---|
| `gfx.js` | 7 primitive di disegno (cerchio, anello, arco, rettangolo arrotondato, triangolo, testo, misura testo) | wrapper C++ su LVGL o renderer custom |
| `ui.js` | macchina a stati UX + disegno di tutte le schermate + costanti (tempi, colori, layout, effetti) | `ui.cpp`, portato riga per riga |
| `setlist.js` | dati di esempio | preset in flash, caricati dall'app |
| `index.html` | pedale finto, input, pannelli | — |

## Regole per avere la UI IDENTICA sul display
1. **Risoluzione reale.** Il simulatore disegna su un canvas di 240×240 pixel e lo ingrandisce senza smoothing: ogni quadratino è un pixel del GC9A01. Tutte le coordinate in `ui.js` sono pixel del display (centro 120,120).
2. **Solo le primitive di `gfx.js`.** `ui.js` non usa altro. Ogni primitiva ha un equivalente diretto, indicato nel commento in cima a `gfx.js`.
3. **Font: Inter**, con le stesse dimensioni e pesi della tabella `FONTS`:

   | Nome | px | Peso |
   |---|---|---|
   | xs | 10 | Bold 700 |
   | s | 12 | SemiBold 600 |
   | m | 14 | Bold 700 |
   | l | 18 | ExtraBold 800 |
   | xl | 24 | ExtraBold 800 |
   | xxl | 40 | ExtraBold 800 |
   | huge | 64 | ExtraBold 800 |

   Conversione per LVGL (un file per riga, 4 bpp antialiasing come il canvas):
   ```
   lv_font_conv --font Inter-ExtraBold.ttf --size 24 --bpp 4 --format lvgl -r 0x20-0x7F,0xB0,0xB7,0xE0-0xFF -o inter_xl.c
   ```
   Il font `huge` (64 px) serve solo per le cifre: convertilo con `-r 0x30-0x39,0x2F,0x20` per risparmiare flash.
4. **Colori:** gli esadecimali in `C` e `FX[*].color`. L'opzione "colori RGB565" mostra già la quantizzazione del display (5-6-5 bit).
5. **Angoli:** 0° = ore 12, senso orario. In LVGL lo 0° è a ore 3, sempre in senso orario. Con `lv_arc_set_rotation(arc, 270)` l'angolo LVGL è `(angolo + 360) % 360`: per esempio −135° diventa 225°.
6. **Tempi:** tutti in `T` (pressione lunga FS2 600 ms, overlay brano 1.5 s, toast 1.4 s). Le accelerazioni dell'encoder sono in `encRotate`.
7. **Struttura del firmware:** il loop principale chiama `tick(now)` e poi `render()` solo se lo stato è cambiato. Su LVGL conviene invalidare solo le aree toccate: l'audio non deve mai aspettare il display.

## Schermate
- **LIVE:** bordo = catena di 8 slot (pieno = ON, anello = OFF, puntino = vuoto). Centro: numero del brano, titolo, BPM con il puntino che lampeggia a tempo. Anello rosso = bypass.
- **BANCO:** si gira tra gli 8 slot e ESCI (in basso). Lo slot selezionato è più grande e cerchiato. Al centro nome, ON/OFF, stima CPU.
- **EFFETTO:** lista rotativa `ON/OFF · parametri · CAMBIA EFFETTO · ESCI`, con l'arco colorato dell'effetto in alto.
- **MANOPOLA:** arco di 270° con il valore. Il click fissa il valore.
- **LISTA EFFETTI:** i 7 effetti + NESSUNO + ANNULLA. Se il budget CPU non basta, la voce è grigia con l'indicazione `CPU`.
- **SALVA:** all'uscita dal BANCO con modifiche: SALVA · NON SALVARE · ANNULLA.
- **Scena:** segnaposto (A–D) mostrato in LIVE accanto al BPM, finché le scene non entrano nel modello dati.
- **Overlay cambio brano:** freccia, numero grande, titolo. A fine setlist compare "FINE".
