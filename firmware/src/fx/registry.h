// Registro dei moduli effetto: l'elenco sta in modules/modules.def (una riga per modulo).
// L'ordine dell'elenco è l'ordine nella LISTA del pedale. L'indice 0 è "nessun effetto".
#pragma once
#include "module.h"

namespace om::fx
{
int               ModuleCount();               // moduli registrati (senza lo 0)
const ModuleInfo& GetModule(int index);        // 1..ModuleCount(); 0 = vuoto
int               FindModule(const char* id);  // indice dall'id ("DLY"), 0 se non c'è
}  // namespace om::fx
