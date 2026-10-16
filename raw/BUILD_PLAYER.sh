#!/bin/sh
# The move animation uses the run GIFs (player_pixellab_run*.gif); the old relaxed walk GIFs (player_pixellab_walk*.gif)
# are kept: swap the sources below to go back. RUN_FPS sets the cadence.
RUN_FPS=11
# attack_n is procedural: python3 tools/make_north_attack.py raw/player_pixellab_cloak_ref_n.gif raw/attack_n_frames --body 0,2,4,5,7,8
# Rebuilds assets/sprites/player_pixellab from raw GIFs. Run from the project root.
python3 tools/build_sheet.py player_pixellab --palette assets/palettes/gothic_base.json --frame-size 150x80 \
 --anim idle_e=raw/player_pixellab_idle_anim.gif,fps=5 --anim walk_e=raw/player_pixellab_run.gif,fps=$RUN_FPS \
 --anim attack_e=raw/player_pixellab_attack2.gif,fps=12,loop=0,frames=6+7+8+0 \
 --anim idle_s=raw/player_pixellab_idle_s.gif,fps=5 --anim walk_s=raw/player_pixellab_run_s.gif,fps=$RUN_FPS \
 --anim attack_s=raw/player_pixellab_attack_s.gif,fps=12,loop=0,frames=2+6+7+8 \
 --anim idle_n=raw/player_pixellab_idle_n.gif,fps=5 --anim walk_n=raw/player_pixellab_run_n.gif,fps=$RUN_FPS \
 --anim attack_n=raw/attack_n_frames,fps=14,loop=0
