#!/usr/bin/env python3
"""Layout della basetta AUDIO di OpenModuler su millefori, con verifica dei collegamenti.

Griglia: x = colonna (0 a sinistra), y = riga (0 in alto), vista dal LATO COMPONENTI.
- "bare": filo nudo / ponte di stagno sul LATO SALDATURE. Collega TUTTI i fori che attraversa.
- "jump": ponticello isolato sul LATO COMPONENTI. Collega solo i due estremi.
- I condensatori CDx sono saldati sul lato saldature direttamente tra pin 8 e pin 4 dell'op-amp.

Esegui:  python3 tools/perfboard_audio.py   → verifica + genera docs/montaggio/basetta-audio.html
"""
from __future__ import annotations
import html, sys
from collections import defaultdict
from pathlib import Path

W, H = 30, 24  # fori usati: basetta 7x9 cm (24x30 fori) in orizzontale

parts: list[dict] = []
wires: list[dict] = []
nets_expected: dict[str, list[str]] = defaultdict(list)


def add(ref, kind, value, pins, net_of, **kw):
    parts.append(dict(ref=ref, kind=kind, value=value, pins=pins, **kw))
    for p, n in net_of.items():
        nets_expected[n].append(f"{ref}.{p}")


def R(ref, val, a, b, na, nb, stand=False):
    add(ref, "R", val, {"1": a, "2": b}, {"1": na, "2": nb}, stand=stand)


def C(ref, val, a, b, na, nb, kind="cer"):
    """kind: cer | film | elec (per elec: a = +, b = -)."""
    pins = {"+": a, "-": b} if kind == "elec" else {"1": a, "2": b}
    nets = {"+": na, "-": nb} if kind == "elec" else {"1": na, "2": nb}
    add(ref, "C" + kind, val, pins, nets)


def D(ref, val, anode, cathode, na, nk):
    add(ref, "D", val, {"A": anode, "K": cathode}, {"A": na, "K": nk})


def IC(ref, val, x, y, netmap):
    """DIP-8 con tacca in ALTO: pin1 in alto a sinistra, 1-4 giù a sinistra, 5-8 su a destra."""
    pins = {"1": (x, y), "2": (x, y + 1), "3": (x, y + 2), "4": (x, y + 3),
            "8": (x + 3, y), "7": (x + 3, y + 1), "6": (x + 3, y + 2), "5": (x + 3, y + 3)}
    add(ref, "IC", val, pins, netmap)
    return pins


def PAD(name, xy, net, label):
    add(name, "PAD", label, {"p": xy}, {"p": net})


def bare(*pts):
    wires.append(dict(kind="bare", pts=list(pts)))


def jump(a, b, label=""):
    wires.append(dict(kind="jump", pts=[a, b], label=label))


# ---------------------------------------------------------------- stadio d'ingresso (datasheet fig. 3.4)
V, G, A = "V9A", "GND", "AREF"
bare((0, 0), (W - 1, 0))        # binario +9V_A (riga 0)
bare((0, 13), (28, 13))         # binario GND alto (riga 13)
bare((0, 23), (W - 1, 23))      # binario GND basso (riga 23)
bare((0, 13), (0, 23))          # unione dei due GND

C("C20", "100nF", (23, 0), (23, 2), V, G)
bare((23, 2), (23, 13))
C("C21", "100uF", (25, 0), (25, 1), V, G, "elec")
bare((25, 1), (25, 13))

IC("U1", "OPA2134PA", 14, 6, {"1": "BUF", "2": "BUF", "3": "N2", "4": G,
                               "8": V, "7": "INV", "6": "NEG", "5": A})
add("CD1", "Cdec", "100nF", {"1": (17, 6), "2": (14, 9)}, {"1": V, "2": G}, shared=True)
PAD("IN", (0, 10), "JIN", "IN: punta del jack d'ingresso (chitarra)")
PAD("IN_GND", (0, 13), G, "massa jack d'ingresso")
bare((0, 10), (2, 10))
R("R1", "2M2", (1, 10), (1, 13), "JIN", G)
C("C1", "10uF", (3, 10), (2, 10), "N1", "JIN", "elec")
bare((3, 10), (5, 10))
R("R2", "1M", (4, 6), (4, 10), A, "N1")
bare((4, 2), (4, 6))
bare((2, 2), (12, 2))           # bus AREF
R("R3", "100R", (5, 10), (8, 10), "N1", "N2")
bare((8, 10), (12, 10), (12, 8), (14, 8))
C("C2", "100pF", (10, 10), (10, 12), "N2", G)
bare((10, 12), (10, 13))
bare((14, 5), (14, 7))
R("R4", "3k3", (10, 5), (14, 5), "N3", "BUF")
bare((8, 5), (10, 5))
R("R5", "4k7", (8, 5), (8, 6), "N3", G, stand=True)
bare((8, 6), (7, 6), (7, 13))
C("C3", "1nF", (9, 5), (9, 7), "N3", G)
bare((9, 7), (7, 7))
C("C4", "10uF", (10, 3), (10, 4), "N4", "N3", "elec")
bare((10, 4), (10, 5))
bare((10, 3), (11, 3))
jump((11, 3), (26, 9), "N4")
bare((14, 9), (14, 13))
bare((17, 0), (17, 6))
bare((17, 7), (18, 7), (18, 4), (22, 4))
R("R6", "10k", (19, 4), (19, 8), "INV", "NEG")
C("C5", "330pF", (21, 4), (21, 6), "INV", "NEG")
bare((21, 6), (21, 8))
bare((17, 8), (22, 8))
R("R7", "10k", (22, 8), (26, 8), "NEG", "N4")
bare((26, 8), (26, 9))
bare((17, 9), (17, 10))
jump((12, 2), (17, 10), "AREF → U1.5")
R("R8", "100R", (22, 4), (26, 4), "INV", "AIN")
bare((26, 4), (28, 4))
C("C6", "33nF", (27, 4), (27, 6), "AIN", G, "film")
bare((27, 6), (27, 13))
PAD("AIN", (28, 4), "AIN", "→ Daisy pin 16 (Audio In 1)")
PAD("AGND", (20, 13), G, "→ Daisy pin 20 (AGND)")

# ---------------------------------------------------------------- bias 4.5V (partitore filtrato, senza buffer)
R("R9", "10k", (2, 0), (2, 2), V, A, stand=True)
bare((2, 19), (8, 19))
jump((3, 19), (6, 2), "AREF")
R("R10", "10k", (2, 19), (2, 23), A, G)
C("C7", "100nF", (4, 19), (4, 21), A, G)
bare((4, 21), (4, 23))
C("C8", "10uF", (6, 19), (6, 20), A, G, "elec")
bare((6, 20), (6, 23))
C("C9", "100uF", (8, 19), (8, 20), A, G, "elec")
bare((8, 20), (8, 23))

# ---------------------------------------------------------------- uscita passiva verso il ToneX
PAD("AOUT", (11, 17), "DOUT", "← Daisy pin 18 (Audio Out 1)")
bare((11, 17), (12, 17))
C("C10", "10uF", (12, 17), (13, 17), "DOUT", "O1", "elec")
bare((13, 17), (14, 17))
R("R11", "100R", (14, 17), (18, 17), "O1", "JOUT")
bare((18, 17), (20, 17))
R("R12", "100k", (19, 17), (19, 21), "JOUT", G)
bare((19, 21), (19, 23))
PAD("OUT", (20, 17), "JOUT", "OUT: punta del jack d'uscita (→ ToneX)")
PAD("OUT_GND", (17, 23), G, "massa jack d'uscita")

# ---------------------------------------------------------------- alimentazione
PAD("DC+", (21, 20), "DCIN", "+9V dal jack DC (manicotto, centro negativo)")
bare((21, 20), (21, 22))
D("D1", "1N5817", (21, 22), (25, 22), "DCIN", "V9")
bare((25, 22), (29, 22), (29, 20))
PAD("VIN", (26, 22), "V9", "→ Daisy pin 39 (VIN)")
C("C11", "100uF", (27, 22), (27, 23), "V9", G, "elec")
R("R13", "10R", (29, 17), (29, 20), V, "V9")
bare((29, 0), (29, 17))
PAD("DC-", (23, 23), G, "massa dal jack DC (centro)")
PAD("DGND", (29, 23), G, "→ Daisy pin 40 (DGND)")


# ================================================================ verifica
def cells(pts):
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        assert x0 == x1 or y0 == y1, f"segmento non ortogonale {pts}"
        if x0 == x1:
            st = 1 if y1 >= y0 else -1
            out += [(x0, y) for y in range(y0, y1 + st, st)]
        else:
            st = 1 if x1 >= x0 else -1
            out += [(x, y0) for x in range(x0, x1 + st, st)]
    return out


def check():
    errs = []
    lead_at: dict[tuple, str] = {}
    for p in parts:
        for pn, xy in p["pins"].items():
            x, y = xy
            if not (0 <= x < W and 0 <= y < H):
                errs.append(f"{p['ref']}.{pn} fuori basetta {xy}")
            if p.get("shared"):
                continue
            if xy in lead_at:
                errs.append(f"foro {xy} occupato da {lead_at[xy]} e {p['ref']}.{pn}")
            lead_at[xy] = f"{p['ref']}.{pn}"
    # fori sotto gli zoccoli: niente terminali
    for p in parts:
        if p["kind"] == "IC":
            x, y = p["pins"]["1"]
            for cx in (x + 1, x + 2):
                for cy in range(y, y + 4):
                    if (cx, cy) in lead_at:
                        errs.append(f"terminale sotto lo zoccolo {p['ref']}: {lead_at[(cx, cy)]}")
    # union-find sui fori
    par: dict = {}

    def f(a):
        par.setdefault(a, a)
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a

    def u(a, b):
        par[f(a)] = f(b)

    for w in wires:
        cs = cells(w["pts"]) if w["kind"] == "bare" else w["pts"]
        for c in cs:
            f(c)
        for a, b in zip(cs, cs[1:]):
            if w["kind"] == "bare":
                u(a, b)
        if w["kind"] == "jump":
            u(cs[0], cs[1])
    for p in parts:
        if p.get("shared"):
            a, b = p["pins"]["1"], p["pins"]["2"]
            f(a), f(b)
    # mappa pin → gruppo
    group_of_pin = {}
    for p in parts:
        for pn, xy in p["pins"].items():
            group_of_pin[f"{p['ref']}.{pn}"] = f(xy)
    net_of_group: dict = {}
    for net, pins in nets_expected.items():
        gs = {group_of_pin[q] for q in pins}
        if len(gs) != 1:
            # dettaglio
            byg = defaultdict(list)
            for q in pins:
                byg[group_of_pin[q]].append(q)
            errs.append(f"rete {net} spezzata in {len(gs)} parti: {list(byg.values())}")
        for g in gs:
            if g in net_of_group and net_of_group[g] != net:
                errs.append(f"CORTO: reti {net} e {net_of_group[g]} collegate")
            net_of_group[g] = net
    # i fili nudi non devono attraversare fori di altre reti (già coperto) — controlla sovrapposizioni tra fili nudi di reti diverse
    return errs


errs = check()
if errs:
    print("ERRORI:")
    for e in errs:
        print(" -", e)
    sys.exit(1)
print(f"OK: {len(parts)} parti, {len(wires)} fili, {len(nets_expected)} reti verificate, nessun corto.")

# ================================================================ rendering SVG
P = 18          # passo in px
M = 30          # margine
COL = {"bare": "#9aa3ad", "jump": "#d9480f"}
NETCOL = {"V9A": "#e03131", "V9": "#c2255c", "DCIN": "#c2255c", "GND": "#495057", "AREF": "#1971c2",
          "BIASDIV": "#7048e8"}


def px(x, y, mirror=False):
    if mirror:
        x = W - 1 - x
    return M + x * P, M + y * P


def net_of_cell():
    # colore dei fili nudi in base alla rete
    par = {}
    out = {}
    for p in parts:
        for pn, xy in p["pins"].items():
            ref = f"{p['ref']}.{pn}"
            for net, pins in nets_expected.items():
                if ref in pins:
                    out[xy] = net
    return out


pin_net = net_of_cell()


def wire_net(w):
    for c in cells(w["pts"]):
        if c in pin_net:
            return pin_net[c]
    return ""


def svg(mirror=False):
    o = []
    w, h = M * 2 + (W - 1) * P, M * 2 + (H - 1) * P
    o.append(f'<svg viewBox="0 0 {w} {h}" xmlns="http://www.w3.org/2000/svg" class="board">')
    o.append(f'<rect x="4" y="4" width="{w-8}" height="{h-8}" rx="10" class="pcb"/>')
    for x in range(W):
        for y in range(H):
            cx, cy = px(x, y, mirror)
            o.append(f'<circle cx="{cx}" cy="{cy}" r="4.2" class="pad"/>')
    # coordinate
    for x in range(0, W, 5):
        cx, _ = px(x, 0, mirror)
        o.append(f'<text x="{cx}" y="{M-14}" class="coord">{x}</text>')
    for y in range(0, H, 5):
        _, cy = px(0, y, mirror)
        o.append(f'<text x="{6 if not mirror else w-22}" y="{cy+4}" class="coord">{y}</text>')
    if mirror:
        # lato saldature: fili nudi e condensatori di disaccoppiamento
        for wv in wires:
            if wv["kind"] != "bare":
                continue
            col = NETCOL.get(wire_net(wv), "#868e96")
            pts = " ".join(f"{px(x, y, True)[0]},{px(x, y, True)[1]}" for x, y in wv["pts"])
            o.append(f'<polyline points="{pts}" fill="none" stroke="{col}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity=".9"/>')
        for p in parts:
            if p["kind"] == "Cdec":
                (x1, y1), (x2, y2) = p["pins"]["1"], p["pins"]["2"]
                a, b = px(x1, y1, True), px(x2, y2, True)
                o.append(f'<line x1="{a[0]}" y1="{a[1]}" x2="{b[0]}" y2="{b[1]}" stroke="#f08c00" stroke-width="3" stroke-dasharray="5 3"/>')
                mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
                o.append(f'<text x="{mx+6}" y="{my}" class="lbl">{p["ref"]}</text>')
        for p in parts:
            for pn, xy in p["pins"].items():
                if p["kind"] == "Cdec":
                    continue
                cx, cy = px(*xy, True)
                o.append(f'<circle cx="{cx}" cy="{cy}" r="5.5" class="solder"/>')
        for wv in wires:
            if wv["kind"] == "jump":
                for xy in wv["pts"]:
                    cx, cy = px(*xy, True)
                    o.append(f'<circle cx="{cx}" cy="{cy}" r="5.5" class="solder"/>')
    else:
        for p in parts:
            k = p["kind"]
            pins = p["pins"]
            if k == "IC":
                x, y = pins["1"]
                a = px(x, y)
                o.append(f'<rect x="{a[0]-9}" y="{a[1]-11}" width="{3*P+18}" height="{3*P+22}" rx="3" class="ic"/>')
                o.append(f'<path d="M{a[0]+1.5*P-7},{a[1]-11} a7,7 0 0 0 14,0" class="notch"/>')
                o.append(f'<circle cx="{a[0]+6}" cy="{a[1]+2}" r="2.5" fill="#fff"/>')
                o.append(f'<text x="{a[0]+1.5*P}" y="{a[1]+1.3*P}" class="icl">{p["ref"]}</text>')
                o.append(f'<text x="{a[0]+1.5*P}" y="{a[1]+1.3*P+13}" class="icv">{p["value"]}</text>')
                for pn, xy in pins.items():
                    cx, cy = px(*xy)
                    o.append(f'<rect x="{cx-4}" y="{cy-4}" width="8" height="8" class="pin"/>')
                    dx = -13 if xy[0] == x else 13
                    o.append(f'<text x="{cx+dx}" y="{cy+3}" class="pinn">{pn}</text>')
            elif k == "PAD":
                cx, cy = px(*pins["p"])
                o.append(f'<rect x="{cx-7}" y="{cy-7}" width="14" height="14" rx="3" class="padx"/>')
                o.append(f'<text x="{cx}" y="{cy-10}" class="padl">{p["ref"]}</text>')
            elif k == "Cdec":
                continue
            else:
                (x1, y1), (x2, y2) = list(pins.values())
                a, b = px(x1, y1), px(x2, y2)
                o.append(f'<line x1="{a[0]}" y1="{a[1]}" x2="{b[0]}" y2="{b[1]}" class="lead"/>')
                mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
                vert = x1 == x2
                L = abs((y2 - y1) if vert else (x2 - x1)) * P
                if k == "R":
                    if p.get("stand"):
                        o.append(f'<circle cx="{a[0]}" cy="{a[1]}" r="7" class="res"/>')
                    else:
                        bl = max(L - 16, 14)
                        if vert:
                            o.append(f'<rect x="{mx-5}" y="{my-bl/2}" width="10" height="{bl}" rx="4" class="res"/>')
                        else:
                            o.append(f'<rect x="{mx-bl/2}" y="{my-5}" width="{bl}" height="10" rx="4" class="res"/>')
                elif k == "D":
                    o.append(f'<rect x="{mx-5}" y="{my-18}" width="10" height="36" rx="3" class="diode"/>')
                    k_ = px(*pins["K"])
                    o.append(f'<rect x="{mx-5}" y="{k_[1]-P-4 if k_[1]>a[1] else k_[1]+P-6}" width="10" height="5" fill="#ddd"/>')
                elif k == "Celec":
                    pp = px(*pins["+"])
                    r = 11 if p["value"] == "100uF" else 9
                    o.append(f'<circle cx="{mx}" cy="{my}" r="{r}" class="elec"/>')
                    o.append(f'<text x="{pp[0]}" y="{pp[1]+4}" class="plus">+</text>')
                elif k == "Cfilm":
                    o.append(f'<rect x="{mx-7 if vert else mx-12}" y="{my-12 if vert else my-7}" width="{14 if vert else 24}" height="{24 if vert else 14}" rx="2" class="film"/>')
                else:
                    o.append(f'<ellipse cx="{mx}" cy="{my}" rx="{6 if vert else 9}" ry="{9 if vert else 6}" class="cer"/>')
                lx = mx + (12 if vert else 0)
                ly = my + (4 if vert else -10)
                anchor = "start" if vert else "middle"
                o.append(f'<text x="{lx}" y="{ly}" class="lbl" text-anchor="{anchor}">{p["ref"]}</text>')
                o.append(f'<text x="{lx}" y="{ly+11}" class="val" text-anchor="{anchor}">{p["value"]}</text>')
        for wv in wires:
            if wv["kind"] == "jump":
                (x1, y1), (x2, y2) = wv["pts"]
                a, b = px(x1, y1), px(x2, y2)
                o.append(f'<path d="M{a[0]},{a[1]} Q{(a[0]+b[0])/2},{min(a[1],b[1])-30} {b[0]},{b[1]}" fill="none" stroke="{COL["jump"]}" stroke-width="2.5" opacity=".85"/>')
                o.append(f'<circle cx="{a[0]}" cy="{a[1]}" r="4" fill="{COL["jump"]}"/><circle cx="{b[0]}" cy="{b[1]}" r="4" fill="{COL["jump"]}"/>')
    o.append("</svg>")
    return "\n".join(o)


def bom_rows():
    order = {"IC": 0, "D": 1, "R": 2, "Ccer": 3, "Cfilm": 4, "Celec": 5, "Cdec": 6, "PAD": 7}
    rows = []
    for p in sorted(parts, key=lambda p: (order[p["kind"]], p["ref"])):
        pos = " – ".join(f"{pn}:({x},{y})" for pn, (x, y) in p["pins"].items())
        rows.append((p["ref"], p["kind"], p["value"], pos))
    return rows


def wire_rows():
    rows = []
    for i, wv in enumerate(wires, 1):
        pts = " → ".join(f"({x},{y})" for x, y in wv["pts"])
        rows.append((i, "ponticello isolato (sopra)" if wv["kind"] == "jump" else "filo nudo (sotto)",
                     pts, wv.get("label") or wire_net(wv)))
    return rows


KIND_IT = {"IC": "Op-amp DIP-8 su zoccolo", "D": "Diodo", "R": "Resistenza", "Ccer": "Cond. ceramico",
           "Cfilm": "Cond. film", "Celec": "Cond. elettrolitico", "Cdec": "100nF lato saldature pin8↔pin4",
           "PAD": "Punto di collegamento"}

css = """
:root{--bg:#f8f9fa;--fg:#212529;--muted:#6c757d;--card:#fff;--line:#dee2e6;--pcb:#1f5f3f;--pad:#c9a227}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){--bg:#16181b;--fg:#e9ecef;--muted:#adb5bd;--card:#1f2226;--line:#343a40}}
:root[data-theme="dark"]{--bg:#16181b;--fg:#e9ecef;--muted:#adb5bd;--card:#1f2226;--line:#343a40}
body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.5 system-ui,-apple-system,Segoe UI,sans-serif}
main{max-width:1100px;margin:0 auto;padding:24px 16px}
h1{font-size:26px;margin:0 0 4px} h2{margin-top:36px}
.muted{color:var(--muted)}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px;margin:16px 0;overflow-x:auto}
.board{width:100%;min-width:760px;height:auto}
.pcb{fill:var(--pcb)} .pad{fill:#d4b448;opacity:.55} .solder{fill:#e9ecef;stroke:#868e96;stroke-width:1.2}
.coord{fill:#e9ecef;font-size:10px;text-anchor:middle;opacity:.8}
.ic{fill:#212529;stroke:#000} .notch{fill:#495057} .icl{fill:#fff;font-size:12px;font-weight:700;text-anchor:middle}
.icv{fill:#adb5bd;font-size:9px;text-anchor:middle}
.pin{fill:#ced4da} .pinn{fill:#fff;font-size:9px;text-anchor:middle;font-weight:700}
.lead{stroke:#ced4da;stroke-width:2}
.res{fill:#e8c48a;stroke:#8d6e3f} .diode{fill:#343a40} .elec{fill:#1c4f9c;stroke:#0b2e66} .film{fill:#c92a2a;stroke:#7d1a1a}
.cer{fill:#f59f00;stroke:#a86b00} .plus{fill:#fff;font-size:13px;font-weight:700;text-anchor:middle}
.lbl{fill:#fff;font-size:10px;font-weight:700} .val{fill:#ffe8a3;font-size:9px}
.padx{fill:#fff;stroke:#f03e3e;stroke-width:2} .padl{fill:#fff;font-size:10px;font-weight:700;text-anchor:middle}
table{border-collapse:collapse;width:100%;font-size:13px} th,td{border-bottom:1px solid var(--line);padding:5px 8px;text-align:left;vertical-align:top}
th{background:var(--bg)} code{font-size:12px}
.legend span{display:inline-block;margin-right:16px} .sw{display:inline-block;width:14px;height:6px;border-radius:3px;margin-right:6px;vertical-align:middle}
.warn{border-left:4px solid #f08c00;padding:8px 12px;background:var(--card)}
"""

legend_bottom = "".join(f'<span><i class="sw" style="background:{c}"></i>{n}</span>' for n, c in
                        [("+9V_A", NETCOL["V9A"]), ("+9V grezzo", NETCOL["V9"]), ("GND", NETCOL["GND"]),
                         ("AREF (4.5V)", NETCOL["AREF"]), ("BIAS div.", NETCOL["BIASDIV"]), ("segnale", "#868e96"),
                         ("100nF pin8↔pin4", "#f08c00")])

doc = f"""<!doctype html><html lang="it"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Basetta audio</title><style>{css}</style></head><body><main>
<h1>OpenModuler — basetta AUDIO</h1>
<p class="muted">1 ingresso per chitarra ad alta impedenza (datasheet Seed3 fig. 3.4, un solo OPA2134PA), bias a 4.5 V, uscita passiva verso il ToneX, alimentazione 9 V.
Griglia: colonna x (0 a sinistra) · riga y (0 in alto), vista lato componenti. Basetta: {W}×{H} fori (7×9 cm in orizzontale). Layout generato e verificato da <code>tools/perfboard_audio.py</code>.</p>
<div class="warn"><b>Verificato automaticamente:</b> {len(nets_expected)} reti, ogni rete collegata, nessun corto tra reti diverse, nessun foro con due terminali.</div>

<h2>1 · Lato componenti</h2>
<p class="muted">Arancione = ponticello <b>isolato</b> sopra la basetta (collega solo i due estremi). Quadrati bianchi = punti dove saldare i fili verso jack, DC e Daisy.</p>
<div class="card">{svg(False)}</div>

<h2>2 · Lato saldature (basetta girata, specchiata)</h2>
<p class="muted legend">{legend_bottom}</p>
<p class="muted">Ogni linea è un filo nudo (o una scia di stagno) che collega <b>tutti</b> i fori che attraversa. Le linee tratteggiate arancioni sono i 100nF di disaccoppiamento saldati direttamente tra pin 8 e pin 4 di ogni zoccolo (terminali con guaina isolante).</p>
<div class="card">{svg(True)}</div>

<h2>3 · Componenti e posizioni</h2>
<div class="card"><table><tr><th>Rif.</th><th>Tipo</th><th>Valore</th><th>Fori (x,y)</th></tr>
{''.join(f'<tr><td><b>{html.escape(r)}</b></td><td>{KIND_IT[k]}</td><td>{html.escape(v)}</td><td><code>{html.escape(pos)}</code></td></tr>' for r,k,v,pos in bom_rows())}
</table></div>

<h2>4 · Fili</h2>
<div class="card"><table><tr><th>#</th><th>Tipo</th><th>Percorso</th><th>Rete</th></tr>
{''.join(f'<tr><td>{i}</td><td>{t}</td><td><code>{html.escape(p)}</code></td><td>{html.escape(n)}</td></tr>' for i,t,p,n in wire_rows())}
</table></div>
</main></body></html>"""

out = Path(__file__).resolve().parent.parent / "docs" / "montaggio" / "basetta-audio.html"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(doc, encoding="utf-8")
print("Scritto", out)
