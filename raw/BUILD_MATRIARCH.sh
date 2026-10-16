#!/bin/sh
# Rebuilds assets/sprites/drowned_matriarch from raw/matriarch. Run from the project root.
# GIF map (96x96): idle = 4 frames (g4 e, g6 s, g5 n); walk = 8 frames (g7 e, g0 s, g8 n); attack = 6 frames (g1 e, g3 s, g2 n).
M=raw/matriarch
python3 tools/extend_palette.py assets/palettes/gothic_base.json assets/palettes/gothic_matriarch.json gothic_matriarch \
 "gothic_base plus the Drowned Matriarch art's own colors. Matriarch enemy sheet only." $M/g?.gif
python3 tools/build_sheet.py drowned_matriarch --palette assets/palettes/gothic_matriarch.json --frame-size 96x96 \
 --anim idle_e=$M/g4.gif,fps=4 --anim idle_s=$M/g6.gif,fps=4 --anim idle_n=$M/g5.gif,fps=4 \
 --anim walk_e=$M/g7.gif,fps=9 --anim walk_s=$M/g0.gif,fps=9 --anim walk_n=$M/g8.gif,fps=9 \
 --anim attack_e=$M/g1.gif,fps=8,loop=0 --anim attack_s=$M/g3.gif,fps=8,loop=0 --anim attack_n=$M/g2.gif,fps=8,loop=0
