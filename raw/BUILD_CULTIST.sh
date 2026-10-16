#!/bin/sh
# Rebuilds assets/sprites/cultist from raw/cultist (walk_{e,s,n}.gif, attack_{e,s,n}.gif). Run from the project root.
# Idle is the first two walk frames. West is the east art flipped in code.
C=raw/cultist
python3 tools/build_sheet.py cultist --palette assets/palettes/gothic_cultist.json --frame-size 80x80 \
 --anim idle_e=$C/walk_e.gif,fps=4,frames=0+1 --anim idle_s=$C/walk_s.gif,fps=4,frames=0+1 --anim idle_n=$C/walk_n.gif,fps=4,frames=0+1 \
 --anim walk_e=$C/walk_e.gif,fps=12 --anim walk_s=$C/walk_s.gif,fps=12 --anim walk_n=$C/walk_n.gif,fps=12 \
 --anim attack_e=$C/attack_e.gif,fps=8,loop=0 --anim attack_s=$C/attack_s.gif,fps=8,loop=0 --anim attack_n=$C/attack_n.gif,fps=8,loop=0
