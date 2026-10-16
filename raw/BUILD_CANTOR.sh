#!/bin/sh
# Rebuilds assets/sprites/drowned_cantor from raw/cantor. Run from the project root.
# idle = 4 frames (80x80 canvas), sing = 9 frames (68x68 canvas; feet anchored automatically). West = east flipped.
C=raw/cantor
python3 tools/extend_palette.py assets/palettes/gothic_drowned.json assets/palettes/gothic_cantor.json gothic_cantor \
 "gothic_drowned plus the Drowned Cantor art's own colors. Drowned Cantor sheet only." $C/*.gif
python3 tools/build_sheet.py drowned_cantor --palette assets/palettes/gothic_cantor.json --frame-size 80x80 \
 --anim idle_e=$C/idle_e.gif,fps=4 --anim idle_s=$C/idle_s.gif,fps=4 --anim idle_n=$C/idle_n.gif,fps=4 \
 --anim sing_e=$C/sing_e.gif,fps=8 --anim sing_s=$C/sing_s.gif,fps=8 --anim sing_n=$C/sing_n.gif,fps=8
