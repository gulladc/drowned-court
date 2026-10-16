# Phase 0: Style Test

Goal: prove the pixel-art HD-2D look and the asset pipeline before writing any game code.

**Status: PASSED.** The user ran the scene with real art and approved the look. Open item: the torch-light block
(see bottom) could not be reproduced.

## Run it

1. Install Godot 4.3 or newer (standard build, not .NET). Forward+ renderer is required (fog and depth of field).
2. Open this folder as a project (`project.godot`). Let it import assets on first open.
3. Press F5. The main scene is `scenes/style_test.tscn`.

Command line (also the AI feedback loop; needs a display or Xvfb, `--headless` cannot render):

```
godot --path . --import                       # first time only, imports assets
godot --path . -- --shot=/tmp/style_test.png  # waits 1.5s, saves a screenshot, quits
```

Controls: WASD or left stick to move, J / left click / X to attack.
Debug toggles: F1 depth of field, F2 fog, F3 candle lights, F4 vignette, F5 bloom, F12 screenshot.
Toggling effects off one at a time is the fastest way to see what each one contributes.

## What to judge

- [ ] Does the room feel like a place (light pools, shadows from pillars and sprites, fog catching candle light)?
- [ ] Do the sprites sit in the world, or look pasted on? (Check that each shadow starts at the sprite's feet.)
- [ ] Is the tilt-shift depth of field pleasant, or muddy? (F1 on/off.)
- [ ] Does the sprite lean angle look right? Tune `SPRITE_LEAN_DEG`.
- [ ] Do nearest-neighbor pixels stay crisp when moving (no shimmer on tile edges)?
- [ ] Do the player walk and attack animations read clearly at game size?
- [ ] Frame rate acceptable? (Expect trouble first from shadowed omni lights: 5 candles + enemy glow.)

Tuning knobs are constants at the top of `scripts/style_test.gd` (camera tilt, distance, FOV, sprite lean)
plus the environment and DoF values in `_build_environment()` and `_build_camera()`.

## Known weak spots to expect

- Placeholder art is deliberately rough. Judge lighting and pipeline, not the drawings.
- Sprites are lit by their flat normals. If they look flat under light, the fix is generating normal maps
  (or a cheap fake: a tinted rim light shader) in a later phase.
- Walls are plain boxes with triplanar brick. Real room art comes after the pipeline is proven.

## Real asset spec

Replace the placeholders with real sheets that follow the same layout. Each sheet is a PNG plus a JSON file
next to it (see `assets/sprites/player.json`):

| Asset | Frame size | Animations (row order) |
|---|---|---|
| Player | 48x64 | idle (4f), walk (6f), attack (6f) |
| Drowned Thing (enemy) | 64x64 | idle (4f), attack (4f) |
| Tileset | 32x32 cells, one row | floor x5, wall brick x2, rubble |

Rules for every sprite: side view facing right, feet at the bottom center of the frame, transparent
background, hard pixel edges, locked palette (`assets/palettes/gothic_base.json`).

### Import pipeline

Anything from an outside generator goes through the pipeline before entering `assets/`:

```
# Fake-pixel art that was generated at 4x scale (each "pixel" is a 4x4 block):
python3 tools/pixel_import.py raw/player_sheet.png assets/sprites/player.png \
    --palette assets/palettes/gothic_base.json --factor 4

# Art generated at an arbitrary size: area-resize to the exact frame height first
python3 tools/pixel_import.py raw/enemy.png out/enemy.png \
    --palette assets/palettes/gothic_base.json --target-height 64

# Verify a folder is clean (exit code 1 if anything is off-palette or has soft alpha):
python3 tools/pixel_import.py assets/sprites --palette assets/palettes/gothic_base.json --check
```

Run the tests with `python3 -m unittest discover -s tests`.

### Prompts to try in a pixel-art generator

Generate several candidates and keep the best. Use the same style sentence on every asset.

Shared style sentence:
> dark gothic horror pixel art, limited muted palette with deep purples, charcoal, crimson and teal accents, hard pixel edges, no anti-aliasing, no dithering, no outline glow, transparent background

Player:
> side view, facing right, full body, vampire hunter in a long dark coat with a high crimson collar and a short cape, pale face, red eyes, holding a slim blade, 48x64 pixel sprite, standing idle pose, [shared style sentence]

Animation frames (generate as a consistent set, or animate the idle in a dedicated tool):
> same character, walk cycle frame N of 6 / attack swing frame N of 6, identical proportions and palette, [shared style sentence]

Enemy:
> side view, facing right, bloated drowned eldritch creature with a barnacled teal body, a cluster of three glowing amber eyes, a toothy slit mouth and many short tentacles, 64x64 pixel sprite, [shared style sentence]

Tileset:
> seamless 32x32 tiles, flagstone floor in dark blue-grey stone, variants: plain, cracked, bloodstained, wet with a teal puddle; and a gothic stone brick wall tile, top-down three-quarter view, [shared style sentence]

## Decision after the test

- Looks good: lock the look, move to Phase 1 (vertical slice).
- Lighting good, sprites flat: add normal maps or a rim-light shader, then proceed.
- Pipeline works but 3D HD-2D is fiddly: fall back to plain 2D with Godot 2D lights and normal maps
  (see `docs/GAME_DESIGN.md`, section 2).

## Open issue: torch light looks like one lit block (not reproducible yet)

Seen once with the player standing right next to a wall torch: a rectangular patch of warm light with the
rest of the torch's pool dark. Could not be recreated afterward. Leading theory: the character's sprite
quad blocks the torch's shadowed light when the torch is within about a meter of him.
Notes for when it comes back:
- Press F2 (fog off) and F3 (candles off) to see which one the block belongs to. A fog-froxel artifact would
  disappear with F2.
- `light_cull_mask` will NOT stop a sprite from casting shadows (shadows ignore it).
- Godot 4.4+ has `Light3D.shadow_caster_mask`. Plan: put characters on their own layer, keep them out of the
  candle lights' shadow caster mask, and light them with a separate non-shadowed light.
- Cheaper alternatives: raise the torch light higher above its sprite, or turn off shadows on the torch lights.

## Four-direction player (current)

`assets/sprites/player_pixellab` has rows `idle_/walk_/attack_` x `e`, `s`, `n` (west = east art flipped in code).
`attack_n` is procedural (`tools/make_north_attack.py`: stretched idle + drawn blade and arc) until a real one exists; code falls back to east art for any missing animation.
Sheet build command is recorded in `raw/BUILD_PLAYER.sh`.

## Enemy: Drowned Thing (current)

Real art from PixelLab: 4-frame breathing idle (east) plus one lunge pose. The attack animation is built from the
lunge pose by `tools/make_enemy_attack.py` (arm tips re-capped because the generator cut them at the canvas edge;
recoil, strike and recover are nudges and squashes of the two poses). Sheet: 192x100 cells, east art flipped for west.
It is drawn about 85 px tall (about 2.7 m), much bigger than the player; scale it down or treat it as an elite.
Palette: `gothic_drowned.json`. Rebuild with `sh raw/BUILD_ENEMY.sh`.

## Environment art (current)

- Floor: seamless stone fill from the PixelLab Tileset tool (`assets/tiles/floor_stone.png`, 32px), with decals
  (`assets/decals/`: crack, blood, rubble, pebbles from the Objects tool) scattered on top in `_scatter_decals()`.
- Wall: `assets/tiles/wall_brick.png` (46px) as world-space triplanar texture, scaled to 32 px per meter.
  Its moisture band repeats every ~1.4 m up the wall.
- `assets/tiles/pit_set.png` is the full terrain set (stone / black water / crumbling ledge), unused so far.
- Palette: `gothic_floor.json`. Rebuild everything from `raw/tiles/` with `python3 tools/make_floor_assets.py`.
