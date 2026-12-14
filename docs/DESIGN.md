# OpenModuler — Design v0.4

Pedale di sole modulazioni per chitarra, pensato per un setup con ToneX One come ampli e overdrive analogici davanti.
Hardware: Daisy Seed3 (STM32H750 a 480 MHz, 64 MB di SDRAM, 8 MB di flash, codec TAC5242), **1 display tondo GC9A01** (1.28", 240×240, SPI), 1 encoder con pulsante, **2 footswitch** (bypass · brani).

---

## 1. Budget DSP e valore di N

- Audio a **48 kHz, blocco da 48 campioni** (1 ms). Andare a 96 o 192 kHz qui non serve e dimezza il budget.
- Budget: circa 10.000 cicli per campione. Ne usiamo al massimo il 60–65% per il DSP, il resto va a UI, display e USB.
- Costi stimati per campione (da misurare nella fase 2):

| Effetto  | Cicli circa | Memoria SDRAM |
|----------|-------------|---------------|
| Tremolo  | 20–40       | –             |
| Vibrato  | 60–100      | ~20 ms di buffer |
| Chorus   | 100–250     | ~50 ms        |
| Phaser   | 80–200      | –             |
| Delay    | 80–200      | fino a 4 s per canale (~768 KB) |
| Octaver  | 50 (sub analogico) / 400–800 (pitch shift) | ~100 ms |
| Riverbero | 800–2000   | ~200 KB       |

- **N = 8 slot per preset.** Ogni slot accetta qualsiasi tipo di effetto, anche duplicato.
- Ogni effetto dichiara il proprio `cost` misurato. L'app e il firmware rifiutano un preset che supera il budget.
- Requisito "almeno 3 effetti per banco": soddisfatto con ampio margine.

## 2. Routing
```
Chitarra → OpenModuler → (overdrive) → ToneX One → impianto
                       ↘ OUT R (opzionale, stereo)
```
- 1 ingresso mono, **2 uscite: OUT L e OUT R**.
- **Impostazione USCITA** (menu SETTINGS):
  - **MONO** (predefinito): OUT L = somma L+R. È l'uso con il ToneX One.
  - **STEREO**: L e R separati, per delay, riverbero e chorus stereo verso due amplificatori.
- **Bypass a relè su entrambe le uscite:**
  - K1 commuta IN → OUT L e scollega il buffer;
  - K2 porta il segnale pulito anche su OUT R, così con due amplificatori nessuno resta muto.

## 3. Hardware

### 3.1 Stadi audio
- **Ingresso**: buffer ad alta impedenza (1 MΩ) dalla fig. 3.4 del datasheet, con un solo OPA2134PA (DIP-8). Serve perché il pickup collegato direttamente al Daisy, che ha ingressi a livello linea, perderebbe gli acuti.
- **Bias** 4.5 V: partitore 10k/10k filtrato (100 µF, 10 µF, 100 nF), senza buffer, perché alimenta solo 1 MΩ e un ingresso dell'op-amp.
- **Uscita**: passiva (10 µF in serie, 100 Ω, 100 kΩ verso massa). Il ToneX ha un ingresso ad alta impedenza, quindi non serve uno stadio attivo.
- **Alimentazione**: 9 V centro negativo → 1N5817 → VIN del Seed (4–17 V) e, tramite 10 Ω + 100 µF, il +9V_A dell'op-amp.
- **True bypass a relè** (DPDT, 9 V): a riposo IN→OUT diretto, buffer scollegato. Bypass automatico quando nessuno slot è ON, manuale con pressione lunga del footswitch. Funziona anche da spento. Vedi [bypass-rele.md](montaggio/bypass-rele.md).
- Layout: `tools/perfboard_audio.py` genera e verifica `docs/montaggio/basetta-audio.html`.

### 3.2 Pinout proposto

| Funzione | Pin Daisy | Pin fisico | Note |
|---|---|---|---|
| Display SCK | D8 | 9 | SPI1 |
| Display MOSI | D10 | 11 | SPI1 |
| Display DC | D9 | 10 | MISO non serve, usato come GPIO |
| Display CS | D7 | 8 | |
| Display RST | D2 | 3 | |
| Retroilluminazione | D3 | 4 | dimmerabile (luminosità palco/buio) |
| Encoder A/B/SW | D15 / D16 / D17 | 22 / 23 / 24 | |
| Footswitch FS1 (bypass) | D4 | 5 | pull-up interno, debounce software 5 ms |
| Footswitch FS2 (brani) | D5 | 6 | pull-up interno, debounce software 5 ms |
| Relè bypass | D6 | 7 | alto = effetti, basso/spento = true bypass ([bypass-rele.md](montaggio/bypass-rele.md)) |
| LED stato (WS2812, 1 pixel) | D28 | 35 | verde ON, rosso bypass, lampeggio a tempo |
| Jack expression | D23 (ADC 8) | 30 | opzionale |
| Audio In / Out / AGND | 16 / 18 / 20 | | dalla basetta audio |
| VIN / DGND | 39 / 40 | | 9 V dopo il diodo |
| MIDI TX / RX (TRS) | D13 / D14 | 14 / 15 | USART1, opzionale |
| Liberi | D0, D1, D5, D6, D11, D12 (I2C1), D18–D22, D24–D27, D29, D30 | | margine per espansioni future |
| Audio | In1 / Out1 | 16 / 18 | In2/Out2 (17/19) non usati |

L'USB-C della scheda va portato sul pannello con una prolunga. Serve per l'app (USB MIDI) e per l'aggiornamento del firmware (DFU).

### 3.3 Note sui display
- Con l'SPI a 40–50 MHz un frame intero (115 KB) richiede circa 20–25 ms, cioè circa 40 fps. Con DMA e **ridisegnando solo le zone cambiate** (archi e valori) la CPU resta quasi libera.
- Libreria: **LVGL** (supporta il GC9A01 e gestisce bene gli schermi tondi) con buffer parziali in SRAM. In alternativa un renderer minimale scritto apposta.
- Rumore: SPI veloce e audio vanno separati. Cavi corti verso i display, massa digitale e analogica divise, nessun clock SPI vicino agli stadi d'ingresso.

## 4. UX

### 4.1 Layout fisico
```
      ( DISPLAY )   [ENC]

    (FS1)   ●LED   (FS2)
   BYPASS         BRANI
```
Due footswitch affiancati: ci stanno in un contenitore 125B (66 mm di larghezza).

### 4.2 Schermata LIVE (predefinita)
Il display tondo si usa così: **bordo = catena, centro = canzone**.
```
        ╭───●───●───╮         ● icone degli slot attorno al bordo
      ●               ○        colorate = ON, grigie = OFF
     │    04 / 12      │
     │  ANIMA FRAGILE  │       centro: numero e titolo della canzone
     │   120 · sc. A   │       BPM e scena; il BPM lampeggia a tempo
      ○               ●
        ╰───●───○───╯
```
Codice colore: Delay blu · Riverbero viola · Chorus ciano · Phaser arancio · Tremolo giallo · Vibrato rosa · Octaver verde.

### 4.3 Navigazione con l'encoder (solo click e rotazione)
Tre livelli più la manopola. Nessuna pressione lunga, nessun timeout: si esce sempre con **ESCI**.

```
LIVE ──click──► BANCO ──click su effetto──► EFFETTO ──click su PARAM──► MANOPOLA
 ▲                │                           │                          │
 └──── ESCI ──────┘   ◄──────── ESCI ─────────┘   ◄── click (fissa) ─────┘
```

| Livello | Rotazione | Click |
|---|---|---|
| **LIVE** | nessun effetto (sicuro sul palco) | entra in BANCO |
| **BANCO** | scorre gli effetti della catena, poi `ESCI` | sull'effetto: entra in EFFETTO · su `ESCI`: torna a LIVE |
| **EFFETTO** | scorre `ON/OFF · PARAM1 … PARAMn · CAMBIA EFFETTO · ESCI` | `ON/OFF`: accende/spegne questo effetto · `PARAMx`: apre la MANOPOLA · `CAMBIA EFFETTO`: apre la LISTA EFFETTI · `ESCI`: torna a BANCO |
| **LISTA EFFETTI** | scorre `DELAY · RIVERBERO · CHORUS · PHASER · TREMOLO · VIBRATO · OCTAVER · ANNULLA` | sul tipo: sostituisce l'effetto e torna a EFFETTO (già sul nuovo) · `ANNULLA`: torna a EFFETTO senza cambiare nulla |
| **MANOPOLA** | cambia il valore, sentito in tempo reale | fissa il valore e torna a EFFETTO |

Schermate:
```
 BANCO                     EFFETTO                    MANOPOLA
   ╭──●──●──●──╮              ╭───────────╮              ╭─▰▰▰▰▰▰▱▱▱─╮
  ●            ○             │    DELAY     │           ▰               ▱
 │  ▶ DELAY     │            │   ON/OFF ●   │          │   DELAY TIME   │
 │  slot 3 / 6  │            │ ▶ TIME 420ms │          │     420 ms     │
  ○            ●             │   FDBK  35%  │           ▰               ▱
   ╰──●──○──ESCI╯             ╰─  ESCI  ────╯              ╰────────────╯
 l'icona selezionata          lista a scorrimento        anello = valore
 si ingrandisce sul bordo     centrata sulla voce        come un potenziometro
```

Regole:
- **I footswitch funzionano sempre**, a qualunque livello: FS1 (bypass) e FS2 (NEXT/PREV) agiscono subito e riportano a LIVE. Sul palco non resti mai bloccato in un menu.
- **Salvataggio**: le modifiche si sentono subito. All'uscita da BANCO verso LIVE, se qualcosa è cambiato, compare `SALVA · NON SALVARE`. "Non salvare" mantiene le modifiche fino al prossimo cambio canzone, poi tornano i valori salvati.
- La rotazione in MANOPOLA è accelerata: girando veloce i passi diventano più grandi.
- **Cambia effetto**:
  - `CAMBIA EFFETTO` sta dopo i parametri, vicino a ESCI, così non lo selezioni per sbaglio.
  - Nella lista l'effetto attuale è evidenziato e la rotazione parte da lì.
  - Ogni voce porta il colore del suo effetto.
  - Il nuovo effetto parte con i parametri di default. Restano posizione nella catena e ON/OFF dello slot.
  - Lo scambio avviene con un crossfade (code di delay e riverbero sfumate), senza click.
  - Se il nuovo effetto sfora il budget CPU, la voce appare grigia con `CPU` e non si può scegliere.
  - Come ogni modifica, conta come cambiamento: all'uscita compare `SALVA · NON SALVARE`.

### 4.4 Footswitch (due)
| Switch | Gesto | Azione |
|---|---|---|
| **FS1 – BYPASS** | pressione | bypass on/off **istantaneo**: scatta alla pressione, il relè commuta subito |
| **FS2 – BRANI** | tap | **NEXT**, al rilascio, senza attese |
| | pressione lunga (≥ 600 ms) | **PREV** |
| **FS2 tenuto + FS1** | combinazione | **SCENA successiva** (A → B → C → D) |

Regole:
- La combinazione si fa **tenendo premuto FS2 e poi premendo FS1**. Così il bypass di FS1 resta istantaneo, senza dover distinguere una pressione "contemporanea". Dopo una combinazione, il rilascio di FS2 non fa NEXT.
- I footswitch funzionano in qualunque schermata e riportano a LIVE.
- Feedback: al cambio brano il display mostra `▶ 05/12 TITOLO` o `◀ 03/12 TITOLO` in grande per 1.5 s. Al cambio scena compare `SCENA B`. Il LED è verde con gli effetti attivi e rosso in bypass.
- A fine setlist NEXT non fa nulla e il display mostra "FINE".
- Le code di delay e riverbero continuano dopo il cambio brano (spillover). On/off e cambio preset usano crossfade di 10–20 ms.

### 4.5 Altre schermate (voci in fondo al BANCO, prima di ESCI)
- **SETLIST**: scelta della setlist e salto diretto a una canzone.
- **PRESET**: modalità senza setlist, scorre i 30 banchi.
- **SETTINGS**: luminosità, livello d'ingresso e d'uscita.

## 5. Modello dati
```
Effect slot { type, enabled, params[8], tempoSync }
Preset      { name, bpm?, slots[8], scenes[0..3] }
Scene       { overrides: enabled mask + param deltas }
Setlist     { name, songs[]: { title, presetId, sceneStart, bpm? } }
```
- Salvati su QSPI in binario, con versione e CRC, in doppia copia (A/B) contro la corruzione.
- **Limiti** (scelti per comodità di UI e MIDI, non per la memoria):

  | Oggetto | Limite | Dimensione circa | Totale |
  |---|---|---|---|
  | Preset (banchi) | 128 (= Program Change MIDI 0–127) | ~320 B (8 slot × [tipo, on, 8 param float] + nome + bpm) | ~40 KB |
  | Setlist | 32 | intestazione 32 B | 1 KB |
  | Brani per setlist | 99 (il display mostra 2 cifre) | ~32 B (titolo 24 car., presetId, scena, bpm) | ~100 KB |
  | **Totale** | | | **~150 KB su 8 MB di flash** |

- Il firmware occupa qualche centinaio di KB. Lo spazio non è un problema: i limiti si possono alzare.
- Un brano **punta** a un preset: brani diversi possono usare lo stesso preset. Salvare dal pedale modifica il preset, quindi tutti i brani che lo usano.
- La scena serve a cambiare effetti dentro la stessa canzone (per esempio da strofa ad assolo) senza cambiare preset.

## 6. Comunicazione con l'app
- **USB MIDI class-compliant**: SysEx per lettura e scrittura di preset e setlist, CC/PC standard per il controllo esterno.
- App **Flutter desktop** (macOS/Windows): editor della catena con drag & drop, editor dei parametri, setlist, backup e ripristino, aggiornamento firmware.

## 7. Roadmap

| Fase | Contenuto | Durata |
|---|---|---|
| 0 | Breadboard: Seed3 + stadio d'ingresso (fig. 3.4) + display + encoder + footswitch | 1–2 sett. |
| 1 | Bring-up: passthrough audio pulito, display su SPI con DMA, input con debounce, misura del rumore | 2 sett. |
| 2 | Motore DSP: interfaccia `Effect`, catena di 8 slot, i 7 effetti (DaisySP dove possibile), smoothing, crossfade, **profiling dei cicli** | 3–4 sett. |
| 3 | Preset e memoria: QSPI, slot A/B, CRC | 1–2 sett. |
| 4 | UI LVGL: LIVE, EDIT, menu slot, SETLIST | 2 sett. |
| 5 | USB MIDI SysEx e app Flutter | 3–4 sett. |
| 6 | Funzioni live: setlist, scene, tap, sicurezze contro i doppi click | 1–2 sett. |
| 7 | PCB (KiCad, il footprint Seed3 è disponibile), contenitore, test di 4 ore | 3–4 sett. |
| 8 | Beta in sala prove, poi su una data vera | – |

Le fasi 2 e 5 possono procedere in parallelo una volta definito il protocollo.
