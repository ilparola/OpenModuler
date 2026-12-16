// Setlist di prova: copia di simulator/setlist.js, finché i preset non arrivano dall'app e dalla flash.
#pragma once
#include <cstring>
#include <initializer_list>
#include "model.h"

namespace om::ui
{
struct ParamSet
{
    const char* k;
    float       v;
};

// S(id, on, {chiave: valore}) di setlist.js. id = identificativo del modulo ("DLY", "REV", ...)
inline Slot S(const char* id, bool on = true, std::initializer_list<ParamSet> ps = {})
{
    const FxId f = FxById(id);
    if(f == kNoFx)
        return Slot();  // modulo non presente nel firmware: slot vuoto
    Slot s = NewSlot(f);
    s.on   = on;
    for(const ParamSet& q : ps)
        for(int i = 0; i < Info(f).np; i++)
            if(strcmp(Info(f).params[i].k, q.k) == 0)
                s.p[i] = q.v;
    return s;
}

inline Song MakeSong(const char* title, uint16_t bpm, std::initializer_list<Slot> slots)
{
    Song sg{};
    strncpy(sg.title, title, kTitleMax);
    sg.bpm = bpm;
    int  i = 0;
    for(const Slot& s : slots)
        if(i < kSlots)
            sg.slots[i++] = s;
    return sg;
}

constexpr int kDemoCount = 20;

// riempie out[0..kDemoCount-1]
inline void LoadDemoSetlist(Song* out)
{
    int n    = 0;
    out[n++] = MakeSong("Luce lenta", 72, {S("CHO", true, {{"rate", 0.6f}}), S("DLY", true, {{"time", 625}, {"mix", 22}}), S("REV", true, {{"decay", 3.2f}})});
    out[n++] = MakeSong("Ferro e vento", 128, {S("TRM", true, {{"rate", 8.5f}, {"shape", 2}}), S("DLY", false, {{"time", 352}}), S("REV", true, {{"mix", 15}})});
    out[n++] = MakeSong("Notte blu", 96, {S("PHA"), S("DLY", true, {{"time", 470}, {"fb", 45}}), S("DLY", false, {{"time", 156}, {"mix", 18}}), S("REV")});
    out[n++] = MakeSong("Sotto zero", 140, {S("OCT", true, {{"sub", 80}, {"dry", 60}}), S("CHO", false)});
    out[n++] = MakeSong("Il porto", 84, {S("VIB", true, {{"rate", 4.2f}}), S("REV", true, {{"decay", 5.5f}, {"mix", 30}})});
    out[n++] = MakeSong("Corrente alternata", 116, {S("TRM", false), S("DLY", false), S("REV", false)});
    out[n++] = MakeSong("Polvere", 90, {S("CHO", true, {{"depth", 70}}), S("PHA", false), S("DLY", true, {{"time", 500}}), S("REV")});
    out[n++] = MakeSong("Finale", 120, {S("OCT", false), S("DLY", true, {{"time", 375}, {"fb", 60}, {"mix", 35}}), S("REV", true, {{"decay", 6}})});
    out[n++] = MakeSong("Vetro", 100, {S("CHO"), S("REV")});
    out[n++] = MakeSong("Strade bianche", 132, {S("TRM", true, {{"rate", 6}}), S("DLY", true, {{"time", 455}})});
    out[n++] = MakeSong("Marea", 76, {S("VIB"), S("DLY", true, {{"time", 790}, {"fb", 50}}), S("REV", true, {{"decay", 7}})});
    out[n++] = MakeSong("Cemento", 150, {S("OCT", true, {{"sub", 90}})});
    out[n++] = MakeSong("Aprile", 88, {S("PHA", true, {{"rate", 0.3f}}), S("REV")});
    out[n++] = MakeSong("Fuoco lento", 64, {S("TRM", true, {{"rate", 3}}), S("REV", true, {{"mix", 30}})});
    out[n++] = MakeSong("Radio notturna", 110, {S("CHO"), S("DLY", true, {{"time", 545}}), S("REV")});
    out[n++] = MakeSong("Senza nome", 124, {S("DLY", true, {{"time", 242}, {"mix", 30}})});
    out[n++] = MakeSong("Il ritorno della luce sul mare", 80, {S("VIB"), S("CHO", false), S("DLY", true, {{"time", 750}}), S("REV", true, {{"decay", 8}})});
    out[n++] = MakeSong("Elettrico", 138, {S("PHA"), S("OCT", false), S("DLY", false)});
    out[n++] = MakeSong("Ninna nanna", 60, {S("TRM", true, {{"rate", 2}}), S("REV", true, {{"decay", 9}, {"mix", 40}})});
    out[n++] = MakeSong("Chiusura", 120, {S("DLY", true, {{"time", 500}, {"fb", 70}, {"mix", 40}}), S("REV")});
}

// setlist di prova completa: è quella del pedale finché l'app non ne carica un'altra
inline void LoadDemoSetlist(Setlist& sl)
{
    memset(&sl, 0, sizeof(sl));  // niente copia temporanea da 25 KB: lo stack è piccolo
    strncpy(sl.name, "TOUR 2026", kNameMax);
    sl.count = kDemoCount;
    LoadDemoSetlist(sl.songs);
}
}  // namespace om::ui
