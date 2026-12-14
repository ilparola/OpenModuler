# Scrivere un modulo effetto per OpenModuler

Ogni effetto del pedale è un **modulo**: un file C++ in `src/fx/modules/`. La UI (LISTA, EFFETTO, MANOPOLA), i preset e la catena audio non conoscono i singoli effetti: li leggono dal **registro**. Per aggiungere un effetto non si tocca nient'altro.

## In due passi

1. Crea `src/fx/modules/boost.cpp` (esempio completo qui sotto).
2. Aggiungi una riga in `src/fx/modules/modules.def`:
   ```
   OM_MODULE(Boost)
   ```

Il `Makefile` compila da solo tutti i file in `src/fx/modules/`. L'ordine di `modules.def` è l'ordine della LISTA sul pedale.

## Esempio completo

```cpp
// BOOST: guadagno pulito con un filtro di tono.
#include <cmath>
#include "fx/module.h"

namespace om::fx::modules
{
namespace
{
constexpr Param kParams[] = {
    // chiave, NOME, unità, min, max, passo, default, decimali, opzioni, numero opzioni
    {"gain", "GAIN", "dB", 0, 20, 0.5f, 6, 1, nullptr, 0},
    {"tone", "TONE", "%", 0, 100, 1, 50, 0, nullptr, 0},
};

class Boost : public Module
{
  public:
    void Init(float sr, Memory&) override { sr_ = sr; }

    void SetParams(const float* p) override
    {
        gain_ = powf(10.f, p[0] / 20.f);
        k_    = OnePoleCoeff(1000.f * powf(10.f, p[1] / 100.f), sr_);
    }

    void Process(float* l, float* r, size_t n) override
    {
        for(size_t i = 0; i < n; i++)
        {
            l[i] = lp_l_.Process(l[i], k_) * gain_;
            r[i] = lp_r_.Process(r[i], k_) * gain_;
        }
    }

  private:
    OnePole lp_l_, lp_r_;
    float   sr_ = 48000.f, gain_ = 1.f, k_ = 1.f;
};
}  // namespace

// id (3 lettere, stabile: finisce nei preset), NOME, sigla dell'icona, colore, % CPU stimata
extern const ModuleInfo kInfo_Boost = Describe<Boost>("BST", "BOOST", "BST", 0xE04040, 1, kParams);
}  // namespace om::fx::modules
```

## Le regole

| | Dove gira | Cosa si può fare |
|---|---|---|
| `Init(sr, mem)` | loop principale, fuori dall'audio | chiedere memoria a `mem`, preparare tabelle, azzerare |
| `SetParams(p)` | interrupt audio, a inizio blocco, solo quando un parametro cambia | convertire i parametri (anche con `powf`, `expf`) |
| `Process(l, r, n)` | interrupt audio, ogni millisecondo (n = 48 campioni) | solo calcolo: niente allocazioni, attese, `printf` |

- **Stereo e sul posto.** `l[]` e `r[]` entrano col segnale (all'inizio della catena sono uguali, la chitarra è mono) e devono uscire processati.
- **Memoria.** L'oggetto modulo sta nella RAM veloce e non può superare **4 KB**: il compilatore si ferma con un messaggio chiaro se li superi. Linee di ritardo e buffer grandi vanno chiesti a `mem.Alloc()` o `DelayBuf::Init(mem, campioni)`: stanno nella SDRAM, fino a **1 MB per istanza**. Se `mem` finisce, la catena lascia lo slot muto invece di bloccarsi.
- **Parametri.** Al massimo 6. `p[i]` arriva già nei limiti `min`..`max`. Per un parametro a scelta (es. una forma d'onda) usa `opts` e `nopts`: il valore è l'indice dell'opzione.
- **Niente click.** Quando un parametro cambia di colpo (volume, mix, tempo), smussalo per qualche millisecondo con `OnePole`. L'accensione, lo spegnimento e i cambi di preset li smussa già la catena.
- **CPU.** Il valore `cost` (in % della CPU) serve alla LISTA per non far superare il 100 % al preset. Misuralo: il log USB stampa ogni 5 secondi il costo vero di ogni slot (`FX: 1.DLY 1.2% 2.REV 6.8% ...`).

## Strumenti già pronti (`fx/module.h`)

- `DelayBuf`: linea di ritardo con lettura intera, lineare e cubica di Hermite.
- `OnePole` e `OnePoleCoeff(fc, sr)`: filtro a un polo, anche per smussare i parametri.
- `Lfo`: oscillatore sinusoidale economico, `Lfo::SinTurn(t)` = sin(2πt).
- `Clamp(v, a, b)`.

## Provare un modulo sul Mac

```bash
make test-fx
```

Il test fa girare **ogni modulo registrato** con i parametri di default, al massimo e cambiati a caso a ogni blocco. Controlla che non escano NaN e che il segnale non esploda, e stampa quanto costa. Per un comportamento specifico (es. "l'eco arriva dopo 500 ms") aggiungi una funzione in `test/test_fx.cpp`, sul modello di quelle esistenti.

## Licenza

Il firmware è open source. Un modulo che proponi al progetto deve avere una licenza compatibile e non deve copiare codice altrui senza permesso. Se ti ispiri a un algoritmo pubblicato, citalo in testa al file, come fa `reverb.cpp` con Dattorro.
