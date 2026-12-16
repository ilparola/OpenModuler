#!/bin/sh
# Rigenera STL e anteprime PNG. Uso: sh anteprime.sh   (dalla cartella enclosure/)
set -e
cd "$(dirname "$0")"
OS=${OPENSCAD:-openscad}
mkdir -p stl anteprime
for p in scocca scritte fondo cornice_display; do
  $OS -o stl/openmoduler-$p.stl --export-format binstl -D "parte=\"$p\"" openmoduler.scad
done
img() { $OS -o anteprime/$1.png --imgsize=1400,1000 --viewall --autocenter --colorscheme=Tomorrow \
        --camera=0,0,0,$3,0 -D "parte=\"$2\"" $4 openmoduler.scad; }
img assemblato      assemblato      55,0,20
img retro           assemblato      60,0,200
img sezione         sezione         75,0,80
img esploso         esploso         65,0,30
img esploso_sotto   esploso         120,0,30
img scocca_interno  scocca          40,0,20  "-D mostra_componenti=false"
img fondo           fondo           50,0,20
img cornice_display cornice_display 40,0,20
img dall_alto       assemblato      0,0,0
img montaggio_1     montaggio       115,0,330
img montaggio_2     montaggio       110,0,210
python3 schema_montaggio.py
