// Decodifica in quadratura dell'encoder (EC11 / modulo KY-040), resistente ai rimbalzi.
//
// A riposo, su ogni scatto, CLK e DT sono entrambi alti (11). Uno scatto è un giro completo:
//   orario:     11 -> 10 -> 00 -> 01 -> 11   (CLK scende per primo)
//   antiorario: 11 -> 01 -> 00 -> 10 -> 11
// Ogni transizione valida conta +1 o -1; i rimbalzi avanti-indietro si annullano da soli,
// i salti non validi (entrambi i bit cambiano insieme) si ignorano e non chiudono lo scatto. Il passo si emette solo
// al ritorno a riposo (11): così ogni scatto vale al massimo un passo.
#pragma once
#include <cstdint>

namespace om
{
class QuadDecoder
{
  public:
    // a = CLK, b = DT (true = alto). Da chiamare a ogni lettura (1 kHz va bene).
    // Restituisce +1 (orario), -1 (antiorario) o 0.
    int Update(bool a, bool b)
    {
        const uint8_t s = uint8_t((a ? 2 : 0) | (b ? 1 : 0));
        if(s == state_)
            return 0;
        // tabella [vecchio][nuovo]: +1 = verso orario, -1 = antiorario, 0 = non valido
        static constexpr int8_t kStep[4][4] = {
            // nuovo: 00  01  10  11
            {0, +1, -1, 0},  // da 00
            {-1, 0, 0, +1},  // da 01
            {+1, 0, 0, -1},  // da 10
            {0, -1, +1, 0},  // da 11
        };
        const int8_t step = kStep[state_][s];
        acc_ += step;
        state_ = s;
        // si emette solo arrivando a riposo con una transizione valida: un salto 00 -> 11
        // in meno di 1 ms è un rimbalzo, non la fine dello scatto
        if(s != 3 || step == 0)
            return 0;
        // a riposo: basta mezzo giro coerente per contare lo scatto
        const int out = acc_ >= 2 ? 1 : (acc_ <= -2 ? -1 : 0);
        acc_          = 0;
        return out;
    }

  private:
    uint8_t state_ = 3;
    int     acc_   = 0;
};
}  // namespace om
