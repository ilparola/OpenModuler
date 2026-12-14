# Lista acquisti — prototipo su basetta millefori (v2)

**Catena:** chitarra → **OpenModuler** → (overdrive) → ToneX One.
Il Daisy fa già tutto l'audio digitale. L'unico circuito analogico che serve è **un buffer d'ingresso ad alta impedenza**: un op-amp e una ventina di componenti passivi. Senza buffer, il pickup collegato direttamente al Daisy perderebbe gli acuti. L'uscita verso il ToneX è passiva (un condensatore e due resistenze). Il 9 V va al VIN del Daisy, che accetta da 4 a 17 V.

**Servono anche (non in tabella):** Daisy Seed3, display GC9A01, encoder, cavetti, basette, ingresso 9 V, jack mono.

I link sono di Amazon.it e sono stati trovati con una ricerca web. **Prezzi e disponibilità non sono verificati.**

## Da comprare

| # | Cosa | Q.tà | Link | Note |
|---|---|---|---|---|
| 1 | **OPA2134PA** DIP-8 | 1 (+ scorte) | [Reland Sun 5 pz](https://www.amazon.it/Reland-Sun-OPA2134PA-Amplificatori-prestazioni/dp/B09KZLWVP3) | ne serve uno solo, gli altri sono ricambi |
| 2 | Zoccolo DIP-8 | 1 | [Oiyagai 30 pz](https://www.amazon.it/Oiyagai-Adattatore-presa-saldare-passo/dp/B075CJ9TGW) · alt. [Yongse 10 pz](https://www.amazon.it/Socket-Adaptor-Solder-Zoccolo-contatto/dp/B01CEG3XVA) | |
| 3 | Strip femmina 2.54 mm, dritte, **contatti per pin quadrati, alte 8.5 mm**: 1×20 (Daisy) e 1×8 (display) | 2 + 1 | cerca "female pin header 1x20 2.54mm 8.5mm" | **NON a fori tondi (tornite)**: i pin quadrati da 0.64 mm del Daisy di solito non ci entrano. L'altezza 8.5 mm serve per allineare la USB-C al contenitore |
| 4 | Resistenze 1/4 W 1% | vedi sotto | [kit Healeved 73 valori](https://www.amazon.it/Healeved-Fotocamera-Assortimento-Resistenze-Elettronico/dp/B0CQVZBKC1) | i valori necessari ci sono tutti, ma controlla 10 Ω e 3.3 kΩ |
| 5 | Condensatori ceramici | vedi sotto | [AUKENIEN 10 pF–100 nF](https://www.amazon.it/AUKENIEN-Condensateur-Kit/dp/B0B6RGQKDR) | |
| 6 | Condensatore film 33 nF | 1 | [Fasizi kit film](https://www.amazon.it/Fasizi-assortimento-condensatori-poliestere-metallizzati/dp/B09Z2HQ5SQ) | in alternativa va bene un ceramico C0G da 33 nF |
| 7 | Condensatori elettrolitici 10 µF e 100 µF (≥ 16 V) | vedi sotto | [kit 10–470 µF](https://www.amazon.it/condensatore-10uf-470uf-assortimento-condensatori-elettrolitici/dp/B08HMV9KBJ) | |
| 8 | Diodo **1N5817** | 1 | [HUABAN 20 pz](https://www.amazon.it/HUABAN-raddrizzatori-barriera-Schottky-DO-204AL/dp/B08GYHTFQX) | protegge l'op-amp da un alimentatore collegato al contrario |
| 9 | **Footswitch momentaneo SPST** | 1 (+1 di scorta) | [Gebildet 2 pz](https://www.amazon.it/Gebildet-Momentaneo-Interruttore-Normalmente-Pulsante/dp/B0C5QYKFTC) | **momentaneo, NON a scatto** |
| 10 | Filo rigido 22–24 AWG colorato | 1 kit | [6 bobine](https://www.amazon.it/Solido-Filo-Solido-Diversi-Colorate-Wire-Hook/dp/B0BFMSR1YR) | per ponticelli e cablaggi |
| 11 | Cavo USB-C dati | 1 | [UGREEN C–C](https://www.amazon.it/UGREEN-Supporta-Ricarica-Compatible-MacBook/dp/B07PLSDPYN) | per programmare il Daisy |
| 12 | LED 3 mm (stato) | 1 | [kit LED](https://www.amazon.it/assortimento-Componenti-elettronici-Pacchetto-assortiti/dp/B07WFP5D2R) | facoltativo |
| 13 | **Relè DPDT bobina 9 V** (tipo G5V-2-H1-DC9) | 1 | [ProTechTrader 9VDC](https://www.amazon.it/Protechtrader-non-latching-non-polarized-elettronico-sensibilit%C3%A0/dp/B01JD35LXU) · alt. [HK19F-DC9V](https://www.amazon.it/DC5V-SHG-HK19F-DC12V-SHG-HK19F-DC24V-SHG-Bobina-Potenza/dp/B0D4KS9G1S) | true bypass ([bypass-rele.md](montaggio/bypass-rele.md)) |
| 14 | Transistor NPN 2N3904 / BC547 | 1 | negozio di elettronica o kit | pilota la bobina del relè |
| 15 | Diodo 1N4148 | 1 | [Chanzon 100 pz](https://www.amazon.it/Chanzon-1N4148-commutazione-velocit%C3%A0-confezione/dp/B079KJ91JZ) | protezione dalla bobina |

**Non servono più:** MCP6002 (tra l'altro regge al massimo 6 V, quindi a 9 V si sarebbe bruciato), il secondo canale, gli stadi d'uscita attivi, i jack in più.

## Valori esatti (basetta audio)

| Resistenze | Q.tà | Riferimenti |
|---|---|---|
| 10 Ω | 1 | R13 |
| 2.2 MΩ | 1 | R1 (pull-down dell'ingresso) |
| 100 Ω | 3 | R3, R8, R11 |
| 3.3 kΩ | 1 | R4 |
| 4.7 kΩ | 1 | R5 |
| 10 kΩ | 4 | R6, R7, R9, R10 |
| 100 kΩ | 2 | R12, R21 (relè) |
| 1 MΩ | 1 | R2 |
| 1 kΩ | 2 | LED, R20 (relè) |

| Condensatori | Q.tà | Riferimenti |
|---|---|---|
| 100 pF ceramico | 1 | C2 |
| 330 pF ceramico | 1 | C5 |
| 1 nF ceramico | 1 | C3 |
| 33 nF film | 1 | C6 |
| 100 nF ceramico | 3 | C7, C20, CD1 |
| 10 µF elettrolitico | 4 | C1, C4, C8, C10 |
| 100 µF elettrolitico | 3 | C9, C11, C21 |

Se ti mancano solo pochi valori, i kit non sono necessari: bastano i singoli pezzi da un negozio di elettronica. Il kit conviene se prevedi altri progetti.

## Basette
- **Audio:** una 7×9 cm (24×30 fori), usata in orizzontale. Disegno foro per foro: [montaggio/basetta-audio.html](montaggio/basetta-audio.html).
- **Digitale:** una 5×7 cm per il Daisy su strip femmina. Cablaggio: [montaggio/basetta-digitale.md](montaggio/basetta-digitale.md).
