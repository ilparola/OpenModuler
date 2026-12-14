#!/usr/bin/env python3
"""Confronta la netlist esportata da KiCad con quella attesa (netlist-attesa.json)."""
import json, re, sys
t = open(sys.argv[1]).read()
got = {}
for blk in re.split(r'\n\t\t\(net\n', t)[1:]:
    name = re.search(r'\(name "([^"]+)"\)', blk).group(1).lstrip('/')
    nodes = re.findall(r'\(ref "([^"]+)"\)\s*\(pin "([^"]+)"\)', blk)
    got[name] = sorted(f"{r}.{p}" for r, p in nodes)
exp = {k: sorted(x for x in v if not x.startswith("#")) for k, v in json.load(open(sys.argv[2])).items()}
bad = [k for k in exp if got.get(k) != exp[k]]
for k in bad:
    print("DIFF", k, "atteso", exp[k], "trovato", got.get(k))
extra = {k: v for k, v in got.items() if k not in exp and not k.startswith("unconnected")}
print(f"reti attese {len(exp)} · trovate {len(got)} · diverse {len(bad)} · extra {list(extra)}")
sys.exit(1 if bad or extra else 0)
