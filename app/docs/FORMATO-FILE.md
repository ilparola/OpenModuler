# File di setlist `.omset` — versione 1

Testo JSON in UTF-8, leggibile e modificabile a mano. L'app lo scrive con indentazione a 2 spazi e i parametri nell'ordine del catalogo, così i file si confrontano bene con `diff` o git.

```json
{
  "formato": "openmoduler-setlist",
  "versione": 1,
  "nome": "TOUR 2026",
  "brani": [
    {
      "titolo": "Luce lenta",
      "bpm": 72,
      "slot": [
        { "effetto": "CHO", "on": true,  "parametri": { "rate": 0.6, "depth": 50, "mix": 50 } },
        { "effetto": "DLY", "on": true,  "parametri": { "time": 625, "fb": 35, "mix": 22, "tone": 60 } },
        { "effetto": "REV", "on": false, "parametri": { "decay": 3.2, "pre": 20, "tone": 55, "mix": 20 } },
        null, null, null, null, null
      ]
    }
  ]
}
```

| Campo | Contenuto |
|---|---|
| `formato` | sempre `"openmoduler-setlist"` (obbligatorio) |
| `versione` | `1`. Un'app più vecchia rifiuta un file con versione più alta |
| `nome` | nome della setlist, massimo 24 caratteri |
| `brani` | elenco ordinato, massimo 99 |
| `titolo` | massimo 32 caratteri |
| `bpm` | intero, 20…300 |
| `slot` | 8 elementi (se meno, i mancanti sono vuoti); `null` = slot vuoto |
| `effetto` | **id stabile a 3 caratteri** del modulo (`ModuleInfo::id` nel firmware) |
| `on` | `true`/`false` |
| `parametri` | chiave del parametro (`Param::k`) → valore. Per i parametri a scelta il valore è l'indice dell'opzione (`"shape": 2` = SQUARE) |

## Regole di lettura
- Parametro mancante → valore di default del catalogo. Parametro in più → scartato.
- Valore fuori limiti o fuori passo → portato nei limiti e sul passo (come l'encoder del pedale).
- **Effetto che il catalogo non conosce** (modulo di un altro firmware): lo slot resta com'è e viene riscritto identico al salvataggio. L'app lo mostra con "?" e lo segnala; non si può inviare al pedale finché non si svuota lo slot o si usa un firmware che ha quel modulo.
- Titoli più lunghi del massimo vengono troncati.

## Il catalogo (`assets/catalog.json`)
Generato da `tool/gen_catalog.dart` dai sorgenti del firmware; stessi campi di `ModuleInfo` e `Param`:
```json
{ "formato": "openmoduler-catalogo", "formato_versione": 1, "cpu_base": 10, "cpu_max": 100, "slot": 8,
  "moduli": [ { "id": "PHA", "name": "PHASER", "abbr": "PHA", "color": "#FF8A1F", "cost": 3,
               "params": [ { "key": "stages", "name": "STAGES", "unit": "", "min": 0, "max": 3,
                             "step": 1, "def": 1, "dec": 0, "options": ["4", "6", "8", "12"] } ] } ] }
```
