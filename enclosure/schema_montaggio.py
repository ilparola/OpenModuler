#!/usr/bin/env python3
"""Genera enclosure/schema-montaggio.svg: vista dall'alto con le posizioni di
inserti, viti e componenti, lette dal modello OpenSCAD (non scritte a mano).
Uso: python3 enclosure/schema_montaggio.py   (serve openscad nel PATH)
"""
import os, re, subprocess, tempfile, json

QUI = os.path.dirname(os.path.abspath(__file__))
SCAD = os.path.join(QUI, "openmoduler.scad")

ECHO = """include <%s>
r = disp_mod_d/2 + disp_vite_d/2 + 2.2;
echo(DATI=[int_l, int_p, parete, raggio_est]);
echo(TORRETTE=torrette); echo(PILASTRI=pilastri);
echo(PCB=[for (f = pcb_fori) pcb2box(f)]); echo(PCBRETT=[pcb_x0, pcb_y0, pcb_l, pcb_p]);
echo(DAISY=concat(pcb2box([daisy_cx, daisy_cy]), [daisy_l, daisy_p]));
echo(DISPV=[for (a = disp_viti_ang) [disp_x + r*cos(a), disp_y + r*sin(a)]]);
echo(DISP=[disp_x, disp_y, disp_mod_d, disp_finestra_d]);
echo(FS=[for (x = fs_x) [x, fs_y]]); echo(ENC=[enc_x, enc_y]); echo(LED=[led_x, led_y]); echo(USB=usb_xy);
echo(JACK=[for (f = fori_jack) [f[0], f[1], f[2]]]); echo(JACKNOMI=[for (f = fori_jack) f[3]]);
echo(PIEDI=concat([for (t = torrette) [t[0] + (t[0] < int_l/2 ? 8 : -8), t[1] + (t[1] < int_p/2 ? 8 : -8)]],
                  [[pilastri[1][0], pilastri[1][1] + 10]]));
"""


def leggi_modello():
    with tempfile.TemporaryDirectory() as d:
        f = os.path.join(d, "e.scad")
        open(f, "w").write(ECHO % SCAD)
        eco = os.path.join(d, "e.echo")
        subprocess.run(["openscad", "-o", eco, "-D", 'parte="x"', f], capture_output=True, text=True)
        out = open(eco).read()
    v = {}
    for k, val in re.findall(r'ECHO: (\w+) = (.*)', out):
        v[k] = json.loads(val)
    return v


v = leggi_modello()
L, P, PAR, RE = v["DATI"]
S = 5.0                       # px per mm
M = 40                        # margine
MX, MY = 110, 80              # spazio a sinistra (etichette dei jack) e in alto
OX, OY = MX + PAR * S, MY + PAR * S
W_BOX, H_BOX = (L + 2 * PAR) * S, (P + 2 * PAR) * S
LEG_X = MX + W_BOX + 110     # colonna della legenda
LARG, ALT = LEG_X + 520, MY + H_BOX + 90

def X(x): return OX + x * S
def Y(y): return OY + (P - y) * S       # Y del modello verso l'alto (retro in alto)

el = []
def add(s): el.append(s)
def cerchio(x, y, r, **a):
    attr = " ".join(f'{k.replace("_", "-")}="{w}"' for k, w in a.items())
    add(f'<circle cx="{X(x):.1f}" cy="{Y(y):.1f}" r="{r * S:.1f}" {attr}/>')
def testo(x, y, t, size=13, anchor="middle", peso="normal", col="#222", px=False):
    xx, yy = (x, y) if px else (X(x), Y(y))
    add(f'<text x="{xx:.1f}" y="{yy:.1f}" font-size="{size}" text-anchor="{anchor}" font-weight="{peso}" fill="{col}">{t}</text>')

COL = dict(inserto="#c8a040", vite_fondo="#2f5bd3", vite_pcb="#1e9e3a", vite_disp="#d62f2f",
           comp="#8a8a8a", pcb="#cfe8d2")

# scatola
add(f'<rect x="{MX}" y="{MY}" width="{W_BOX}" height="{H_BOX}" rx="{RE*S}" fill="#f4f4f4" stroke="#555" stroke-width="2"/>')
add(f'<rect x="{OX}" y="{OY}" width="{L*S}" height="{P*S}" rx="{max(0.5, RE-PAR)*S}" fill="#fbfbfb" stroke="#999" stroke-dasharray="4 3"/>')
testo(L / 2, -PAR - 6, "lato del musicista", 13, col="#555")
testo(L / 2, P + PAR + 11, "retro (in alto nello schema)", 13, col="#555")

# PCB e Daisy
x0, y0, pl, pp = v["PCBRETT"]
add(f'<rect x="{X(x0):.1f}" y="{Y(y0 + pp):.1f}" width="{pl*S}" height="{pp*S}" fill="{COL["pcb"]}" stroke="#4a8a55"/>')
dx, dy, dl, dp = v["DAISY"]
add(f'<rect x="{X(dx - dl/2):.1f}" y="{Y(dy + dp/2):.1f}" width="{dl*S}" height="{dp*S}" fill="#b9c9bb" stroke="#4a8a55" stroke-dasharray="3 2"/>')
testo(x0 + 3, y0 + pp - 4, "PCB (sul fondo)", 12, anchor="start", col="#2f6a3a", peso="bold")
testo(dx, dy + dp/2 - 4, "Daisy", 12, col="#2f6a3a", peso="bold")

# componenti sul pannello (grigio)
for (x, y) in v["FS"]:
    cerchio(x, y, 6.25, fill="none", stroke=COL["comp"], stroke_width=2)
testo(v["FS"][0][0], v["FS"][0][1] - 11, "FS1", 12, col="#555"); testo(v["FS"][1][0], v["FS"][1][1] - 11, "FS2", 12, col="#555")
ex, ey = v["ENC"]; cerchio(ex, ey, 3.6, fill="none", stroke=COL["comp"], stroke_width=2); testo(ex, ey - 8, "encoder", 12, col="#555")
lx, ly = v["LED"]; cerchio(lx, ly, 1.6, fill=COL["comp"]); testo(lx, ly - 5, "LED", 11, col="#555")
ddx, ddy, dmod, dfin = v["DISP"]
cerchio(ddx, ddy, dmod / 2, fill="none", stroke="#4466cc", stroke_dasharray="4 3")
cerchio(ddx, ddy, dfin / 2, fill="#e6ecfb", stroke="#4466cc")
testo(ddx, ddy + 1, "display", 12, col="#4466cc")
# pilastri
for (x, y) in v["PILASTRI"]:
    cerchio(x, y, 6, fill="#e2e2e2", stroke="#888")
# jack e USB sulle pareti
for (lato, pos, d), nome in zip(v["JACK"], v["JACKNOMI"]):
    if lato == "sx": x, y, xt, a = -PAR, pos, -PAR - 3, "end"
    elif lato == "dx": x, y, xt, a = L + PAR, pos, L + PAR + 3, "start"
    else: x, y, xt, a = pos, P + PAR, pos, "middle"
    add(f'<rect x="{X(x) - 9:.1f}" y="{Y(y) - 9:.1f}" width="18" height="18" fill="#ddd" stroke="#666" transform="rotate(45 {X(x):.1f} {Y(y):.1f})"/>')
    if lato == "retro": testo(x, y + 5, nome, 12, peso="bold")
    else: testo(xt, y - 1, nome, 12, anchor=a, peso="bold")
ux, uy = v["USB"]
add(f'<rect x="{X(ux) - 6.5*S:.1f}" y="{Y(P + PAR) - 4:.1f}" width="{13*S}" height="8" fill="#333"/>')
testo(ux, P + PAR + 5, "USB", 12, peso="bold")

# piedini (sotto il fondo)
for (x, y) in v["PIEDI"]:
    cerchio(x, y, 5, fill="none", stroke="#444", stroke_dasharray="2 2")

# A: inserti + viti del fondo (stesse posizioni)
n = 0
for (x, y) in v["TORRETTE"] + v["PILASTRI"]:
    n += 1
    cerchio(x, y, 3.2, fill=COL["inserto"], stroke="#7a5a10", stroke_width=1.5)
    cerchio(x, y, 1.3, fill=COL["vite_fondo"])
    if n <= 4:   # torrette d'angolo: etichetta verso l'interno, in diagonale
        testo(x + (6 if x < L / 2 else -6), y + (-6 if y > P / 2 else 5), f"A{n}", 13, peso="bold", col="#7a5a10")
    else:        # pilastri: etichetta a destra del pilastro
        testo(x + 7.5, y - 1, f"A{n}", 13, anchor="start", peso="bold", col="#7a5a10")
# B: viti della PCB
for i, (x, y) in enumerate(v["PCB"], 1):
    cerchio(x, y, 2.6, fill=COL["vite_pcb"], stroke="#0c5a1e", stroke_width=1.5)
    testo(x + 5, y + 1.2, f"B{i}" + (" (sotto il Daisy!)" if abs(x - dx) < 3 and abs(y - dy) < 30 else ""), 12,
          anchor="start", peso="bold", col="#0c5a1e")
# C: viti della cornice del display
for i, (x, y) in enumerate(v["DISPV"], 1):
    cerchio(x, y, 2.2, fill=COL["vite_disp"], stroke="#7a1010", stroke_width=1.5)
    testo(x + 4, y + 1.2, f"C{i}", 12, anchor="start", peso="bold", col="#7a1010")

# legenda
ly0 = MY + 10
def riga(y, col, titolo, righe, simbolo="pieno"):
    if simbolo == "inserto":
        add(f'<circle cx="{LEG_X + 12}" cy="{y}" r="11" fill="{COL["inserto"]}" stroke="#7a5a10" stroke-width="1.5"/>')
        add(f'<circle cx="{LEG_X + 12}" cy="{y}" r="4.5" fill="{COL["vite_fondo"]}"/>')
    elif simbolo == "piede":
        add(f'<circle cx="{LEG_X + 12}" cy="{y}" r="10" fill="none" stroke="#444" stroke-dasharray="2 2"/>')
    else:
        add(f'<circle cx="{LEG_X + 12}" cy="{y}" r="10" fill="{col}"/>')
    testo(LEG_X + 32, y + 5, titolo, 16, anchor="start", peso="bold", px=True)
    for k, r in enumerate(righe):
        testo(LEG_X + 32, y + 26 + 19 * k, r, 13.5, anchor="start", px=True, col="#333")
    return y + 46 + 19 * len(righe)

testo(LEG_X, ly0 + 4, "OpenModuler — schema di montaggio", 20, anchor="start", peso="bold", px=True)
testo(LEG_X, ly0 + 26, "vista dall'alto, attraverso il pannello", 13, anchor="start", px=True, col="#666")
y = ly0 + 70
y = riga(y, None, "A1–A7  inserti di ottone M3 + viti del fondo", [
    "7 inserti a caldo: 4 nelle torrette d'angolo (A1–A4),",
    "3 nei pilastri dietro i footswitch (A5–A7).",
    "Si mettono da sotto, nella scocca, con il saldatore.",
    "Poi 7 viti M3 svasate da 8 mm (o 10 mm),",
    "da sotto il fondo, dentro gli stessi inserti."], "inserto")
y = riga(y, COL["vite_pcb"], "B1–B3  viti della PCB (3 × M3 da 8 mm)", [
    "Nei distanziali del fondo, senza inserti:",
    "la vite si fa il filetto nella plastica.",
    "Non usare le 10 mm: sono troppo lunghe.",
    "B1 sta sotto il Daisy: avvitala PRIMA del Daisy."])
y = riga(y, COL["vite_disp"], "C1–C3  viti della cornice display (3 × M3 svasate 8 mm)", [
    "Da sotto, nelle torrette del pannello, senza inserti.",
    "Stringi piano: tengono il modulo contro la finestra."])
y = riga(y, None, "Piedini (5, adesivi, Ø 10 mm)", [
    "Negli incavi sotto il fondo: 4 agli angoli,",
    "1 sotto il pilastro centrale."], "piede")
testo(LEG_X, y + 6, "Ordine di montaggio", 16, anchor="start", peso="bold", px=True)
passi = ["1. Inserti A1–A7 nella scocca (saldatore 220–240 °C)",
         "2. Display + cornice con le viti C1–C3",
         "3. Footswitch, encoder, LED, jack, presa 9V: dadi",
         "    (encoder KY-040 con i pin verso sinistra, verso il display)",
         "4. Vite B1, poi Daisy sulle strip, poi B2 e B3",
         "5. Cablaggio agli header della PCB",
         "6. Fondo con le 7 viti A, poi i piedini"]
for k, p in enumerate(passi):
    testo(LEG_X, y + 30 + 21 * k, p, 13.5, anchor="start", px=True)

svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{LARG:.0f}" height="{ALT:.0f}" '
       f'viewBox="0 0 {LARG:.0f} {ALT:.0f}" font-family="Helvetica, Arial, sans-serif">'
       f'<rect width="100%" height="100%" fill="white"/>' + "".join(el) + "</svg>")
out = os.path.join(QUI, "schema-montaggio.svg")
open(out, "w").write(svg)
print("scritto", out)
