# The Drowned Court: working rules for AI sessions

Read `docs/GAME_DESIGN.md` first. It is the source of truth for design. Update it when a decision changes.

## Project

- Godot 4.3+ (Forward+). GDScript with static typing everywhere practical.
- Pixel-art HD-2D: 2D sprites in a 3D scene, fixed tilted camera (~50 degrees), real lights, fog, depth of field.
- Run-based action roguelite. Hooks: sanity (core), manor hub (meta), pacts (in-run upgrades).

## Rules

- Input goes through the action map only (`scripts/input_setup.gd`). No raw keys or buttons in gameplay code.
  UI must be navigable with a controller. `input_setup.gd` binds pad A/B to `ui_accept`/`ui_cancel` explicitly, because the
  built-in UI actions came without them (pad A could not confirm a pact). Test pad input headlessly by pushing a
  pressed + released `InputEventJoypadButton` with `root.push_input` while the menu is open.
- Content is data-driven: enemies, pacts, items live in JSON or Godot resources, not hardcoded.
- Every sprite sheet has a JSON file next to it (frame size, animations, fps, loop). Code reads the JSON.
- All art goes through `tools/pixel_import.py` and must pass `--check` against `assets/palettes/gothic_base.json`.
- One locked palette per biome. Do not introduce colors outside it. `gothic_drowned.json` extends the base with slate/plum/wart tones plus the Drowned Thing art's own colors and is used for Drowned enemy sheets only (player stays on `gothic_base`). `gothic_cultist.json` (base + the cultist art's colors) is for the cultist sheet only; `gothic_witness.json` and `gothic_cantor.json` for the two Witnesses, `gothic_matriarch.json` and `gothic_pup.json` likewise for the boss and the Tentacle Pup (both built with `tools/extend_palette.py`). Exception: unlit VFX art in `assets/vfx/` (e.g. the telegraph seal, the potion pickup) may keep its own saturated accent colors, because palette-snapping washed them out. The title screen art in `assets/ui/` (PixelLab key art and pixel-rendered lettering) also keeps its own colors.
- Keep the project runnable at the end of every session. Commit after every working change.

## Commands

```
python3 tools/make_placeholder_art.py                      # regenerate placeholder art
python3 tools/build_sheet.py NAME --palette assets/palettes/gothic_base.json --frame-size 80x64 \
	--anim idle=raw/idle.png,fps=4 --anim walk=raw/walk.gif,fps=9   # build a sheet + JSON from GIF/PNG/folder sources
python3 tools/make_north_attack.py BODY.gif OUT_DIR --body 0,2,4,5,7,8   # player north attack (see raw/BUILD_PLAYER.sh)
sh raw/BUILD_PLAYER.sh; sh raw/BUILD_ENEMY.sh; sh raw/BUILD_CULTIST.sh; sh raw/BUILD_BATS.sh; sh raw/BUILD_MATRIARCH.sh; sh raw/BUILD_PUP.sh; sh raw/BUILD_WITNESS.sh; sh raw/BUILD_CANTOR.sh              # rebuild player / enemy sheets from raw art
python3 tools/make_vfx_strip.py raw/x.gif NAME --fps 7         # unlit VFX strip + JSON into assets/vfx (Hollow crescent wave)
python3 tools/repair_blade.py in.png out.png --extend N     # regrow a truncated sword blade tip
python3 tools/make_placeholder_sfx.py                      # regenerate placeholder sound effects
python3 -m unittest discover -s tests                      # pipeline tests
python3 tools/balance/run_batch.py --runs 30 --pact all --out balance/pacts.jsonl   # bot balance runs, see docs/BALANCE.md
godot --headless --path . --fixed-fps 60 -s tools/lane_sim.gd   # Matriarch lane stare: standing in it costs sanity, stepping out does not
godot --headless --path . --fixed-fps 60 -s tools/potion_sim.gd   # a dropped potion expires after POTION_LIFETIME
godot --headless --path . --fixed-fps 60 -s tools/manor_sim.gd    # Manor save, perks, pact unlocks, coin banking (docs/MANOR.md)
godot --headless --path . --fixed-fps 60 -s tools/ability_sim.gd  # Blood gain/decay, Wave of Blood, Blood Plague (docs/ABILITIES.md)
godot --headless --path . --fixed-fps 60 -s tools/shop_sim.gd     # the butler's shop: prices, stock, buffs, banking, pact reroll
godot --path . -s tools/ability_shots.gd -- /path/prefix          # screenshots of the ability HUD, clot, infection, wave (needs a renderer)
python3 tools/make_manor_assets.py                         # cut raw/manor PixelLab art into Manor tiles, props, decals (docs/MANOR_ART.md)
godot --path . -s tools/room_shots.gd -- /path/prefix 1 pool   # a run room (index, optional shape) from its corners: size, shape, camera
python3 tools/make_coin.py                                 # redraw the placeholder coin pickup
gdparse scripts/*.gd && gdlint scripts                     # GDScript syntax and style (pip install gdtoolkit)
godot --path . --import                                    # import assets (first time / after adding files)
godot --path . -- --shot=/tmp/shot.png                     # capture a screenshot of the main scene
```

## Feedback loop

You cannot judge visuals by reading code. Capture a screenshot, look at it, then change things.
`--headless` cannot render; use a real display or Xvfb for screenshots.

## Status

Phase 0 (style test) is done: the user ran it and the look is approved (pixel HD-2D, real art for player in four directions, the Drowned Thing, floor, wall). Known open item: the torch-light block seen once, not reproducible. Phase 1 combat slice is done and playtested by the user: main scene is `scenes/slice.tscn`, see `docs/PHASE1.md` (includes pause, death screen and placeholder SFX from `tools/make_placeholder_sfx.py`). Phase 2 (run structure) is built but untested in Godot: see `docs/PHASE2.md`; the boss now has real art and a seal-plus-melee attack set (see the boss section there). Phase 3 (sanity) first pass is built (loads and runs headless in Godot 4.3 without script errors; visuals still unverified): see `docs/SANITY.md` (meter with accelerating loss, thresholds, mood shifts, Pale Watcher and Drowned Cantor Witnesses with real art, shrines, hallucinations; the 0-sanity final stand is the Hollow Self boss fight, see docs/SANITY.md). Phase 4 (the Manor) first build is done: save file, Coin, see `docs/MANOR.md`. The Manor is one open floor plan (`data/manor_layout.json`, `scripts/manor_map.gd`: rooms open off the great hall, stairs down to the Crypt and the cellar, following camera, walls between rooms fade while you are in the room they hide). Blood and the two starter abilities (Blood Plague, Wave of Blood) are built (0.6.1-0.6.3: globe HUD, Blood drains in combat, Blood Plague is a hold-to-aim skill shot),
see `docs/ABILITIES.md`. The Training Yard room, its Blood Basin loadout picker and the three abilities it teaches (Feral Thirst, Blood Price,
Hemorrhage) are built (`docs/MANOR.md`, `docs/ABILITIES.md`). The butler's shop in the Sanctum (spend, bank or keep coin; pact
reroll) and the Servants' Quarters that improve it are built (`docs/MANOR.md`). Run rooms are bigger than the screen and take random shapes (pits, masonry notches): see `docs/PHASE2.md`. Data lives in `data/`. `docs/STYLE_TEST.md` has the asset pipeline notes.

## Title screen

`scenes/title.tscn` (`scripts/title_screen.gd`) is the main scene: PixelLab key art, the game's name and a blinking
"Press Start". Start, confirm, attack, dash or interact fades to the Manor. The art is drawn at its native 344x192 on a
stage scaled by a whole number (4x at 1280x720) and centred, so pixels stay square and the edges crop slightly.
`python3 tools/make_title_screen.py` rebuilds `assets/ui/title_*.png`, `assets/ui/press_start.png` and the README banner
`docs/title.png` from `raw/title/pixellab_title.png`. Lettering: UnifrakturCook (title) and Grenze Gotisch ("Press Start"),
both SIL Open Font License, in `tools/fonts/`, rendered without anti-aliasing at native size.

## Local Windows machine

The project now lives on the user's Windows 11 PC and runs on **Godot 4.7.2** (the sandbox used 4.3; the editor has already
added `.uid` files and new `.import` keys, so commit those). There is no `godot` on PATH; wherever the commands say `godot`, use:

```
"/c/Users/david/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"   # Git Bash
& "C:\Users\david\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" # PowerShell
```

Use the `_console.exe` for headless runs and sims (it prints to the terminal); the plain `.exe` is the editor.
Python is 3.14 (`python`, `python3` and `py` all work). Pipeline deps: `python -m pip install numpy pillow scipy gdtoolkit`.
Run the `raw/BUILD_*.sh` scripts from Git Bash. `.gitattributes` keeps LF line endings so they survive `core.autocrlf`.
The `drowned-court/` subfolder is an old copy from the move. It is git-ignored and Godot skips it, so it can be deleted.

## Headless Godot check

Godot 4.3 can be downloaded from GitHub releases and run here. `godot --headless --path . --import` catches parse/type errors that gdlint misses (e.g. `:=` inferred from a Variant: type such variables explicitly). `godot --headless --path . --quit-after 900` runs the main scene; ignore the `mesh_get_surface_count` dummy-renderer noise. It cannot judge visuals.

## Rendering check (software Vulkan)

Real rendering works in the sandbox: `apt-get install -y mesa-vulkan-drivers libvulkan1`, then run Godot under Xvfb with
`VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver vulkan ...`.
It is slow (long frames) but shows what the game actually looks like. `-- --shot=/tmp/shot.png` captures the main scene;
`tools/gaze_shots.gd` (run with `-s tools/gaze_shots.gd -- /tmp/gaze`) forces Witness stares and saves screenshots.
Launch it from a script file (not a command line containing the script name) so `pkill -f` cannot hit your own shell.
