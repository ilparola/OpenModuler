# Basetta DIGITALE — cablaggio

Il Daisy Seed3 va su **due strip femmina da 20 pin**, distanti **6 fori** (15.24 mm, cioè 0.6"). Così si toglie senza dissaldare.
Display, encoder, footswitch e jack sono collegati con fili saldati sui pad della strip, sul lato saldature, accanto al pin indicato.

## Display GC9A01 (strip femmina da 8 sulla basetta, o fili diretti)
| Display | Daisy (pin fisico) | Nome |
|---|---|---|
| VCC | 38 | 3V3 Digital |
| GND | 40 | DGND |
| SCL | 9 | D8 · SPI1 SCK |
| SDA | 11 | D10 · SPI1 MOSI |
| DC | 10 | D9 |
| CS | 8 | D7 |
| RST | 3 | D2 |
| BLK (se presente) | 4 | D3 (oppure a 3V3 per tenerlo sempre acceso) |

Fili al display **corti (< 10 cm)** e lontani dalla basetta audio.

## Encoder (EC11, 5 piedini)
| Encoder | Daisy |
|---|---|
| A | 22 (D15) |
| B | 23 (D16) |
| C (comune, piedino centrale del lato a 3) | 40 (DGND) |
| SW (uno dei due piedini del lato a 2) | 24 (D17) |
| SW (l'altro) | 40 (DGND) |

Le resistenze di pull-up sono quelle interne del Daisy, attivate dal firmware. Non servono componenti.

## Footswitch (momentaneo)
| Footswitch | Daisy |
|---|---|
| terminale 1 | 5 (D4) |
| terminale 2 | 40 (DGND) |

## LED di stato (facoltativo)
Daisy pin 35 (D28) → resistenza 1 kΩ → anodo del LED (gamba lunga). Catodo → DGND.

## Collegamenti con la basetta AUDIO
| Basetta audio (pad) | Daisy | Note |
|---|---|---|
| AIN | 16 (Audio In 1) | filo corto, se possibile intrecciato con AGND |
| AOUT | 18 (Audio Out 1) | idem |
| AGND | 20 (AGND) | massa del segnale audio |
| VIN | 39 (VIN) | +9 V dopo il diodo |
| DGND | 40 (DGND) | massa di alimentazione |

## Jack (pannello)
| Jack | Basetta audio |
|---|---|
| IN, punta | pad IN |
| IN, manicotto | pad IN_GND |
| OUT, punta | pad OUT |
| OUT, manicotto | pad OUT_GND |
| DC 9 V, centro (−) | pad DC− |
| DC 9 V, manicotto (+) | pad DC+ |

> Lo standard dei pedali è **centro negativo**. Prima di collegare il Daisy controlla con il multimetro: tra DC+ e DC− devono esserci circa **+9 V**.

## Ordine di prova
1. **Solo Daisy via USB** (senza basetta audio): carica "Blink", poi il test del display e il test di encoder e footswitch.
2. **Basetta audio da sola**, senza Daisy e senza op-amp nello zoccolo. Collega il 9 V e misura:
   - zoccolo pin 8: circa 8.7 V (9 V meno la caduta sul diodo);
   - pad VIN: circa 8.7 V;
   - bus AREF (es. foro (6,2)): circa 4.4 V.
3. Inserisci l'OPA2134 e misura il pin 1: circa 4.4 V.
4. Collega il Daisy e carica il firmware **passthrough**. Prova chitarra → pedale → ToneX.
5. Primo effetto (tremolo) controllato dall'encoder.

> **Bypass:** i jack passano dal relè. Vedi [bypass-rele.md](bypass-rele.md). Il collegamento "Jack → basetta audio" qui sopra vale solo per le prove senza relè.
