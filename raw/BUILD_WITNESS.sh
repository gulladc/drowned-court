#!/bin/sh
# Rebuilds assets/sprites/pale_watcher from raw/witness (64x64 GIFs). Run from the project root.
# idle = 4 frames, attack = 6 frames (arm raise; also the gaze charge pose). West is east flipped in code.
W=raw/witness
python3 tools/extend_palette.py assets/palettes/gothic_drowned.json assets/palettes/gothic_witness.json gothic_witness \
 "gothic_drowned plus the Pale Watcher art's own colors. Pale Watcher sheet only." $W/*.gif
python3 tools/build_sheet.py pale_watcher --palette assets/palettes/gothic_witness.json --frame-size 64x64 \
 --anim idle_e=$W/idle_e.gif,fps=4 --anim idle_s=$W/idle_s.gif,fps=4 --anim idle_n=$W/idle_n.gif,fps=4 \
 --anim attack_e=$W/attack_e.gif,fps=3.75,loop=0 --anim attack_s=$W/attack_s.gif,fps=3.75,loop=0 \
 --anim attack_n=$W/attack_n.gif,fps=3.75,loop=0
