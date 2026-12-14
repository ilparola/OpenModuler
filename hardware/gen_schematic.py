#!/usr/bin/env python3
"""Genera il progetto KiCad 10 di OpenModuler rev A: librerie locali, tabelle librerie, schema.

Lo schema usa ETICHETTE DI RETE su ogni pin (niente fili disegnati): leggibile, verificabile con ERC,
e la netlist è definita in un unico posto (PARTS qui sotto).

Esegui:  python3 hardware/gen_schematic.py   poi   kicad-cli sch erc hardware/openmoduler.kicad_sch
"""
import json, re, shutil, uuid
from pathlib import Path

HW = Path(__file__).resolve().parent
KSYM = Path("/Applications/KiCad/KiCad.app/Contents/SharedSupport/symbols")
JLC = Path.home() / "Documents/KiCad/9.0/3rdparty/jlc_mcp"
PROJECT = "openmoduler"

# ------------------------------------------------------------------ librerie locali
LIB = HW / "lib"
def copy_libs():
    LIB.mkdir(exist_ok=True)
    if not JLC.exists():  # senza la libreria JLC locale bastano i simboli gia' in hardware/lib
        return
    for f in (JLC / "symbols").glob("*.kicad_sym"):
        shutil.copy(f, LIB / f.name)
    if (LIB / "JLC-MCP.pretty").exists():
        shutil.rmtree(LIB / "JLC-MCP.pretty")
    shutil.copytree(JLC / "footprints/JLC-MCP.pretty", LIB / "JLC-MCP.pretty")
    if (JLC / "3dmodels").exists():
        if (LIB / "3dmodels").exists():
            shutil.rmtree(LIB / "3dmodels")
        shutil.copytree(JLC / "3dmodels", LIB / "3dmodels")
    # solo le librerie usate dallo schema: sono le uniche pubblicate nel repository (vedi .gitignore)
    syms = sorted({p["lib_id"].split(":")[0] for p in PARTS if p["lib_id"].startswith("JLC-MCP-")})
    (HW / "sym-lib-table").write_text("(sym_lib_table\n  (version 7)\n" + "".join(
        f'  (lib (name "{s}")(type "KiCad")(uri "${{KIPRJMOD}}/lib/{s}.kicad_sym")(options "")(descr "JLC MCP"))\n' for s in syms) + ")\n")
    std_sym = ["Device", "Connector_Generic", "Amplifier_Operational", "power"]
    std_fp = ["Resistor_SMD", "Capacitor_SMD", "Connector_PinHeader_2.54mm", "Connector_PinSocket_2.54mm", "Package_SO", "MountingHole"]
    (HW / "sym-lib-table").write_text("(sym_lib_table\n  (version 7)\n" + "".join(
        f'  (lib (name "{s}")(type "KiCad")(uri "${{KIPRJMOD}}/lib/{s}.kicad_sym")(options "")(descr "JLC MCP"))\n' for s in syms) + "".join(
        f'  (lib (name "{s}")(type "KiCad")(uri "${{KICAD10_SYMBOL_DIR}}/{s}.kicad_sym")(options "")(descr "KiCad std"))\n' for s in std_sym) + ")\n")
    (HW / "fp-lib-table").write_text('(fp_lib_table\n  (version 7)\n  (lib (name "JLC-MCP")(type "KiCad")(uri "${KIPRJMOD}/lib/JLC-MCP.pretty")(options "")(descr "JLC MCP"))\n' + "".join(
        f'  (lib (name "{s}")(type "KiCad")(uri "${{KICAD10_FOOTPRINT_DIR}}/{s}.pretty")(options "")(descr "KiCad std"))\n' for s in std_fp) + ")\n")
    # i footprint JLC puntano ai modelli 3D con percorsi assoluti: rendili relativi al progetto
    for f in (LIB / "JLC-MCP.pretty").glob("*.kicad_mod"):
        t = f.read_text()
        t2 = re.sub(r'\(model "[^"]*?/3dmodels/', '(model "${KIPRJMOD}/lib/3dmodels/', t)
        if t2 != t:
            f.write_text(t2)


def sym_block(lib_file: Path, name: str) -> str:
    t = lib_file.read_text()
    i = t.find(f'(symbol "{name}"')
    assert i >= 0, f"simbolo {name} non trovato in {lib_file}"
    d = 0
    for j in range(i, len(t)):
        if t[j] == "(":
            d += 1
        elif t[j] == ")":
            d -= 1
            if d == 0:
                return t[i:j + 1]


def lib_path(lib: str) -> Path:
    return (LIB / f"{lib}.kicad_sym") if lib.startswith("JLC-MCP") else (KSYM / f"{lib}.kicad_sym")


PIN_RE = re.compile(r'\(pin (\w+) \w+\s*\(at ([-\d.]+) ([-\d.]+) (\d+)\).*?\(name "([^"]*)".*?\(number "([^"]*)"', re.S)


def pins_of(block: str, base: str):
    """{numero: (x, y, angolo, unit)} letti dalle sotto-unità del simbolo."""
    out = {}
    for m in re.finditer(r'\(symbol "' + re.escape(base) + r'_(\d+)_(\d+)"', block):
        unit = int(m.group(1))
        # estrai la sotto-unità
        i = m.start(); d = 0
        for j in range(i, len(block)):
            if block[j] == "(":
                d += 1
            elif block[j] == ")":
                d -= 1
                if d == 0:
                    break
        sub = block[i:j + 1]
        for p in PIN_RE.finditer(sub):
            out[p.group(6)] = (float(p.group(2)), float(p.group(3)), int(p.group(4)), unit)
    return out


# ------------------------------------------------------------------ footprint e codici
R0603 = "Resistor_SMD:R_0603_1608Metric"
C0603 = "Capacitor_SMD:C_0603_1608Metric"
C0805 = "Capacitor_SMD:C_0805_2012Metric"
LCSC_R = {"1M": "C22935", "10k": "C25804", "100R": "C22775", "3k3": "C22978", "4k7": "C23162",
          "100k": "C25803", "10R": "C22859", "1k": "C21190", "220R": "C22962"}
HDR = "Connector_PinHeader_2.54mm:PinHeader_1x{n:02d}_P2.54mm_Vertical"
SOCK20 = "Connector_PinSocket_2.54mm:PinSocket_1x20_P2.54mm_Vertical"

PARTS = []   # (ref, lib_id, value, footprint, lcsc, {pin: net}, (x, y), note)


def P(ref, lib_id, value, fp, lcsc, nets, at):
    PARTS.append(dict(ref=ref, lib_id=lib_id, value=value, fp=fp, lcsc=lcsc, nets=nets, at=at))


def R(ref, val, a, b, at):
    P(ref, "Device:R", val.replace("R", "Ω") if val.endswith("R") else val, R0603, LCSC_R[val], {"1": a, "2": b}, at)


def C(ref, val, a, b, at, fp=C0603, lcsc=None):
    P(ref, "Device:C", val, fp, lcsc, {"1": a, "2": b}, at)


def CP(ref, a, b, at):  # 100uF 25V elettrolitico SMD, pad 1 = +
    P(ref, "Device:C_Polarized", "100uF 25V", "JLC-MCP:CAP-SMD_BD6.3-L6.6-W6.6-LS7.2-FD", "C2836443", {"1": a, "2": b}, at)


def HDRN(ref, title, nets, at):
    n = len(nets)
    P(ref, f"Connector_Generic:Conn_01x{n:02d}", title, HDR.format(n=n), None, {str(i + 1): v for i, v in enumerate(nets)}, at)


X = lambda c: 25.4 + c * 30.48   # noqa: E731  colonne a passo 30.48 mm
Y = lambda r: 30.48 + r * 20.32  # noqa: E731

# ---- alimentazione (colonna 0)
HDRN("J1", "PWR 9V", ["DCIN", "GND"], (X(0), Y(0)))
P("D1", "JLC-MCP-Diodes:SS14", "SS14", "JLC-MCP:SMA_L4.2-W2.6-LS5.0-RD_1", "C2480", {"2": "DCIN", "1": "V9"}, (X(0), Y(1) + 5.08))
CP("C1", "V9", "GND", (X(0), Y(2) + 5.08))
C("C2", "100nF", "V9", "GND", (X(0), Y(3) + 5.08), lcsc="C14663")
R("R1", "10R", "V9", "V9A", (X(0), Y(4) + 5.08))
CP("C3", "V9A", "GND", (X(0), Y(5) + 5.08))
C("C4", "100nF", "V9A", "GND", (X(0), Y(6) + 5.08), lcsc="C14663")

# ---- bias 4.5 V (colonna 1)
R("R2", "10k", "V9A", "AREF", (X(1), Y(0) + 5.08))
R("R3", "10k", "AREF", "GND", (X(1), Y(1) + 5.08))
C("C5", "10uF", "AREF", "GND", (X(1), Y(2) + 5.08), fp=C0805, lcsc="C15850")
CP("C6", "AREF", "GND", (X(1), Y(3) + 5.08))
C("C7", "100nF", "AREF", "GND", (X(1), Y(4) + 5.08), lcsc="C14663")
P("#FLG01", "power:PWR_FLAG", "PWR_FLAG", "", None, {"1": "V9A"}, (X(1), Y(5) + 5.08))
P("#FLG02", "power:PWR_FLAG", "PWR_FLAG", "", None, {"1": "GND"}, (X(1), Y(6) + 5.08))

# ---- ingresso strumento (datasheet Seed3 fig. 3.4) colonne 2-4
R("R4", "1M", "BUF_IN", "PD_MID", (X(2), Y(0) + 5.08))
R("R5", "1M", "PD_MID", "GND", (X(2), Y(1) + 5.08))
# 100nF e non 10uF (datasheet): con il pull-down da 2 MΩ, 10uF impiegherebbe ~30 s a stabilizzarsi
C("C8", "100nF", "BUF_IN", "N1", (X(2), Y(2) + 5.08), fp=C0805, lcsc="C49678")
R("R6", "1M", "N1", "AREF", (X(2), Y(3) + 5.08))
R("R7", "100R", "N1", "N2", (X(2), Y(4) + 5.08))
C("C9", "100pF", "N2", "GND", (X(2), Y(5) + 5.08), lcsc="C14858")
UA = "Amplifier_Operational:LM2904"
P("U1", UA, "OPA1652AIDR", "Package_SO:SOIC-8_3.9x4.9mm_P1.27mm", "C30025",
  {"1": "BUF", "2": "BUF", "3": "N2", "5": "AREF", "6": "NEG", "7": "INV", "4": "GND", "8": "V9A"}, (X(3), Y(0) + 5.08))
C("C14", "100nF", "V9A", "GND", (X(3), Y(6) + 5.08), lcsc="C14663")
R("R8", "3k3", "BUF", "N3", (X(4), Y(0) + 5.08))
C("C10", "1nF C0G", "N3", "GND", (X(4), Y(1) + 5.08), lcsc="C106246")
R("R9", "4k7", "N3", "GND", (X(4), Y(2) + 5.08))
C("C11", "10uF", "N3", "N4", (X(4), Y(3) + 5.08), fp=C0805, lcsc="C15850")
R("R10", "10k", "N4", "NEG", (X(4), Y(4) + 5.08))
R("R11", "10k", "NEG", "INV", (X(4), Y(5) + 5.08))
C("C12", "330pF", "NEG", "INV", (X(4), Y(6) + 5.08), lcsc="C1664")
R("R12", "100R", "INV", "AIN", (X(5), Y(0) + 5.08))
C("C13", "33nF C0G", "AIN", "GND", (X(5), Y(1) + 5.08), fp="JLC-MCP:C1206", lcsc="C2443230")

# ---- uscita passiva (colonna 5)
C("C15", "10uF", "DOUT", "O1", (X(5), Y(2) + 5.08), fp=C0805, lcsc="C15850")
R("R13", "100R", "O1", "FX_OUT", (X(5), Y(3) + 5.08))
R("R14", "100k", "FX_OUT", "GND", (X(5), Y(4) + 5.08))

# ---- relè di bypass (colonna 6-7). G6K-2F: 1=bobina+, 8=bobina-, 3/6=COM, 2/7=NC, 4/5=NO
P("K1", "JLC-MCP-Misc:G6K-2F-Y-DC5", "G6K-2F-Y DC5", "JLC-MCP:RELAY-SMD_G6K-2F-X-XX", "C47190",
  {"1": "COIL_P", "8": "COIL_N", "3": "OUT_TIP", "2": "IN_TIP", "4": "FX_OUT",
   "6": "IN_TIP", "5": "BUF_IN", "7": None}, (X(6) + 10.16, Y(1)))
P("D2", "JLC-MCP-Diodes:1N4148W_C81598", "1N4148W", "JLC-MCP:SOD-123F_L2.7-W1.6-LS3.8-RD", "C81598",
  {"1": "COIL_P", "2": "COIL_N"}, (X(6), Y(3) + 5.08))
R("R15", "100R", "V9", "CR_MID", (X(6), Y(4) + 5.08))
R("R16", "100R", "CR_MID", "COIL_P", (X(6), Y(5) + 5.08))
P("Q1", "JLC-MCP-Transistors:MMBT3904-C20526", "MMBT3904", "JLC-MCP:SOT-23-3_L2.9-W1.3-P1.90-LS2.4-BR", "C20526",
  {"1": "QB", "2": "GND", "3": "COIL_N"}, (X(7), Y(3) + 5.08))
R("R17", "1k", "RLY", "QB", (X(7), Y(4) + 5.08))
R("R18", "100k", "QB", "GND", (X(7), Y(5) + 5.08))
R("R19", "220R", "LED_R", "LED_A", (X(7), Y(6) + 5.08))

# ---- connettori verso l'esterno (colonna 8)
HDRN("J2", "IN", ["IN_TIP", "GND"], (X(8), Y(0)))
HDRN("J3", "OUT L", ["OUT_TIP", "GND"], (X(8), Y(1)))
HDRN("J4", "FS1 BYPASS", ["FS", "GND"], (X(8), Y(2)))
HDRN("J5", "LED", ["LED_A", "GND"], (X(8), Y(3)))
HDRN("J6", "ENC A-C-B-SW-SW-3V3", ["ENC_A", "GND", "ENC_B", "ENC_SW", "GND", "3V3"], (X(8), Y(4)))
HDRN("J7", "DISPLAY", ["3V3", "GND", "SCK", "MOSI", "DC", "CS", "RST", "BLK"], (X(8), Y(6)))

# ---- uscita R (stereo) + secondo relè di bypass (colonne 12-13)
# K2: in bypass porta il segnale pulito anche su OUT R (due amplificatori: nessuno resta muto)
C("C16", "10uF", "DOUT_R", "O1R", (X(12), Y(0) + 5.08), fp=C0805, lcsc="C15850")
R("R22", "100R", "O1R", "FX_OUT_R", (X(12), Y(1) + 5.08))
R("R23", "100k", "FX_OUT_R", "GND", (X(12), Y(2) + 5.08))
P("K2", "JLC-MCP-Misc:G6K-2F-Y-DC5", "G6K-2F-Y DC5", "JLC-MCP:RELAY-SMD_G6K-2F-X-XX", "C47190",
  {"1": "COIL2_P", "8": "COIL_N", "3": "OUTR_TIP", "2": "IN_TIP", "4": "FX_OUT_R",
   "6": None, "7": None, "5": None}, (X(13) + 10.16, Y(1)))
P("D3", "JLC-MCP-Diodes:1N4148W_C81598", "1N4148W", "JLC-MCP:SOD-123F_L2.7-W1.6-LS3.8-RD", "C81598",
  {"1": "COIL2_P", "2": "COIL_N"}, (X(12), Y(3) + 5.08))
R("R20", "100R", "V9", "CR2_MID", (X(12), Y(4) + 5.08))
R("R21", "100R", "CR2_MID", "COIL2_P", (X(12), Y(5) + 5.08))
HDRN("J10", "OUT R", ["OUTR_TIP", "GND"], (X(13), Y(4)))
HDRN("J11", "FS2 NEXT-PREV", ["FS2", "GND"], (X(13), Y(5)))

# ---- Daisy Seed3 su due strip femmina (colonna 9-10). Pin fisici 1-20 e 21-40.
DAISY = {3: "RST", 4: "BLK", 5: "FS", 6: "FS2", 7: "RLY", 8: "CS", 9: "SCK", 10: "DC", 11: "MOSI",
         16: "AIN", 18: "DOUT", 19: "DOUT_R", 20: "GND", 22: "ENC_A", 23: "ENC_B", 24: "ENC_SW",
         35: "LED_R", 38: "3V3", 39: "V9", 40: "GND"}
P("J8", "Connector_Generic:Conn_01x20", "Daisy pin 1-20", SOCK20, None,
  {str(i): DAISY.get(i) for i in range(1, 21)}, (X(9) + 10.16, Y(2)))
P("J9", "Connector_Generic:Conn_01x20", "Daisy pin 21-40", SOCK20, None,
  {str(i): DAISY.get(i + 20) for i in range(1, 21)}, (X(10) + 20.32, Y(2)))

# ================================================================== scrittura
def U():
    return str(uuid.uuid4())


def q(s):
    return '"' + s.replace('"', '\\"') + '"'


def main():
    copy_libs()
    root_uuid = U()
    libsyms, pins_cache = {}, {}
    for p in PARTS:
        lid = p["lib_id"]
        if lid not in libsyms:
            lib, name = lid.split(":")
            b = sym_block(lib_path(lib), name)
            pins_cache[lid] = pins_of(b, name)
            libsyms[lid] = b.replace(f'(symbol "{name}"', f'(symbol "{lid}"', 1)
    out = [f'(kicad_sch (version 20250114) (generator "openmoduler-gen") (generator_version "10.0") (uuid "{root_uuid}") (paper "A1")',
           '(title_block (title "OpenModuler rev A") (company "OpenModuler") (comment 1 "Generato da hardware/gen_schematic.py — non modificare a mano: modifica lo script"))',
           "(lib_symbols", *libsyms.values(), ")"]
    nets = {}
    for p in PARTS:
        lid = p["lib_id"]; x0, y0 = p["at"]
        units = sorted({u for (_, _, _, u) in pins_cache[lid].values()} or {1})
        multi = len(units) > 1 and lid.startswith("Amplifier")
        for k, unit in enumerate(units if multi else [1]):
            ux, uy = (x0 + 0 * k, y0 + 20.32 * k) if multi else (x0, y0)
            props = [("Reference", p["ref"]), ("Value", p["value"]), ("Footprint", p["fp"]), ("Datasheet", "")]
            if p["lcsc"]:
                props.append(("LCSC", p["lcsc"]))
            ptxt = "".join(
                f'(property {q(k_)} {q(v)} (at {ux + 2.54:.2f} {uy - 6.35 + 2.0 * i:.2f} 0) (effects (font (size 1.27 1.27)) (justify left){" (hide yes)" if k_ in ("Footprint", "Datasheet", "LCSC") else ""}))'
                for i, (k_, v) in enumerate(props))
            ppins = "".join(f'(pin {q(n)} (uuid "{U()}"))' for n, (_, _, _, u) in pins_cache[lid].items() if (not multi or u == unit))
            out.append(f'(symbol (lib_id {q(lid)}) (at {ux:.2f} {uy:.2f} 0) (unit {unit}) (exclude_from_sim no) (in_bom {"no" if p["ref"].startswith("#") else "yes"}) (on_board {"no" if p["ref"].startswith("#") else "yes"}) (dnp no) (uuid "{U()}") {ptxt} {ppins} '
                       f'(instances (project {q(PROJECT)} (path "/{root_uuid}" (reference {q(p["ref"])}) (unit {unit})))))')
            # etichette sui pin
            for num, (px, py, ang, u) in pins_cache[lid].items():
                if multi and u != unit:
                    continue
                ax, ay = round(ux + px, 2), round(uy - py, 2)
                net = p["nets"].get(num, "__missing__")
                if net == "__missing__":
                    raise SystemExit(f"{p['ref']} pin {num}: rete non definita")
                if net is None:
                    out.append(f'(no_connect (at {ax} {ay}) (uuid "{U()}"))')
                    continue
                nets.setdefault(net, []).append(f"{p['ref']}.{num}")
                outward = (ang + 180) % 360
                just = {0: "left", 180: "right", 90: "left", 270: "right"}[outward]
                out.append(f'(label {q(net)} (at {ax} {ay} {outward}) (fields_autoplaced yes) (effects (font (size 1.27 1.27)) (justify {just} bottom)) (uuid "{U()}"))')
    # nota
    out.append(f'(text "OpenModuler rev A — ingresso strumento (Seed3 fig. 3.4, OPA1652), bias 4.5V, uscita passiva, true bypass a relè G6K-2F (1=coil+, 8=coil-, 3/6 COM, 2/7 NC, 4/5 NO).\\nI pin con la stessa etichetta sono collegati. Generato da hardware/gen_schematic.py" (exclude_from_sim no) (at 25.4 15.24 0) (effects (font (size 2 2)) (justify left bottom)) (uuid "{U()}"))')
    out.append('(sheet_instances (path "/" (page "1")))')
    out.append(")")
    (HW / f"{PROJECT}.kicad_sch").write_text("\n".join(out))
    pro = HW / f"{PROJECT}.kicad_pro"
    if not pro.exists():
        pro.write_text(json.dumps({"meta": {"filename": f"{PROJECT}.kicad_pro", "version": 3}}, indent=2))
    # riepilogo reti
    single = {n: v for n, v in nets.items() if len(v) < 2}
    print(f"{len(PARTS)} componenti, {len(nets)} reti")
    if single:
        print("ATTENZIONE reti con un solo pin:", single)
    (HW / "netlist-attesa.json").write_text(json.dumps(nets, indent=1, sort_keys=True))


if __name__ == "__main__":
    main()
