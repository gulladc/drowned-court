# Phase 1: combat slice

Main scene: `scenes/slice.tscn` (`scripts/slice.gd`, extends the Phase 0 `style_test.gd`). `style_test.tscn` is kept as the Phase 0 scene.
Status: playtested and tuned by the user.

## Controls
- Move: WASD / left stick. Aim: mouse / right stick (falls back to movement direction).
- Attack: left click / J / X (pad). Dash: Space / A (pad), brief invulnerability, can cancel an attack after the hit.

## Behavior
- Four-direction facing comes from the aim direction. Hits are arc tests, with hit-stop, camera shake and damage numbers.
- Waves: Drowned Thing (slow, heavy, uninterruptible) plus cultists (fast, light, interruptible). Kills may drop a heal potion. Death reloads the scene.

## Data
- `data/player.json`, `data/enemies/*.json` (id, sheet, hp, speed, radius, anims, attack, drop_chance). Validated by `tests/test_data.py`.
- The cultist uses its own art (`assets/sprites/cultist.png`, built by `raw/BUILD_CULTIST.sh`; east-facing only, mirrored for west). The Drowned Thing is elite-sized (~2.7 m).

## Scripts
`sprite_factory.gd` (sprite helpers), `player.gd`, `enemy.gd`, `slice.gd` (room, waves, pickups, HUD, feedback).

## Dash form
While dashing the hero is hidden and a bat swarm (`assets/sprites/dash_bats.png`, 8 frames, built by `raw/BUILD_BATS.sh` from `raw/bats/`) plays across the dash; the swarm leaves short fading afterimages along the path, then the hero snaps back at the end (never both forms at once).

## Telegraphs and indicators
- Both wedges use `assets/shaders/arc.gdshader` via `scripts/arc_indicator.gd` (pixel-quantized, dithered fill, dashed rim).
- Hero swing arc: only a thin arc at the end of the swing's reach with a small centre chevron (shader `line_only` mode); hidden at rest, faint while aiming, full during a swing. Set `show_swing_arc` to false in `data/player.json` to remove it. (`assets/vfx/arc_rim.png` / `arc_cap.png` ornaments are currently unused.)
- Drowned Thing: rune seal (`telegraph_texture`). Cultist: pale-blue cone (`telegraph_cone`, solid translucent fill, `fill_alpha`) that fills outward through the wind-up, plus a lantern flare during the wind-up (`glow` in `data/enemies/cultist.json`: `flare_energy` > `energy` enables it).

## Corpses (linger 6 s cultist, 8 s Drowned Thing, then a 3 s fade)
On death an enemy leaves a flat pile of viscera (`corpse` in its data: texture, `size_m`, `lifetime`) that pops in, lingers, then fades. Art: `assets/vfx/corpse_humanoid.png` (cultist), `corpse_drowned.png` (Drowned Thing, hue-swapped to teal ichor; `raw/vfx/corpse_drowned_*.png` hold teal/green/violet options).

## Menus and audio
- Esc / Start pauses (Resume, Restart, Quit); dying shows a death screen (Try again, Quit). `scripts/menus.gd`; all buttons work with keyboard, mouse and pad.
- Sound effects are placeholders synthesized by `tools/make_placeholder_sfx.py` into `assets/audio/` and played via `scripts/sfx.gd`: swing, hit, hurt, dash, pickup, enemy_die, hero_die, wave, ui. Replace any file with real audio of the same name.
