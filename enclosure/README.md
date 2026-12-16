# OpenModuler — contenitore stampabile in 3D

Contenitore parametrico in OpenSCAD per il pedale OpenModuler (PCB rev A, Daisy Seed3, display tondo GC9A01 da 1,28", encoder, 2 footswitch, uscita stereo).

**Ingombro esterno:** 112 × 134 × 51 mm (scocca 48 mm + fondo 3 mm), piedini esclusi. Ci sta su qualunque piatto da 220 × 220 mm.

![assemblato](anteprime/assemblato.png)

| | |
|---|---|
| ![retro](anteprime/retro.png) | ![sezione](anteprime/sezione.png) |
| ![interno della scocca](anteprime/scocca_interno.png) | ![esploso da sotto](anteprime/esploso_sotto.png) |

## File

| File | Cosa contiene |
|---|---|
| `openmoduler.scad` | il modello, tutti i parametri in testa al file |
| `anteprime.sh` | rigenera STL e PNG (`sh enclosure/anteprime.sh`) |
| `stl/openmoduler-scocca.stl` | pannello + pareti, già capovolto per la stampa |
| `stl/openmoduler-scritte.stl` | le scritte, da stampare in un secondo colore dentro la scocca |
| `stl/openmoduler-fondo.stl` | fondo con i distanziali della PCB |
| `stl/openmoduler-cornice_display.stl` | anello che blocca il display sotto il pannello |
| `anteprime/*.png` | viste di controllo (assemblato, retro, sezione, esploso, singole parti) |

Per aprire il modello: OpenSCAD (snapshot 2026.10 o successiva), poi apri `openmoduler.scad` e scegli la parte nel Customizer (`parte`). Le viste `assemblato`, `esploso` e `sezione` mostrano anche i componenti "fantasma" (PCB, Daisy, footswitch, jack, display, encoder) per controllare gli ingombri.

## Disposizione

```
                   retro:   9V          USB
            ┌─────────────────────────────────┐
     OUT R ═╡                                 ╞═ IN
     OUT L ═╡                                 │
            │      ( DISPLAY )        [ENC]   │
            │                                 │
            │   (FS1)       ●LED      (FS2)   │
            │   BYPASS             NEXT/PREV  │
            └─────────────────────────────────┘
                     lato del musicista
```

- **Jack come nei pedali classici:** ingresso (IN) sul fianco destro, uscite (OUT L, OUT R) sul fianco sinistro, a 25 mm l'una dall'altra e ad almeno 18 mm dagli angoli. Dietro ci sono la presa 9V e la USB. Le posizioni si cambiano nella lista `fori_jack`.
- **La PCB sta sul fondo, nella metà posteriore**, ruotata di 180° rispetto alla vista di KiCad: il bordo con la USB-C del Daisy è contro la parete posteriore, a 0,3 mm. Così la USB si raggiunge da fuori senza aprire il pedale, per aggiornare il firmware.
- Nella rev A jack, footswitch, encoder, display e LED vanno alla PCB con **fili**, quindi le loro posizioni sul pannello sono libere: le ho scelte per non intralciarsi. Le coordinate sono tutte parametri.
- Le scritte sono **a filo del pannello, in un secondo colore** (intarsio da 0,6 mm). Il testo si cambia con `scritta_fs1`, `scritta_fs2` e `scritta_nome` (vuota = nessun nome). Con `scritte_modo` scegli fra `"intarsio"`, `"incise"` o `"nessuna"`.

## Resistenza al piede

- Pannello da 4 mm.
- Ogni footswitch ha un **anello di rinforzo** sotto il pannello, con 4 nervature verso il bordo anteriore, il fianco, il LED e il pilastro dietro.
- **Tre pilastri** (Ø 12 mm, `pilastro_d`) scendono dal pannello fino al fondo, subito dietro i footswitch, e sono uniti da una trave trasversale. Il carico del piede passa dal pannello ai pilastri, poi al fondo, poi al pavimento, senza far flettere il pannello. I pilastri hanno anche una vite: quando chiudi il fondo, lo tirano contro il pannello. Un piedino di gomma sta sotto il pilastro centrale.
- L'attacco tra pilastro e pannello ha un **raccordo conico** (`pilastro_raccordo`, 3 mm): niente spigolo vivo dove si concentrano gli sforzi. Anche il piede del pilastro è allargato (`pilastro_base`).

### Perché i pilastri si stampano in verticale

Con il pannello sul piatto i pilastri crescono strato su strato. Sotto il piede lavorano **a compressione lungo l'asse**, cioè schiacciano gli strati uno contro l'altro: in questa direzione la stampa FDM è resistente quasi quanto il materiale pieno. Gli strati si staccano solo se tirati o piegati.

I punti da curare sono due:
- **la vite del fondo tira il pilastro**, cioè lo mette a trazione proprio tra gli strati. Stringi le viti M3 a mano, senza forzare: servono solo a tenere il fondo appoggiato, il carico del piede non passa dalle viti;
- **l'attacco al pannello**, dove un colpo laterale piega il pilastro: per questo c'è il raccordo.

Stampare la scocca in un'altra posizione non aiuterebbe: con il pannello in alto servirebbero supporti sotto tutto il pannello, e i pilastri sarebbero comunque verticali.
- Agli angoli ci sono **4 torrette** a tutta altezza, che irrigidiscono le pareti.

Non ho fatto un calcolo agli elementi finiti. Con PETG e i parametri di stampa qui sotto la struttura è largamente sovradimensionata per un pedale, ma la prima stampa va provata a mano, con il peso del corpo, prima di andare sul palco.

## Stampa

| Parte | Orientamento | Supporti |
|---|---|---|
| Scocca | pannello sul piatto (come nell'STL) | **nessuno**: i fori nelle pareti sono "a goccia" e l'apertura USB è un ponte di 13 mm |
| Fondo | piastra sul piatto | nessuno |
| Cornice display | piatta | nessuno |

- **Materiale:** PETG (consigliato), PETG-CF o ASA. Il PLA va bene per una prova, ma in un'auto al sole si deforma.
- **PLA-CF:** è più rigido (il pannello flette meno) ma più fragile, e le fibre riducono l'adesione tra gli strati. Si può usare con queste accortezze:
  - ugello temprato da 0,4 o 0,6 mm;
  - temperatura nella parte alta dell'intervallo indicato dal produttore e ventola al 50–70 %, per far aderire meglio gli strati;
  - filamento asciutto.

  Per un pedale che prende colpi e resta in macchina, il PETG-CF resta la scelta migliore.
- **Pilastri pieni:** nello slicer aggiungi un modificatore (cilindro o box) sui tre pilastri con riempimento al 100 %, oppure alza i perimetri a 6. Così i pilastri diventano pieni.
- Ugello 0,4 mm, strati da 0,2 mm.
- **4 perimetri**: le pareti da 3 mm diventano quasi piene. 5 strati sopra e sotto, riempimento 30–40 % gyroid.
- Il pannello stampato sul piatto prende la finitura del piatto: un piatto PEI testurizzato dà una bella superficie. Le scritte vengono pulite senza supporti.

### Scritte a colori con Bambu Lab P1S + AMS
1. In Bambu Studio importa **insieme** `openmoduler-scocca.stl` e `openmoduler-scritte.stl` (selezionali tutti e due nella stessa finestra di importazione).
2. Alla domanda "caricare come un unico oggetto con più parti?" rispondi **Sì**: le scritte finiscono già al loro posto, dentro le sedi del pannello.
3. Nell'elenco degli oggetti assegna il filamento 1 alla scocca e il filamento 2 alla parte "scritte".
4. Le scritte occupano solo i primi 3 strati (0,6 mm), quindi i cambi di colore sono pochi e il resto della scocca si stampa in un colore solo. Usa una torre di spurgo piccola o "spurga nel riempimento".

Senza AMS l'intarsio non si può fare, perché i due colori stanno sugli stessi strati. In quel caso usa `scritte_modo = "incise"`.
- Tempo indicativo per la scocca: 8–10 ore.

## Viteria e minuteria

Tutto M3, come nel kit: inserti da 4 mm di diametro e viti svasate da 8 e 10 mm. Le viti da 15 mm non servono.

| Q.tà | Cosa | Dove |
|---|---|---|
| 7 | inserti filettati a caldo M3 (Ø esterno ~4 mm, lunghezza 5–6 mm) | torrette e pilastri della scocca |
| 7 | viti M3 svasate da 8 mm (vanno bene anche da 10 mm) | fondo → scocca, negli inserti |
| 3 | viti M3 da 8 mm (non da 10: sono troppo lunghe), che si fanno il filetto nel foro da 2,6 mm | PCB sui distanziali. **H1 sta sotto il Daisy**: va avvitata prima di montare il Daisy |
| 3 | viti M3 svasate da 8 mm, che si fanno il filetto nella plastica | cornice del display (più lunghe bucano il pannello) |
| 5 | piedini adesivi in gomma Ø 10 mm | incavi sotto il fondo |
| — | i dadi in dotazione a footswitch, jack, presa DC ed encoder | |

Senza inserti: metti `inserti_a_caldo = false` e usa viti M3 × 10 autofilettanti (il foro diventa 2,6 mm).

## Montaggio

Schema con le posizioni di inserti e viti: [schema-montaggio.svg](schema-montaggio.svg) (si rigenera con `python3 enclosure/schema_montaggio.py`). Vista esplosa a colori: ottone = inserti, blu = viti del fondo, verde = viti PCB, rosso = viti del display.

| | |
|---|---|
| ![montaggio da sotto](anteprime/montaggio_1.png) | ![montaggio, interno](anteprime/montaggio_2.png) |


1. Inserti a caldo nelle 7 torrette/pilastri, con il saldatore a 220–240 °C.
2. Display: appoggia il modulo nella sede sotto il pannello (vetro verso la finestra, linguetta dei pin verso sinistra), poi metti la cornice e stringi le 3 viti M3 da 8 mm senza forzare.
3. Footswitch, encoder, LED, jack e presa DC sul pannello e sulle pareti, con i loro dadi.
4. PCB sui distanziali del fondo con 3 viti M3 (prima H1, poi il Daisy sulle strip).
5. Cablaggio agli header della PCB (tabella in [hardware/README.md](../hardware/README.md)). Lascia ai fili lo spazio per aprire il fondo "a libro".
6. Chiudi con le 7 viti svasate e metti i piedini.

## Parametri principali

Tutti in testa a `openmoduler.scad`, divisi in gruppi per il Customizer di OpenSCAD.

| Parametro | Valore | Significato |
|---|---|---|
| `int_l`, `int_p`, `int_h` | 106, 128, 44 | dimensioni interne (mm) |
| `parete`, `pannello`, `fondo_s` | 3, 4, 3 | spessori |
| `gioco`, `gioco_foro`, `gioco_fondo` | 0.25, 0.3, 0.3 | tolleranze FDM: aumentale se la tua stampante "stringe" i fori |
| `inserti_a_caldo` | true | inserti M3 oppure vite autofilettante |
| `distanziale_h` | 6 | altezza dei distanziali della PCB |
| `strip_h` | 8.5 | altezza delle strip femmina del Daisy: decide la quota della USB |
| `fs_x`, `fs_y` | [23, 83], 26 | posizione dei footswitch (60 mm tra i centri) |
| `pilastri`, `pilastro_d`, `pilastro_raccordo` | 3 posizioni, 12, 3 | pilastri anti-schiacciamento, diametro e raccordo al pannello |
| `disp_x`, `disp_y`, `enc_x`, `enc_y`, `led_x`, `led_y` | | posizione di display, encoder e LED |
| `disp_mod_d`, `disp_mod_s`, `disp_linguetta`… | 38, 4, true | forma del modulo display |
| `fori_jack` | lista | per ogni jack: parete (sx, dx, retro), posizione, diametro, etichetta |
| `jack_z` | 32 | altezza dei jack dal pavimento interno |
| `goccia` | true | fori orizzontali a goccia (stampa senza supporti) |

Dopo ogni modifica, rigenera STL e anteprime:

```bash
sh enclosure/anteprime.sh
```

Ho verificato con OpenSCAD che, con i valori attuali, scocca, fondo, cornice, PCB, Daisy, display, corpi dei footswitch e dei jack non si compenetrano (intersezioni vuote). Il controllo vale **per gli ingombri stimati**: va rifatto con le misure vere.

## Misure da confermare quando arrivano la PCB e i componenti

Le misure della PCB vengono dal layout della rev A, non incluso nel repository (90 × 60 mm; fori M3 in (14,62; 30), (86; 30), (48; 48); Daisy centrato in X = 14,62, con la USB verso il bordo Y = 60). Le altre sono stime: ogni voce indica il parametro da correggere.

**PCB e Daisy**
1. **Quota della USB-C del Daisy** sopra la PCB: altezza reale delle strip femmina (`strip_h`, 8,5 mm) e lato del Daisy su cui sta la USB (`usb_sopra`). Se la USB non è centrata nell'apertura (13 × 8 mm), correggi questi due valori.
2. **Sporgenza della USB-C** oltre la scheda del Daisy (`usb_sporge`, 1,55 mm dal disegno del datasheet) e posizione del Daisy sulle strip. La faccia della presa deve stare a circa 3 mm dall'interno della parete: prova che il tuo cavo USB-C entri fino in fondo. Se la spina ha una plastica grossa, allarga `usb_foro_l` / `usb_foro_h`.
3. Posizione reale dei 3 fori M3 rispetto al bordo della PCB (dovrebbe essere esatta, ma controlla con il calibro).
4. Altezza dei connettori Dupont sugli header J1–J3 e J10 (lato sinistro della scatola): sopra ci passano i jack d'uscita, con circa 4 mm di margine.

**Componenti sul pannello**
5. **Footswitch**: diametro del filetto (`fs_foro_d`, 12 mm), lunghezza utile del filetto (il pannello è spesso 4 mm, servono i due dadi), diametro e altezza del corpo sotto il pannello (`fs_corpo_d` 18, `fs_corpo_h` 28).
6. **Display GC9A01**: diametro della scheda del modulo (`disp_mod_d`, 38 mm), spessore vetro + PCB (`disp_mod_s`, 4 mm), forma e direzione della linguetta con i pin (`disp_linguetta`, `disp_ling_l`, `disp_ling_p`, `disp_ling_ang`). Controlla anche che sul retro del modulo, nei 2,5 mm del bordo, non ci siano componenti: lì appoggia la cornice. La finestra (Ø 33) è sull'area attiva di 32,4 mm: se il vetro del tuo modulo non è centrato sulla scheda, sposta `disp_x` / `disp_y`.
7. **Encoder EC11**: diametro della boccola (`enc_foro_d`, 7 mm) e sua lunghezza. Il pannello è assottigliato a 2 mm attorno all'encoder (`enc_pannello`). Se il tuo encoder ha il dentino antirotazione, misura la distanza dal centro e attiva `enc_dentino`.
8. **Jack 6,35 mm**: diametro della boccola (`jack_foro_d`, 9,5 mm) e profondità del corpo dentro la scatola (`jack_corpo_p`, 28 mm). Con jack chiusi tipo Switchcraft o Neutrik controlla che non tocchino il display.
9. **Presa DC**: diametro del foro (`dc_foro_d`, 12 mm). Le prese da pannello comuni vanno da 11 a 12 mm.
10. **LED**: 3 mm (`led_d`). Per un LED da 5 mm o con ghiera, cambia il diametro.

**Stampa**
11. Tolleranze della tua stampante: stampa prima un pezzetto di prova con i fori di footswitch, jack ed encoder, e regola `gioco_foro`.
12. Inserti a caldo: diametro del foro consigliato dal produttore (`inserto_d`, 4,0 mm).
