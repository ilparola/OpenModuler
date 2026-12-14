/* OpenModuler — logica UI/UX + disegno delle schermate.
 *
 * Questo file NON tocca il DOM: riceve eventi (encoder, footswitch, tempo) e disegna con gfx.js.
 * È scritto per essere portato 1:1 in C++ sul Daisy:
 *   ui.encRotate(d, now) · ui.encClick(now) (doppio click = ESCI/ANNULLA) · ui.fsDown(now) · ui.fsUp(now) · ui.tick(now) · ui.render(g, now)
 * Tutte le costanti di layout (coordinate, raggi, font, colori) sono qui e vanno copiate identiche.
 */
(function (root) {
  // ------------------------------------------------------------------ costanti UX
  const T = {
    LONG_PRESS_MS: 600,   // FS2 tenuto premuto = PREV
    SONG_OVERLAY_MS: 1500,
    TOAST_MS: 1400,
    DOUBLE_CLICK_MS: 250, // due click entro questo tempo = ESCI / ANNULLA della schermata
    CPU_BASE: 10,         // % di CPU usata da UI, USB, I/O (costi degli effetti misurati sul Daisy)
    CPU_MAX: 100,
  };

  // ------------------------------------------------------------------ colori (tutti rappresentabili bene in RGB565)
  const C = {
    bg: "#000000", fg: "#FFFFFF", dim: "#8A8F98", dark: "#3A3F47", panel: "#16191E",
    bypass: "#FF3B30", ok: "#35D07F", warn: "#FFB020",
  };

  // ------------------------------------------------------------------ effetti
  const FX = {
    DLY: { name: "DELAY", abbr: "DLY", color: "#2F7DF6", cost: 2, params: [
      { k: "time", n: "TIME", u: "ms", min: 20, max: 2000, step: 5, def: 420 },
      { k: "fb", n: "FEEDBACK", u: "%", min: 0, max: 95, step: 1, def: 35 },
      { k: "mix", n: "MIX", u: "%", min: 0, max: 100, step: 1, def: 25 },
      { k: "tone", n: "TONE", u: "%", min: 0, max: 100, step: 1, def: 60 }] },
    REV: { name: "RIVERBERO", abbr: "REV", color: "#9B5CF6", cost: 24, params: [
      { k: "decay", n: "DECAY", u: "s", min: 0.2, max: 10, step: 0.1, def: 2.5 },
      { k: "pre", n: "PRE-DELAY", u: "ms", min: 0, max: 200, step: 1, def: 20 },
      { k: "tone", n: "TONE", u: "%", min: 0, max: 100, step: 1, def: 55 },
      { k: "mix", n: "MIX", u: "%", min: 0, max: 100, step: 1, def: 20 }] },
    CHO: { name: "CHORUS", abbr: "CHO", color: "#19C3D6", cost: 4, params: [
      { k: "rate", n: "RATE", u: "Hz", min: 0.05, max: 5, step: 0.05, def: 0.8 },
      { k: "depth", n: "DEPTH", u: "%", min: 0, max: 100, step: 1, def: 50 },
      { k: "mix", n: "MIX", u: "%", min: 0, max: 100, step: 1, def: 50 }] },
    PHA: { name: "PHASER", abbr: "PHA", color: "#FF8A1F", cost: 3, params: [
      { k: "rate", n: "RATE", u: "Hz", min: 0.05, max: 5, step: 0.05, def: 0.5 },
      { k: "depth", n: "DEPTH", u: "%", min: 0, max: 100, step: 1, def: 70 },
      { k: "fb", n: "FEEDBACK", u: "%", min: 0, max: 90, step: 1, def: 40 },
      { k: "stages", n: "STAGES", opts: ["4", "6", "8", "12"], def: 1 }] },
    TRM: { name: "TREMOLO", abbr: "TRM", color: "#FFD21F", cost: 1, params: [
      { k: "rate", n: "RATE", u: "Hz", min: 0.5, max: 15, step: 0.1, def: 5 },
      { k: "depth", n: "DEPTH", u: "%", min: 0, max: 100, step: 1, def: 60 },
      { k: "shape", n: "SHAPE", opts: ["SINE", "TRI", "SQUARE"], def: 0 }] },
    VIB: { name: "VIBRATO", abbr: "VIB", color: "#FF5FA8", cost: 2, params: [
      { k: "rate", n: "RATE", u: "Hz", min: 0.5, max: 10, step: 0.1, def: 5 },
      { k: "depth", n: "DEPTH", u: "%", min: 0, max: 100, step: 1, def: 40 }] },
    OCT: { name: "OCTAVER", abbr: "OCT", color: "#35D07F", cost: 2, params: [
      { k: "sub", n: "SUB -1", u: "%", min: 0, max: 100, step: 1, def: 60 },
      { k: "up", n: "UP +1", u: "%", min: 0, max: 100, step: 1, def: 0 },
      { k: "dry", n: "DRY", u: "%", min: 0, max: 100, step: 1, def: 70 }] },
  };
  const FX_ORDER = ["DLY", "REV", "CHO", "PHA", "TRM", "VIB", "OCT"];
  const NSLOTS = 8;
  const ESCI = NSLOTS; // indice della voce ESCI nel BANCO

  // ------------------------------------------------------------------ layout (pixel del display)
  const L = {
    ringR: 98,          // raggio su cui stanno le icone degli slot
    slotR: 15,          // raggio icona slot
    slotSelR: 19,       // raggio icona selezionata
    slotA0: -140, slotA1: 140, // arco occupato dagli slot (lascia libero il basso per ESCI)
    exitY: 208, exitW: 56, exitH: 24,
    knobR: 100, knobW: 14, knobA0: -135, knobA1: 135,
    listY: [70, 112, 140, 180], // riga sopra · voce · valore · riga sotto
  };
  const slotAngle = (i) => L.slotA0 + i * (L.slotA1 - L.slotA0) / (NSLOTS - 1);

  // ------------------------------------------------------------------ utilità
  const clone = (o) => JSON.parse(JSON.stringify(o));
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  function decimals(step) { const s = String(step); return s.includes(".") ? s.split(".")[1].length : 0; }
  function newSlot(t) {
    const p = {}; FX[t].params.forEach((q) => { p[q.k] = q.def; });
    return { t, on: true, p };
  }
  function fmt(q, v) {
    if (q.opts) return { v: q.opts[v], u: "" };
    return { v: v.toFixed(decimals(q.step)), u: q.u };
  }

  // ------------------------------------------------------------------ macchina a stati
  function createUI(setlist, emit = () => {}) {
    const S = {
      mode: "LIVE",       // LIVE | BANCO | EFFETTO | KNOB | LISTA | SALVA
      song: 0,
      saved: clone(setlist.songs),     // preset salvati (in flash sul pedale)
      work: null,         // copia di lavoro del preset corrente (8 slot)
      dirty: false,
      sel: 0,             // slot selezionato (o ESCI)
      item: 0,            // voce selezionata nelle liste
      param: 0,           // parametro in modifica (KNOB)
      listRet: "BANCO",
      manualBypass: false,
      overlay: null,      // {kind, dir, until}
      toast: null,        // {msg, until, color}
      // FS1 = BYPASS (istantaneo alla pressione). FS2 = tap NEXT · lungo PREV. FS2 tenuto + FS1 = SCENA.
      fs1: { down: false },
      fs2: { down: false, t0: 0, long: false, combo: false },
      scene: 0,           // scena corrente (A, B, C, D) — segnaposto finché le scene non sono nel modello dati
      lastDetent: 0,
      click: { pending: false, t0: 0 },
      beat0: 0,
    };

    function loadSong(i, now) {
      S.song = i;
      S.work = clone(S.saved[i].slots);
      S.dirty = false;
      S.scene = 0;
      S.beat0 = now;
    }
    loadSong(0, 0);

    const song = () => S.saved[S.song];
    const anyOn = () => S.work.some((s) => s && s.on);
    const bypassed = () => S.manualBypass || !anyOn();
    const cpu = (slots = S.work) => T.CPU_BASE + slots.reduce((a, s) => a + (s ? FX[s.t].cost : 0), 0);
    const cpuWith = (i, t) => { const w = S.work.slice(); w[i] = t ? { t } : null; return cpu(w); };
    function toast(msg, now, color = C.fg) { S.toast = { msg, until: now + T.TOAST_MS, color }; }

    function effItems() {
      const s = S.work[S.sel];
      return ["ONOFF", ...FX[s.t].params.map((_, i) => i), "CHANGE", "EXIT"];
    }
    function listItems() { return [...FX_ORDER, "NONE", "CANCEL"]; }
    const SALVA_ITEMS = ["SALVA", "NON SALVARE", "ANNULLA"];

    function goSong(dir, now) {
      const n = S.song + dir;
      const wasDirty = S.dirty;
      S.mode = "LIVE";
      if (n < 0 || n >= S.saved.length) {
        S.overlay = { kind: dir > 0 ? "END" : "START", until: now + T.SONG_OVERLAY_MS };
        emit(dir > 0 ? "Fine setlist" : "Inizio setlist");
        return;
      }
      loadSong(n, now);
      S.overlay = { kind: "SONG", dir, until: now + T.SONG_OVERLAY_MS };
      emit(`${dir > 0 ? "NEXT" : "PREV"} → ${n + 1}. ${song().title}${wasDirty ? " (modifiche non salvate scartate)" : ""}`);
    }

    // -------------------------------------------------- eventi encoder
    function encRotate(d, now) {
      const dt = now - S.lastDetent; S.lastDetent = now;
      switch (S.mode) {
        case "LIVE": break; // la rotazione in LIVE non fa nulla (sicurezza sul palco)
        case "BANCO": S.sel = (S.sel + d + NSLOTS + 1) % (NSLOTS + 1); break;
        case "EFFETTO": S.item = clamp(S.item + d, 0, effItems().length - 1); break;
        case "LISTA": S.item = clamp(S.item + d, 0, listItems().length - 1); break;
        case "SALVA": S.item = clamp(S.item + d, 0, SALVA_ITEMS.length - 1); break;
        case "KNOB": {
          const s = S.work[S.sel], q = FX[s.t].params[S.param];
          if (q.opts) { s.p[q.k] = clamp(s.p[q.k] + d, 0, q.opts.length - 1); }
          else {
            const acc = dt < 30 ? 8 : dt < 60 ? 4 : dt < 120 ? 2 : 1; // accelerazione
            const v = s.p[q.k] + d * q.step * acc;
            s.p[q.k] = clamp(Math.round(v / q.step) * q.step, q.min, q.max);
          }
          S.dirty = true;
          break;
        }
      }
    }

    // pressione del pulsante: in LIVE agisce subito; altrove aspetta DOUBLE_CLICK_MS (risolto in tick)
    function encClick(now) {
      const c = S.click;
      if (S.mode === "LIVE" && !S.overlay) { c.pending = false; click(now); return; }
      if (c.pending && now - c.t0 <= T.DOUBLE_CLICK_MS) { c.pending = false; back(); return; }
      c.pending = true; c.t0 = now;
    }

    // doppio click: la voce ESCI / ANNULLA della schermata corrente
    function back() {
      switch (S.mode) {
        case "BANCO": S.sel = ESCI; if (S.dirty) { S.mode = "SALVA"; S.item = 0; } else S.mode = "LIVE"; break;
        case "EFFETTO": S.mode = "BANCO"; break;
        case "KNOB": S.mode = "EFFETTO"; break;           // il valore è già applicato
        case "LISTA": {
          S.mode = S.work[S.sel] ? S.listRet : "BANCO";
          if (S.mode === "EFFETTO") S.item = effItems().indexOf("CHANGE");
          break;
        }
        case "SALVA": S.mode = "BANCO"; S.sel = ESCI; break;
      }
      emit("Doppio click: indietro");
    }

    function click(now) {
      switch (S.mode) {
        case "LIVE": {
          S.mode = "BANCO";
          const first = S.work.findIndex((s) => s);
          S.sel = first >= 0 ? first : 0;
          break;
        }
        case "BANCO": {
          if (S.sel === ESCI) {
            if (S.dirty) { S.mode = "SALVA"; S.item = 0; } else S.mode = "LIVE";
          } else if (!S.work[S.sel]) {
            S.mode = "LISTA"; S.listRet = "BANCO"; S.item = 0;
          } else { S.mode = "EFFETTO"; S.item = 0; }
          break;
        }
        case "EFFETTO": {
          const it = effItems()[S.item], s = S.work[S.sel];
          if (it === "ONOFF") {
            const before = bypassed();
            s.on = !s.on; S.dirty = true;
            emit(`${FX[s.t].name} ${s.on ? "ON" : "OFF"}`);
            if (before !== bypassed()) emit(bypassed() ? "Relè → BYPASS (nessun effetto attivo)" : "Relè → EFFETTI");
          } else if (it === "CHANGE") {
            S.mode = "LISTA"; S.listRet = "EFFETTO"; S.item = FX_ORDER.indexOf(s.t);
          } else if (it === "EXIT") { S.mode = "BANCO"; }
          else { S.mode = "KNOB"; S.param = it; }
          break;
        }
        case "KNOB": S.mode = "EFFETTO"; break;
        case "LISTA": {
          const it = listItems()[S.item], cur = S.work[S.sel];
          if (it === "CANCEL") { S.mode = cur ? S.listRet : "BANCO"; break; }
          if (it === "NONE") {
            if (cur) { S.work[S.sel] = null; S.dirty = true; emit(`Slot ${S.sel + 1} svuotato`); }
            S.mode = "BANCO"; break;
          }
          if (cur && cur.t === it) { S.mode = "EFFETTO"; S.item = 0; break; }
          if (cpuWith(S.sel, it) > T.CPU_MAX) { toast("CPU insufficiente", now, C.warn); break; }
          const ns = newSlot(it); if (cur) ns.on = cur.on;
          S.work[S.sel] = ns; S.dirty = true;
          emit(`Slot ${S.sel + 1}: ${cur ? FX[cur.t].name + " → " : ""}${FX[it].name}`);
          S.mode = "EFFETTO"; S.item = 0;
          break;
        }
        case "SALVA": {
          const it = SALVA_ITEMS[S.item];
          if (it === "SALVA") {
            S.saved[S.song].slots = clone(S.work); S.dirty = false; S.mode = "LIVE";
            toast("SALVATO", now, C.ok); emit(`Preset "${song().title}" salvato`);
          } else if (it === "NON SALVARE") { S.mode = "LIVE"; toast("NON SALVATO", now, C.dim); }
          else { S.mode = "BANCO"; S.sel = ESCI; }
          break;
        }
      }
    }

    // -------------------------------------------------- eventi footswitch
    const SCENES = ["A", "B", "C", "D"];
    function fsDown(id, now) {
      S.click.pending = false; // un footswitch riporta in LIVE: il click in sospeso non vale più
      if (id === 1) {
        if (S.fs1.down) return;
        S.fs1.down = true;
        if (S.fs2.down) {                       // combinazione: FS2 tenuto + FS1 → scena successiva
          S.fs2.combo = true;
          S.scene = (S.scene + 1) % SCENES.length;
          S.mode = "LIVE"; toast(`SCENA ${SCENES[S.scene]}`, now);
          emit(`SCENA → ${SCENES[S.scene]} (FS2 + FS1)`);
          return;
        }
        S.manualBypass = !S.manualBypass; S.mode = "LIVE";   // istantaneo, alla pressione
        emit(S.manualBypass ? "FS1: BYPASS ON (relè a riposo)" : "FS1: BYPASS OFF");
      } else {
        if (S.fs2.down) return;
        Object.assign(S.fs2, { down: true, t0: now, long: false, combo: false });
      }
    }
    function fsUp(id, now) {
      if (id === 1) { S.fs1.down = false; return; }
      const f = S.fs2; if (!f.down) return;
      f.down = false;
      if (!f.long && !f.combo) goSong(+1, now);  // tap = NEXT al rilascio, senza attese
    }
    function tick(now) {
      if (S.click.pending && now - S.click.t0 > T.DOUBLE_CLICK_MS) { S.click.pending = false; click(now); }
      const f = S.fs2;
      if (f.down && !f.long && !f.combo && now - f.t0 >= T.LONG_PRESS_MS) {
        f.long = true; goSong(-1, now);          // tenuto premuto = PREV
      }
      if (S.overlay && now > S.overlay.until) S.overlay = null;
      if (S.toast && now > S.toast.until) S.toast = null;
    }

    // ================================================== DISEGNO
    function drawSlots(g, now, highlight) {
      for (let i = 0; i < NSLOTS; i++) {
        const s = S.work[i];
        const [x, y] = g.polar(L.ringR, slotAngle(i));
        const isSel = highlight && S.sel === i;
        const r = isSel ? L.slotSelR : L.slotR;
        const dimOthers = highlight && !isSel;
        if (!s) {
          if (isSel) { g.ring(x, y, r, 2, C.fg); g.text("+", x, y, "m", C.fg); }
          else g.circle(x, y, 3, C.dark);
          continue;
        }
        const col = FX[s.t].color;
        const active = s.on && !bypassed();
        if (active) {
          g.circle(x, y, r, dimOthers ? shade(col, 0.45) : col);
          g.text(FX[s.t].abbr, x, y + 1, "xs", "#000000");
        } else {
          g.circle(x, y, r, C.panel);
          g.ring(x, y, r - 1, 2, dimOthers ? shade(col, 0.3) : shade(col, s.on ? 0.55 : 0.75));
          g.text(FX[s.t].abbr, x, y + 1, "xs", dimOthers ? C.dark : C.dim);
        }
        // bordo di selezione DENTRO la circonferenza dell'icona: 98 + 19 = 117 px < 120 (bordo display)
        if (isSel) g.ring(x, y, r - 1.5, 3, C.fg);
      }
    }

    function wrap(g, text, font, maxW) {
      const words = text.split(" "); const lines = []; let cur = "";
      for (const w of words) {
        const t = cur ? cur + " " + w : w;
        if (g.textWidth(t, font) <= maxW || !cur) cur = t; else { lines.push(cur); cur = w; }
      }
      if (cur) lines.push(cur);
      if (lines.length <= 2) return lines;
      // più di 2 righe: tronca la seconda con "…"
      let last = lines[1] + " " + lines.slice(2).join(" ");
      while (last.length > 1 && g.textWidth(last + "…", font) > maxW) last = last.slice(0, -1).trimEnd();
      return [lines[0], last + "…"];
    }

    function drawLive(g, now) {
      const sg = song();
      drawSlots(g, now, false);
      if (bypassed()) g.ring(120, 120, 117, 3, C.bypass);
      g.text(`${String(S.song + 1).padStart(2, "0")} / ${S.saved.length}`, 120, 64, "s", C.dim);
      // titolo: font xl su max 2 righe; se non ci sta, font l (più piccolo); solo allora "…"
      const up = sg.title.toUpperCase();
      const fits = (f, w) => !wrap(g, up, f, w).some((ln) => ln.endsWith("…"));
      const tf = fits("xl", 150) ? "xl" : "l";
      const lines = wrap(g, up, tf, tf === "xl" ? 150 : 164);
      const lh = tf === "xl" ? 26 : 21;
      const y0 = lines.length === 1 ? 112 : 112 - lh / 2;
      lines.forEach((ln, i) => g.text(ln, 120, y0 + i * lh, tf, C.fg));
      const period = 60000 / sg.bpm;
      const beat = ((now - S.beat0) % period) < 90;
      const info = `${sg.bpm} BPM · SC. ${SCENES[S.scene]}`;
      const bw = g.textWidth(info, "m");
      g.circle(120 - bw / 2 - 8, 156, 4, beat ? C.fg : C.dark);
      g.text(info, 120 + 4, 156, "m", C.dim);
      if (bypassed()) g.text(S.manualBypass ? "BYPASS" : "BYPASS · NESSUN FX", 120, 182, S.manualBypass ? "m" : "xs", C.bypass);
      else if (S.dirty) g.text("● NON SALVATO", 120, 182, "xs", C.warn);
    }

    function drawExit(g, sel) {
      const x = 120 - L.exitW / 2, y = L.exitY - L.exitH / 2;
      if (sel) { g.rrect(x, y, L.exitW, L.exitH, 12, C.fg); g.text("ESCI", 120, L.exitY + 1, "s", "#000000"); }
      else { g.rrect(x, y, L.exitW, L.exitH, 12, C.dark, false, 2); g.text("ESCI", 120, L.exitY + 1, "s", C.dim); }
    }

    function drawBanco(g, now) {
      drawSlots(g, now, true);
      drawExit(g, S.sel === ESCI);
      g.text("BANCO", 120, 60, "s", C.dim);
      if (S.sel === ESCI) {
        g.text("ESCI", 120, 108, "xl", C.fg);
        g.text(S.dirty ? "modifiche da salvare" : "torna a LIVE", 120, 136, "s", S.dirty ? C.warn : C.dim);
      } else {
        const s = S.work[S.sel];
        if (!s) {
          g.text("VUOTO", 120, 108, "xl", C.dim);
          g.text("click: aggiungi", 120, 136, "s", C.dim);
        } else {
          const fx = FX[s.t];
          g.text(fx.name, 120, 106, fx.name.length > 8 ? "l" : "xl", fx.color);
          const on = s.on;
          g.rrect(100, 124, 40, 20, 10, on ? C.ok : C.panel);
          if (!on) g.rrect(100, 124, 40, 20, 10, C.dark, false, 2);
          g.text(on ? "ON" : "OFF", 120, 135, "s", on ? "#000000" : C.dim);
        }
        g.text(`SLOT ${S.sel + 1}/${NSLOTS}`, 120, 160, "xs", C.dim);
      }
      const c = cpu();
      g.text(`CPU ${c}%`, 120, 176, "xs", c > 85 ? C.warn : C.dark);
    }

    // lista rotativa: voce corrente grande al centro, precedente e successiva piccole
    function drawList(g, items, idx, labelOf, valueOf, colorOf, disabledOf = () => false) {
      const [yPrev, yCur, yVal, yNext] = L.listY;
      if (idx > 0) g.text(labelOf(items[idx - 1]), 120, yPrev, "m", C.dark);
      if (idx < items.length - 1) g.text(labelOf(items[idx + 1]), 120, yNext, "m", C.dark);
      const lab = labelOf(items[idx]);
      const dis = disabledOf(items[idx]);
      g.text(lab, 120, yCur, g.textWidth(lab, "xl") > 170 ? "l" : "xl", dis ? C.dark : (colorOf(items[idx]) || C.fg));
      const v = valueOf(items[idx]);
      if (v) g.text(v.text, 120, yVal, "m", v.color || C.dim);
      // indicatore di posizione a destra
      const n = items.length, span = 50, a0 = 90 - span / 2;
      for (let i = 0; i < n; i++) {
        const [x, y] = g.polar(108, a0 + (n === 1 ? span / 2 : i * span / (n - 1)));
        g.circle(x, y, i === idx ? 3 : 2, i === idx ? C.fg : C.dark);
      }
    }

    function drawEffetto(g) {
      const s = S.work[S.sel], fx = FX[s.t];
      g.arc(120, 120, 114, 6, -40, 40, fx.color);
      g.text(fx.name, 120, 34, "m", fx.color);
      const items = effItems();
      drawList(g, items, S.item,
        (it) => it === "ONOFF" ? "ON/OFF" : it === "CHANGE" ? "CAMBIA EFFETTO" : it === "EXIT" ? "ESCI" : fx.params[it].n,
        (it) => {
          if (it === "ONOFF") return { text: s.on ? "ON" : "OFF", color: s.on ? C.ok : C.bypass };
          if (typeof it === "number") { const q = fx.params[it]; const f = fmt(q, s.p[q.k]); return { text: `${f.v} ${f.u}`.trim(), color: fx.color }; }
          if (it === "EXIT") return { text: "torna al BANCO", color: C.dim };
          return null;
        },
        () => null);
    }

    function drawKnob(g) {
      const s = S.work[S.sel], fx = FX[s.t], q = fx.params[S.param];
      const v = s.p[q.k];
      const frac = q.opts ? v / (q.opts.length - 1) : (v - q.min) / (q.max - q.min);
      const aEnd = L.knobA0 + frac * (L.knobA1 - L.knobA0);
      g.arc(120, 120, L.knobR, L.knobW, L.knobA0, L.knobA1, C.panel);
      g.arc(120, 120, L.knobR, L.knobW, L.knobA0, Math.max(aEnd, L.knobA0 + 0.5), fx.color);
      const [kx, ky] = g.polar(L.knobR, aEnd);
      g.circle(kx, ky, 9, C.fg);
      g.text(fx.name, 120, 72, "s", fx.color);
      g.text(q.n, 120, 96, "l", C.fg);
      const f = fmt(q, v);
      g.text(f.v, 120, 136, q.opts ? "xl" : "xxl", C.fg);
      if (f.u) g.text(f.u, 120, 166, "m", C.dim);
      g.text("click = OK", 120, 206, "xs", C.dark);
    }

    function drawLista(g) {
      const items = listItems(), cur = S.work[S.sel];
      g.text(cur ? "CAMBIA EFFETTO" : "AGGIUNGI EFFETTO", 120, 34, "s", C.dim);
      const dis = (it) => FX[it] && !(cur && cur.t === it) && cpuWith(S.sel, it) > T.CPU_MAX;
      drawList(g, items, S.item,
        (it) => it === "NONE" ? "NESSUNO" : it === "CANCEL" ? "ANNULLA" : FX[it].name,
        (it) => {
          if (FX[it]) {
            if (dis(it)) return { text: "CPU", color: C.warn };
            if (cur && cur.t === it) return { text: "attuale", color: C.dim };
            return { text: `CPU ${cpuWith(S.sel, it)}%`, color: C.dark };
          }
          if (it === "NONE") return { text: "svuota lo slot", color: C.dim };
          return null;
        },
        (it) => FX[it] ? FX[it].color : null, dis);
      const it = items[S.item];
      if (FX[it]) g.circle(120, 112 - 26, 5, dis(it) ? C.dark : FX[it].color);
    }

    function drawSalva(g) {
      g.text("MODIFICHE", 120, 40, "s", C.warn);
      drawList(g, SALVA_ITEMS, S.item, (it) => it, (it) => it === "SALVA" ? { text: "sovrascrive il preset", color: C.dim }
        : it === "NON SALVARE" ? { text: "valgono fino al cambio brano", color: C.dim } : { text: "torna al BANCO", color: C.dim },
      (it) => it === "SALVA" ? C.ok : null);
    }

    function drawOverlay(g) {
      const o = S.overlay;
      g.clear(C.bg);
      if (o.kind === "SONG") {
        const sg = song();
        if (o.dir > 0) g.tri(112, 40, 112, 60, 130, 50, C.fg); else g.tri(128, 40, 128, 60, 110, 50, C.fg);
        g.text(String(S.song + 1).padStart(2, "0"), 120, 104, "huge", C.fg);
        g.text(`/ ${S.saved.length}`, 120, 142, "m", C.dim);
        const lines = wrap(g, sg.title.toUpperCase(), "l", 170);
        lines.forEach((ln, i) => g.text(ln, 120, 172 + i * 22, "l", C.fg));
      } else {
        g.text(o.kind === "END" ? "FINE" : "INIZIO", 120, 110, "xxl", C.warn);
        g.text("SETLIST", 120, 146, "m", C.dim);
      }
    }

    function render(g, now) {
      g.clear(C.bg);
      if (S.overlay) drawOverlay(g);
      else {
        switch (S.mode) {
          case "LIVE": drawLive(g, now); break;
          case "BANCO": drawBanco(g, now); break;
          case "EFFETTO": drawEffetto(g); break;
          case "KNOB": drawKnob(g); break;
          case "LISTA": drawLista(g); break;
          case "SALVA": drawSalva(g); break;
        }
      }
      if (S.toast) {
        const w = Math.max(90, g.textWidth(S.toast.msg, "s") + 24);
        g.rrect(120 - w / 2, 188, w, 24, 12, C.panel);
        g.text(S.toast.msg, 120, 200, "s", S.toast.color);
      }
    }

    return {
      encRotate, encClick, fsDown, fsUp, tick, render,
      get state() { return S; },
      info: () => ({ mode: S.mode, song: S.song + 1, title: song().title, bypass: bypassed(),
        relay: bypassed() ? "riposo (true bypass)" : "attivo (effetti)", dirty: S.dirty, cpu: cpu(), scene: SCENES[S.scene], fs1: S.fs1.down, fs2: S.fs2.down }),
    };
  }

  function shade(hex, k) {
    const n = parseInt(hex.slice(1), 16);
    const r = Math.round(((n >> 16) & 255) * k), g = Math.round(((n >> 8) & 255) * k), b = Math.round((n & 255) * k);
    return "#" + [r, g, b].map((x) => x.toString(16).padStart(2, "0")).join("");
  }

  root.OMUI = { createUI, FX, FX_ORDER, T, C, L, newSlot };
})(window);
