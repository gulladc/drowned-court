#!/bin/sh
# Rebuilds assets/sprites/drowned_thing from raw/enemy (east, north, south). Run from the project root.
# East: rest_east + lunge_east poses and idle_frames; north/south: rest_/lunge_ poses and idle_<dir> frames (160x160
# generator canvases), all re-canvased to 176x176 with the baked-in floor shadow removed. West is east flipped in code.
# Cell is 192x136 so the north lunge's raised tentacles fit. Anchors are the feet pivot on the 176x176 canvas.
python3 tools/make_enemy_attack.py raw/enemy raw/enemy/attack_frames
python3 tools/make_enemy_attack.py raw/enemy raw/enemy/attack_north --facing north --idle-src raw/enemy/idle_north --idle-out raw/enemy/idle_north_frames
python3 tools/make_enemy_attack.py raw/enemy raw/enemy/attack_south --facing south --idle-src raw/enemy/idle_south --idle-out raw/enemy/idle_south_frames
python3 tools/build_sheet.py drowned_thing --palette assets/palettes/gothic_drowned.json --frame-size 192x136 \
 --anim idle_e=raw/enemy/idle_frames,fps=4,anchor=77:131 \
 --anim idle_s=raw/enemy/idle_south_frames,fps=4,anchor=88:136 \
 --anim idle_n=raw/enemy/idle_north_frames,fps=4,anchor=88:144 \
 --anim attack_e=raw/enemy/attack_frames,fps=10,loop=0,anchor=77:131 \
 --anim attack_s=raw/enemy/attack_south,fps=10,loop=0,anchor=88:136 \
 --anim attack_n=raw/enemy/attack_north,fps=10,loop=0,anchor=88:144
