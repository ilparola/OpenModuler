// OpenModuler — interfaccia dei MODULI EFFETTO.
//
// Ogni effetto è un modulo: una classe che deriva da om::fx::Module più una descrizione
// (ModuleInfo) con nome, colore, costo e parametri. La UI, i preset e la catena audio
// conoscono gli effetti SOLO attraverso il registro (registry.h): per aggiungere un effetto
// basta un file in src/fx/modules/ e una riga in src/fx/modules/modules.def.
// Guida completa: firmware/docs/MODULI.md
//
// Regole per chi scrive un modulo:
//   - Init() gira FUORI dall'audio: qui si chiede la memoria (Memory) e si azzera lo stato.
//   - SetParams() e Process() girano DENTRO l'interrupt audio: niente allocazioni, niente attese,
//     niente printf. SetParams() arriva a inizio blocco, solo quando un parametro cambia.
//   - Process() lavora in stereo e sul posto (in-place): l[] e r[] entrano e devono uscire.
//   - I buffer grandi (linee di ritardo) si chiedono a Memory: stanno nella SDRAM da 64 MB.
//     L'oggetto modulo invece sta nella RAM veloce e non può superare kModuleMaxBytes.
#pragma once
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <new>

namespace om::fx
{
constexpr int    kMaxParams      = 6;            // parametri per modulo (voci nella schermata EFFETTO)
constexpr size_t kModuleMaxBytes = 4096;         // oggetto modulo (RAM veloce)
constexpr size_t kModuleMemBytes = 1024 * 1024;  // memoria grande per istanza (SDRAM)

// Un parametro come appare sul display (FX[...].params in simulator/ui.js).
struct Param
{
    const char*        k;      // chiave (preset, app)
    const char*        n;      // nome sul display, MAIUSCOLO
    const char*        u;      // unità ("" se nessuna)
    float              min, max, step, def;
    uint8_t            dec;    // decimali mostrati
    const char* const* opts;   // parametro a scelta (es. SHAPE): il valore è l'indice
    uint8_t            nopts;
};

// Memoria grande di un'istanza: blocchi allineati presi in sequenza da un'area fissa.
class Memory
{
  public:
    Memory() = default;
    Memory(void* base, size_t cap) : base_(static_cast<uint8_t*>(base)), cap_(cap) {}

    // nullptr se non c'è spazio (il modulo deve controllarlo e restare muto)
    void* Alloc(size_t bytes)
    {
        const size_t at = (used_ + 31) & ~size_t(31);
        if(!base_ || at + bytes > cap_)
        {
            failed_ = true;
            return nullptr;
        }
        used_ = at + bytes;
        memset(base_ + at, 0, bytes);
        return base_ + at;
    }
    float* AllocFloats(size_t n) { return static_cast<float*>(Alloc(n * sizeof(float))); }
    size_t Used() const { return used_; }
    bool   Failed() const { return failed_; }

  private:
    uint8_t* base_   = nullptr;
    size_t   cap_    = 0;
    size_t   used_   = 0;
    bool     failed_ = false;
};

class Module
{
  public:
    virtual ~Module() = default;
    virtual void Init(float sample_rate, Memory& mem)  = 0;
    virtual void SetParams(const float* p)             = 0;  // p[i] nell'ordine di ModuleInfo::params
    virtual void Process(float* l, float* r, size_t n) = 0;
};

struct ModuleInfo
{
    const char*  id;     // identificativo stabile per i preset, 3 lettere maiuscole (es. "DLY")
    const char*  name;   // nome sul display (es. "DELAY")
    const char*  abbr;   // sigla nell'icona dello slot (di solito = id)
    uint32_t     color;  // 0xRRGGBB
    uint8_t      cost;   // % CPU stimata, per il controllo nella LISTA
    const Param* params;
    uint8_t      np;
    Module* (*create)(void* place);  // costruisce il modulo in place (kModuleMaxBytes)
};

// Descrive un modulo e controlla a compilazione che stia nei limiti.
template <typename M, size_t N>
constexpr ModuleInfo Describe(const char* id, const char* name, const char* abbr, uint32_t color,
                              uint8_t cost, const Param (&params)[N])
{
    static_assert(sizeof(M) <= kModuleMaxBytes,
                  "modulo troppo grande per la RAM veloce: sposta i buffer in Memory::Alloc");
    static_assert(N <= kMaxParams, "troppi parametri (massimo kMaxParams)");
    return {id, name, abbr, color, cost, params, uint8_t(N), [](void* place) -> Module* {
                return new(place) M();
            }};
}

// ---- utilità DSP condivise dai moduli

// Linea di ritardo con lunghezza potenza di 2 (indice con maschera, niente divisioni).
class DelayBuf
{
  public:
    bool Init(Memory& mem, size_t min_len)
    {
        size_t n = 1;
        while(n < min_len + 4)
            n <<= 1;
        buf_  = mem.AllocFloats(n);
        mask_ = buf_ ? n - 1 : 0;
        pos_  = 0;
        return buf_ != nullptr;
    }
    bool  Ok() const { return buf_ != nullptr; }
    void  Write(float x)
    {
        pos_       = (pos_ + 1) & mask_;
        buf_[pos_] = x;
    }
    // campione scritto d scritture fa (d = 0: l'ultimo)
    float Read(size_t d) const { return buf_[(pos_ - d) & mask_]; }
    // ritardo frazionario, interpolazione lineare
    float ReadLinear(float d) const
    {
        const size_t i = size_t(d);
        const float  f = d - float(i);
        return Read(i) + f * (Read(i + 1) - Read(i));
    }
    // ritardo frazionario, interpolazione cubica di Hermite (per vibrato e chorus)
    float ReadHermite(float d) const
    {
        const size_t i  = size_t(d);
        const float  f  = d - float(i);
        const float  xm = Read(i - 1), x0 = Read(i), x1 = Read(i + 1), x2 = Read(i + 2);
        const float  c  = (x1 - xm) * 0.5f;
        const float  v  = x0 - x1;
        const float  w  = c + v;
        const float  a  = w + v + (x2 - x0) * 0.5f;
        const float  b  = w + a;
        return ((a * f - b) * f + c) * f + x0;
    }

  private:
    float* buf_  = nullptr;
    size_t mask_ = 0;
    size_t pos_  = 0;
};

// Filtro a un polo: y += k (x - y). k = 1 - exp(-2π fc / sr).
struct OnePole
{
    float y = 0.f;
    float Process(float x, float k) { return y += k * (x - y); }
};
float OnePoleCoeff(float fc, float sample_rate);

// LFO sinusoidale economico (fase 0..1)
struct Lfo
{
    float phase = 0.f;
    float Next(float inc)  // restituisce -1..1
    {
        phase += inc;
        if(phase >= 1.f)
            phase -= 1.f;
        return SinTurn(phase);
    }
    static float SinTurn(float t);  // sin(2π t), t in 0..1
};

inline float Clamp(float v, float a, float b) { return v < a ? a : (v > b ? b : v); }
}  // namespace om::fx
