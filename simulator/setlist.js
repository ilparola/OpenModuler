/* Setlist di esempio per il simulatore. Sul pedale arriva dall'app Flutter (USB MIDI SysEx). */
(function (root) {
  const S = (t, on = true, p = {}) => { const s = root.OMUI.newSlot(t); s.on = on; Object.assign(s.p, p); return s; };
  const slots = (...xs) => { const a = new Array(8).fill(null); xs.forEach((x, i) => { a[i] = x; }); return a; };
  root.OM_SETLIST = {
    name: "TOUR 2026",
    songs: [
      { title: "Luce lenta", bpm: 72, slots: slots(S("CHO", true, { rate: 0.6 }), S("DLY", true, { time: 625, mix: 22 }), S("REV", true, { decay: 3.2 })) },
      { title: "Ferro e vento", bpm: 128, slots: slots(S("TRM", true, { rate: 8.5, shape: 2 }), S("DLY", false, { time: 352 }), S("REV", true, { mix: 15 })) },
      { title: "Notte blu", bpm: 96, slots: slots(S("PHA", true), S("DLY", true, { time: 470, fb: 45 }), S("DLY", false, { time: 156, mix: 18 }), S("REV", true)) },
      { title: "Sotto zero", bpm: 140, slots: slots(S("OCT", true, { sub: 80, dry: 60 }), S("CHO", false)) },
      { title: "Il porto", bpm: 84, slots: slots(S("VIB", true, { rate: 4.2 }), S("REV", true, { decay: 5.5, mix: 30 })) },
      { title: "Corrente alternata", bpm: 116, slots: slots(S("TRM", false), S("DLY", false), S("REV", false)) },
      { title: "Polvere", bpm: 90, slots: slots(S("CHO", true, { depth: 70 }), S("PHA", false), S("DLY", true, { time: 500 }), S("REV", true)) },
      { title: "Finale", bpm: 120, slots: slots(S("OCT", false), S("DLY", true, { time: 375, fb: 60, mix: 35 }), S("REV", true, { decay: 6 })) },
      { title: "Vetro", bpm: 100, slots: slots(S("CHO"), S("REV")) },
      { title: "Strade bianche", bpm: 132, slots: slots(S("TRM", true, { rate: 6 }), S("DLY", true, { time: 455 })) },
      { title: "Marea", bpm: 76, slots: slots(S("VIB"), S("DLY", true, { time: 790, fb: 50 }), S("REV", true, { decay: 7 })) },
      { title: "Cemento", bpm: 150, slots: slots(S("OCT", true, { sub: 90 })) },
      { title: "Aprile", bpm: 88, slots: slots(S("PHA", true, { rate: 0.3 }), S("REV")) },
      { title: "Fuoco lento", bpm: 64, slots: slots(S("TRM", true, { rate: 3 }), S("REV", true, { mix: 30 })) },
      { title: "Radio notturna", bpm: 110, slots: slots(S("CHO"), S("DLY", true, { time: 545 }), S("REV")) },
      { title: "Senza nome", bpm: 124, slots: slots(S("DLY", true, { time: 242, mix: 30 })) },
      { title: "Il ritorno della luce sul mare", bpm: 80, slots: slots(S("VIB"), S("CHO", false), S("DLY", true, { time: 750 }), S("REV", true, { decay: 8 })) },
      { title: "Elettrico", bpm: 138, slots: slots(S("PHA"), S("OCT", false), S("DLY", false)) },
      { title: "Ninna nanna", bpm: 60, slots: slots(S("TRM", true, { rate: 2 }), S("REV", true, { decay: 9, mix: 40 })) },
      { title: "Chiusura", bpm: 120, slots: slots(S("DLY", true, { time: 500, fb: 70, mix: 40 }), S("REV")) },
    ],
  };
})(window);
