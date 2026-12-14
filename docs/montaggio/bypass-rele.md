# Bypass a relè (true bypass)

> **PCB rev A:** i relè sono due. **K1** gestisce IN → OUT L e scollega il buffer. **K2**, identico, porta il segnale pulito anche su OUT R. Le bobine sono pilotate dallo stesso transistor, ognuna con le sue 2 × 100 Ω e il suo diodo. Lo schema qui sotto descrive il singolo relè della versione su millefori.

**Obiettivo:** con il pedale acceso, quando non ci sono effetti attivi (o quando premi il bypass), il segnale va **direttamente dal jack IN al jack OUT**. Non passa da buffer, convertitori o DSP.
Effetto collaterale utile: anche **da spento** il pedale è in bypass. Se il pedale si guasta durante una data, il suono passa comunque.

## Componenti
| Rif. | Componente | Note |
|---|---|---|
| K1 | Relè di segnale **DPDT, bobina 9 V**, tipo Omron G5V-2-H1-DC9 / Fujitsu RY-9W-K | es. [ProTechTrader 9VDC DPDT](https://www.amazon.it/Protechtrader-non-latching-non-polarized-elettronico-sensibilit%C3%A0/dp/B01JD35LXU) (bobina 405 Ω, circa 21 mA). In alternativa [HK19F-DC9V-SHG](https://www.amazon.it/DC5V-SHG-HK19F-DC12V-SHG-HK19F-DC24V-SHG-Bobina-Potenza/dp/B0D4KS9G1S) |
| Q1 | Transistor NPN piccolo: 2N3904, BC547 o BC337 | |
| D2 | Diodo **1N4148** | [Chanzon 100 pz](https://www.amazon.it/Chanzon-1N4148-commutazione-velocit%C3%A0-confezione/dp/B079KJ91JZ). Protegge Q1 dal picco di tensione della bobina |
| R20 | 1 kΩ | resistenza di base |
| R21 | 100 kΩ | pull-down di base: durante l'avvio il relè resta a riposo, quindi in bypass |

Montaggio: su un pezzetto di millefori (es. 3×7 cm dal kit) vicino ai jack. La piedinatura cambia da modello a modello: segui lo **schemino stampato sul relè** o il suo datasheet, e verifica i contatti con il tester in modalità continuità.

## Schema
```
                      RELÈ K1 (disegnato a riposo = BYPASS)

 Jack IN (punta) ──┬──────────── COM2 ──○ NC2   (libero)
                   │                   └─● NO2 ──────────► pad IN   (basetta audio, buffer)
                   │
                   └──────────── NC1 ●─┐
 pad OUT (basetta audio) ──────── NO1 ○─┴── COM1 ─────────► Jack OUT (punta)

 ● = contatto chiuso a riposo      ○ = aperto a riposo

 Masse dei jack: rimangono collegate a IN_GND / OUT_GND come prima.

 Pilotaggio bobina:
   VIN (+8.7 V, pad VIN) ──┬───────────── bobina K1 (+)
                           │                    │
                         D2 1N4148 (catodo verso VIN)
                           │                    │
                           └───────────── bobina K1 (−) ── collettore Q1
   Daisy pin 7 (D6) ── R20 1k ──┬── base Q1
                                R21 100k
                                │
                              DGND ──────────────────────── emettitore Q1
```

| Stato | Bobina | Percorso del segnale |
|---|---|---|
| **Bypass** (riposo, anche da spento) | spenta | IN → NC1 → COM1 → OUT. Il buffer è scollegato dalla chitarra (NO2 aperto), quindi il segnale non viene toccato |
| **Effetti attivi** | alimentata (D6 alto) | IN → COM2 → NO2 → buffer → Daisy → pad OUT → NO1 → COM1 → OUT |

Il secondo contatto (polo 2) stacca il buffer dalla chitarra in bypass. Così anche il carico di 1 MΩ dello stadio d'ingresso sparisce.

## Logica firmware
- **Bypass automatico:** se nel preset corrente tutti gli slot sono OFF, il relè va a riposo e il segnale passa diretto. Appena accendi un effetto, il relè si attiva.
- **Bypass manuale:** pressione lunga sul footswitch.
- **Anti-click:**
  - per attivare l'effetto: uscita DSP muta → relè ON → attesa di 10 ms (il relè impiega circa 5 ms a commutare) → fade-in di 15 ms;
  - per andare in bypass: fade-out di 15 ms → relè OFF.
- **Code di delay e riverbero:** opzione per preset "code in bypass".
  - Con l'opzione attiva, al bypass il relè resta attivo per qualche secondo, il DSP smette di mandare il segnale pulito negli effetti e lascia esaurire le code. Quando l'uscita è sotto −60 dB (o dopo al massimo 5 s), il relè passa al bypass.
  - Senza l'opzione, le code si tagliano subito.
- All'accensione il relè resta a riposo (bypass) finché il firmware non è partito, grazie a R21.

## Collegamenti aggiuntivi alla basetta digitale
| Da | A |
|---|---|
| Daisy pin 7 (D6) | R20 (base Q1) |
| DGND (Daisy pin 40) | emettitore Q1, R21 |
| pad VIN (basetta audio) | bobina K1 (+), catodo D2 |
