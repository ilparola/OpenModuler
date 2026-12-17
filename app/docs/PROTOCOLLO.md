# Protocollo app ↔ pedale (SysEx sulla seriale USB) — versione 1

> **Stato:** implementato. Firmware: `firmware/src/link/link.cpp` (test: `firmware/test/test_link.cpp`).
> App: `lib/protocol/` (test: `test/protocol_test.dart`, e col pedale vero `OM_PEDALE=1 flutter test test/hardware`).
> Il **pedale simulato** (`lib/protocol/fake_pedal.dart`) si comporta come il firmware e serve per provare l'app senza hardware.

## 1. Trasporto
- I messaggi viaggiano sulla **seriale USB (CDC) del Daisy**: la stessa porta del log e di `make flash`, nessun driver su macOS, Linux e Windows (`/dev/cu.usbmodem…`, `/dev/ttyACM0`, `COMn`). La velocità impostata non conta. L'app riconosce il Daisy da VID/PID USB `0483:5740`.
- I messaggi hanno la forma dei **SysEx** MIDI (`F0` … `F7`): così un domani possono passare anche su USB MIDI senza cambiare nulla. Sulla stessa seriale il pedale scrive anche le righe del log (testo, mai `F0`/`F7`): l'app le mostra in "Log del pedale".
- Il comando di testo `OM:DFU` (aggiornamento del firmware) vale solo **fuori** da un SysEx: un titolo "OM:DFU" non riavvia il pedale.
- **Richiesta → risposta.** L'app invia una richiesta e aspetta la risposta con lo stesso numero di sequenza. Timeout dell'app: 2 s.
- Il pedale risponde **sempre** a una richiesta valida (con dati oppure con ACK). Un SysEx non valido (intestazione, checksum, versione) viene **ignorato**: l'app andrà in timeout.
- Lunghezza massima di un SysEx: **512 byte** (buffer del pedale). Dati grezzi per messaggio: al massimo **384 byte**. Tutti i messaggi definiti qui ci stanno (verificato dai test con 8 slot pieni e i moduli attuali).

## 2. Cornice del messaggio
```
F0 7D 4F 4D <ver> <cmd> <seq> <dati...> <chk> F7
```
| Campo | Valore |
|---|---|
| `F0` … `F7` | inizio e fine SysEx |
| `7D` | ID costruttore "non commerciale / sviluppo" della MIDI Association. Se il progetto si diffonde conviene chiedere un ID vero (3 byte `00 xx yy`): cambia solo questo campo |
| `4F 4D` | "OM" |
| `ver` | versione del protocollo: `01` |
| `cmd` | comando (§4), 7 bit |
| `seq` | numero di sequenza 1…127 scelto dall'app; la risposta lo ripete. `0` = messaggio spontaneo del pedale |
| `dati` | contenuto (§3) impacchettato a 7 bit |
| `chk` | XOR di tutti i byte da `ver` all'ultimo byte di `dati`, `& 0x7F` |

**Impacchettamento 8 → 7 bit.** I dati sono byte a 8 bit; dentro un SysEx ogni byte deve stare sotto `0x80`. Ogni gruppo di (al massimo) 7 byte diventa 1 byte con i bit alti + i 7 byte senza bit alto. Il bit *i* del primo byte è il bit 7 del byte *i* del gruppo. L'ultimo gruppo può essere più corto.
```
dati:        81 02 FF            →   05 01 02 7F
             (bit alti: 1,0,1 = 0b101 = 05)
```
Esempio completo, HELLO con `seq` = 1, senza dati:
```
F0 7D 4F 4D 01 01 01 01 F7          (chk = 01 ^ 01 ^ 01 = 01)
```

## 3. Tipi di dati (prima dell'impacchettamento)
| Tipo | Codifica |
|---|---|
| `u8`, `u16` | interi senza segno, **little-endian** |
| `i8` | intero con segno a 8 bit (complemento a due: −4 = `FC`) |
| `f32` | float IEEE-754 a 32 bit, little-endian (come `float` sullo STM32) |
| `str` | 1 byte di lunghezza + caratteri UTF-8 (in pratica ASCII maiuscolo), **massimo 32 byte** |
| `id3` | 3 caratteri ASCII dell'id del modulo (`"DLY"`); `00 00 00` = slot vuoto |

## 4. Comandi
Richieste app → pedale: `0x01`…`0x3F`. Risposta con dati: **comando | 0x40**. Risposta senza dati: **ACK `0x7E`** con un `u8` di esito.

| Cmd | Nome | Dati della richiesta | Risposta |
|---|---|---|---|
| `01` | HELLO | — | `41` INFO |
| `02` | GET_MODULE | `u8` indice (0 … moduli−1) | `42` MODULO |
| `03` | GET_SETLIST | — | `43` SETLIST |
| `04` | GET_SONG | `u8` indice del brano | `44` BRANO |
| `10` | WRITE_BEGIN | SETLIST (nome, numero di brani) | ACK |
| `11` | WRITE_SONG | BRANO | ACK |
| `12` | WRITE_COMMIT | — | ACK (dopo la scrittura in flash) |
| `13` | WRITE_ABORT | — | ACK |
| `14` | PUT_SONG | BRANO (sostituisce un brano esistente e lo salva) | ACK |
| `15` | SET_PARAM | `u8` brano (deve essere quello attuale), `u8` slot, `u8` parametro, `f32` valore | ACK |
| `16` | SELECT_SONG | `u8` brano | ACK |
| `17` | LIVE_SONG | BRANO (copia di lavoro del brano, non salvata; seleziona il brano se serve) | ACK |
| `18` | GET_LIVE | — | `58` BRANO (copia di lavoro del brano attuale) |
| `19` | SET_MASTER | `i8` volume generale in dB (il pedale lo limita ai valori di INFO) | ACK |
| `60` | STATO | *(spontaneo, `seq` = 0, dal pedale)* | — |

### INFO (`41`)
```
u8  versione del protocollo (1)
str versione del firmware ("0.5")
u8  slot per preset (8)
u8  brani massimi per setlist (99)
u8  CPU base in % (10)
u8  CPU massima in % (100)
u8  numero di moduli effetto
u8  numero di brani nella setlist attuale
i8  volume generale minimo in dB (−30)   ┐ dal firmware 0.5.1; se mancano,
i8  volume generale massimo in dB (+12)  ┘ il volume non si regola dall'app
```

### MODULO (`42`) — il catalogo
Il pedale descrive i propri moduli **esattamente** come `ModuleInfo` e `Param` di `firmware/src/fx/module.h`. Così un modulo scritto da altri compare nell'app senza aggiornarla.
```
u8  indice
id3 id               ("DLY")
str nome             ("DELAY")
str sigla            ("DLY")
u8 u8 u8  colore R G B
u8  costo CPU in %
u8  numero di parametri (≤ 6)
per ogni parametro:
  str chiave   ("time")
  str nome     ("TIME")
  str unità    ("ms", "" se nessuna)
  f32 min, f32 max, f32 passo, f32 default
  u8  decimali mostrati
  u8  numero di opzioni (0 = parametro numerico)
  str × opzioni ("SINE", "TRI", ...): il valore del parametro è l'indice
```
L'app legge il catalogo con HELLO + GET_MODULE per ogni indice, a ogni connessione. I float vengono arrotondati a 7 cifre significative (0,05 in `f32` è 0,0500000007).

### SETLIST (`43`, e dati di WRITE_BEGIN)
```
str nome della setlist
u8  numero di brani
u8  brano attuale sul pedale (in WRITE_BEGIN: 0, ignorato)
```

### BRANO (`44`, `58`, WRITE_SONG, PUT_SONG, LIVE_SONG)
```
u8  indice del brano
str titolo            (≤ 32 byte)
u16 BPM
u8  numero di slot    (= slot di INFO, 8)
per ogni slot:
  id3 modulo          (00 00 00 = vuoto)
  u8  flag            (bit 0 = ON)
  u8  numero di valori (= parametri del modulo; 0 se vuoto)
  f32 × valori        nell'ORDINE dei parametri del modulo nel catalogo del pedale
```
I valori viaggiano per posizione, non per chiave: l'app li riordina con il catalogo letto dal pedale. Il pedale porta comunque ogni valore nei limiti `min`…`max` (come fa già `SetParams`).

### STATO (`60`, spontaneo)
Il pedale lo invia quando cambia qualcosa (brano, bypass, scena, modifiche), al massimo ogni 30 ms e solo dopo il primo HELLO; subito dopo HELLO ne manda uno. Così l'app segue il palco.
```
u8 brano attuale
u8 flag      (bit 0 = bypass, bit 1 = modifiche non salvate)
u8 scena     (0 = A … 3 = D)
u8 modifiche contatore 0…255 delle modifiche fatte SUL PEDALE (encoder, ON/OFF, LISTA, SALVA):
             se cambia, l'app rilegge la copia di lavoro con GET_LIVE
i8 volume    volume generale in dB (encoder in LIVE o SET_MASTER)
```
I byte in fondo a INFO e STATO si aggiungono senza cambiare versione: chi legge ignora quelli che non conosce e tratta come assenti quelli che mancano.
Se nel frattempo lo stato torna uguale all'ultimo inviato, non arriva nulla.

### ACK (`7E`) — esiti
| Codice | Significato |
|---|---|
| 0 | OK |
| 1 | messaggio non valido (troppo corto, numero di slot o di valori sbagliato) |
| 2 | indice fuori dai limiti |
| 3 | effetto non presente nel firmware |
| 4 | CPU del preset oltre il limite |
| 5 | WRITE_SONG/COMMIT senza WRITE_BEGIN, o brani mancanti al COMMIT |
| 6 | errore di scrittura in flash |
| 7 | comando sconosciuto (firmware più vecchio dell'app) |
| 8 | numero di brani 0 o oltre il massimo |

## 5. Sequenze
**Connessione**
```
app → HELLO                  pedale → INFO (versione 1? altrimenti l'app si ferma e lo dice)
app → GET_MODULE 0 … n−1     pedale → MODULO × n          (l'app ora usa QUESTO catalogo)
```
**Leggere la setlist:** `GET_SETLIST`, poi `GET_SONG 0 … n−1`.

**Scrivere la setlist (atomica)**
```
app → WRITE_BEGIN (nome, n)     ACK 0
app → WRITE_SONG 0 … n−1        ACK 0 ognuno (il pedale tiene i brani in RAM, la setlist in uso non cambia)
app → WRITE_COMMIT              il pedale controlla che ci siano tutti, scrive in flash (copia A/B + CRC,
                                docs/DESIGN.md §5), poi risponde ACK 0 e ricarica il brano attuale
```
Se un passo fallisce, l'app invia `WRITE_ABORT`. Se la connessione cade a metà, il pedale scarta la scrittura (anche un nuovo WRITE_BEGIN la scarta). La setlist in flash cambia **solo** al COMMIT.

Dopo il COMMIT il pedale resta sul brano attuale, se esiste ancora (altrimenti va al primo).

**Dal vivo** (l'app ha aperto la stessa setlist che c'è sul pedale)
```
scelgo un brano nell'app        → SELECT_SONG
modifico il brano attuale       → LIVE_SONG (si sente subito, il pedale mostra "NON SALVATO";
                                  trascinando uno slider al massimo ogni 30 ms)
dopo 1,2 s senza modifiche      → PUT_SONG (salvato in flash; il pedale toglie "NON SALVATO")
aggiungo/tolgo/sposto brani     → dopo 1,2 s la scrittura atomica di tutta la setlist
footswitch sul pedale           ← STATO (brano cambiato: l'app lo seleziona)
encoder sul pedale              ← STATO (modifiche +1) → GET_LIVE: l'app mostra il nuovo valore
```
`LIVE_SONG` e `SET_PARAM` non salvano: come la MANOPOLA sul pedale, valgono fino al cambio brano. Fa eccezione il titolo e il BPM di LIVE_SONG, che restano in RAM fino al prossimo salvataggio.

## 6. Regole per il firmware
- Rispondere a una richiesta entro 100 ms. Le scritture in flash (COMMIT, PUT_SONG, SALVA sul pedale) durano circa 0,55 s (64 KB, copia A/B + CRC32 in QSPI): restano sotto il timeout di 2 s. Durante la scrittura il loop principale è fermo (display e footswitch), l'audio no.
- Mai bloccare l'audio: i SysEx si leggono e si elaborano nel loop principale, fuori dall'interrupt audio. I nuovi parametri passano alla catena come fa già la UI.
- Rifiutare (ACK 3/4) i brani con moduli assenti o oltre il budget CPU, con lo stesso controllo della LISTA.
- Un preset in flash può contenere un modulo che un firmware più nuovo ha tolto: al caricamento lo slot diventa vuoto (come `demo_setlist.h`).

## 7. Evoluzione
- Un comando nuovo non rompe nulla: il firmware vecchio risponde ACK 7 e l'app lo dice.
- Se cambia il contenuto di un messaggio esistente si alza `ver`. L'app controlla la versione in HELLO.
- Previsti più avanti: preset separati dai brani (un brano punta a un preset, `docs/DESIGN.md` §5), scene, più setlist sul pedale (`GET_SETLIST` con indice), impostazioni del pedale, aggiornamento del firmware dall'app.
