#!/bin/sh
# Rebuilds assets/sprites/tentacle_pup from raw/pup (walk_{e,s,n}.gif, attack_{e,s,n}.gif). Run from the project root.
# Idle is the first walk frame held. West is the east art flipped in code.
P=raw/pup
python3 tools/build_sheet.py tentacle_pup --palette assets/palettes/gothic_pup.json --frame-size 64x64 \
 --anim idle_e=$P/walk_e.gif,fps=2,frames=0 --anim idle_s=$P/walk_s.gif,fps=2,frames=0 --anim idle_n=$P/walk_n.gif,fps=2,frames=0 \
 --anim walk_e=$P/walk_e.gif,fps=14 --anim walk_s=$P/walk_s.gif,fps=14 --anim walk_n=$P/walk_n.gif,fps=14 \
 --anim attack_e=$P/attack_e.gif,fps=12,loop=0 --anim attack_s=$P/attack_s.gif,fps=12,loop=0 --anim attack_n=$P/attack_n.gif,fps=12,loop=0
