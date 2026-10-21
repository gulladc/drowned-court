# Phase 2: run structure

A run is five rooms from `data/run.json`: three combat rooms, the Sanctum, the boss room. Dying restarts the whole run
(reload the scene); beating the boss shows the victory screen.

## Flow
- `data/rooms/*.json`: per room an id, name, type (`combat`, `sanctum`, `boss`), `hero_start`, `pillars` and `waves`
  (each wave is `{enemy id: count}`; the next wave starts 1.5 s after the last enemy dies).
- `size: [w, h]` in metres (default 16 x 12). Every room is now bigger than the default (Oct 2026): room 1 20 x 14,
  room 2 22 x 16, room 3 24 x 16, the Sanctum 18 x 13, the boss 22 x 16. Each room entry rebuilds the floor, walls,
  candles (their spots spread to fit, plus a second ring in a wide room) and haze, and the camera follows the hero,
  stopping at the walls (`CAM_VIEW` in slice.gd: it shows about 18 x 12 m). Enemies spawn where the camera shows them,
  7 m+ from the hero.
- `shapes`: the floor shapes the room may take (`data/room_shapes.json`, `scripts/room_shape.gd`). Each entry picks one
  at random and may mirror it east-west. A shape cuts rectangles out of the room: a cut against the north wall is
  full-height masonry (a notched or L-shaped room), any other cut is a flooded pit with a low stone lip and candles on
  its corners. The pits' still water is a planar mirror (`water_mirror.gd`: a camera reflected under the
  surface renders the room at half resolution into a SubViewport; `still_water.gdshader` shows it). Only rooms with
  pits pay for that second render. Walkers stay out of both; enemies that walk straight into a cut slide along it toward its open end;
  shots stop at masonry but fly over pits (`is_on_floor` with a negative margin). Pillars a cut removes, or leaves less
  than a walker's width beside, are dropped. The boss room and the Sanctum stay plain halls. `tests/test_data.py` checks
  every room x shape x mirror keeps the door, the hero start and the shrine on the floor and the floor in one piece.
  The run log records each room's shape (`shapes`). Bot (120 runs): 81% wins vs 73-75% before, median run 81 s vs 74 s
  (the bot steers round cuts, `_steer` in bot_brain.gd). The bot batches also found a boss stalemate: a Matriarch
  standing on the hero picked no attack (negative gap), now clamped to 0. Screenshots of one shape:
  `godot --path . -s tools/room_shots.gd -- /tmp/room 1 twin_pools`. Sims pin `force_shape = "hall"`.
- Clearing a room opens the door at the back wall (a glowing portal); walking into it fades to the next room.
- Health carries over between rooms. The Sanctum heals 30% (`sanctum_heal_fraction`) and offers 3 random pacts.

## Pacts (`data/pacts/*.json`)
Each pact has a patron, a boon, a curse, a `sanity_cost` and `effects`. Effects multiply run modifiers
(`damage`, `move_speed`, `max_health`, `dash_cooldown`, `attack_range`, `pickup_heal`, `enemy_speed`, `enemy_damage`,
`drop_chance`, `hurt_taken`); `lifesteal` is added instead. Sanity is tracked and shown but has no effect yet (Phase 3).

## Boss (`data/enemies/drowned_matriarch.json`)
Real art: `assets/sprites/drowned_matriarch` (96x96 cells, idle/walk/attack in `_e`, `_s`, `_n`; west is the east art
flipped). Rebuild with `sh raw/BUILD_MATRIARCH.sh` (palette `gothic_matriarch`, made from the art's own colors by
`tools/extend_palette.py`). The enemy JSON sets `"directional": true`, which makes `enemy.gd` pick `<anim>_<e|s|n>`.

Attacks (`attack` + `extra_attacks`). She picks one each time her cooldown ends, from the ones whose `use_range`
(gap to the hero in metres) contains the current distance, weighted by `weight`, never repeating the last one:

- Cleave: 110 degree cone, blue filling cone telegraph (same as the cultist). Close range.
- Tentacle thrash: 360 degree ring around her, seal telegraph. Close range, so standing beside her is not safe.
- Seal summoning (`"type": "seals"`): 6 rune seals appear across the room (one on the hero, the rest scattered and
  spaced apart), each detonates after `seal_delay` seconds, staggered by `seal_stagger`. Used from 4 m away.
- Spiral seals (`"pattern": "spiral"`): two spiral arms of seals wind outward from her, aimed toward the hero; each
  ring detonates a beat after the one before, so the spiral pulses outward. Keys: `arms`, `count`, `start_radius`,
  `radial_step`, `angle_step`.
- Seal barrage: 10 seals, shorter delay. Only after phase 1 (`"from_phase": 1`, i.e. below 50% health).

Phases: at 50% she summons 3 cultists and speeds up; at 25% she speeds up again and attacks more often
(`speed_mult`, `cooldown_mult` per phase, multiplied together). Every seal attack (boss seal hazards, the Drowned Thing's seal, the Matriarch's thrash) goes off with the shared green flash in `scripts/seal_pulse.gd`.

Seals are `scripts/seal_hazard.gd` (group `hazards`, cleared when the boss dies or the room changes). At 50% health she
also summons 3 cultists (`phases`). Per-attack telegraphs: an attack can carry `"telegraph": {"style": "cone" | "seal" |
"none", ...}`; enemies without it fall back to the enemy-wide `telegraph_cone` / `telegraph_texture`.

## Code map
`scripts/slice.gd` (run, rooms, door, sanctum, HUD), `scripts/pact_menu.gd`, `scripts/menus.gd` (pause, result screens),
`scripts/enemy.gd` (multi-attack, phases, directional art, seal attacks), `scripts/seal_hazard.gd`.

## Testing a single room
Add `"start_room": "boss"` (any id from `rooms`) to `data/run.json` to start the run there; remove it for normal play. You skip the pacts, so the hero has no upgrades.

## Directional enemy art
Enemies with `"directional": true` use `<anim>_e`, `_s`, `_n` (west = east flipped). The Drowned Thing, cultist and
Matriarch all have it; rebuild with `raw/BUILD_ENEMY.sh`, `raw/BUILD_CULTIST.sh`, `raw/BUILD_MATRIARCH.sh`. The Drowned
Thing has no walk art (it moves with its idle). Its north/south poses came with a baked-in floor shadow that
`tools/make_enemy_attack.py` strips, and its south strike is lifted so the reaching tentacles stay above the floor.

## Tentacle Pup (`data/enemies/tentacle_pup.json`)
Fast (5.2, a little faster than the hero's 4.2), 12 hp (two hits), aggressive. Its Bite has no telegraph (`"telegraph":
{"style": "none"}`) and lands 0.06 s after it starts, so it works as contact damage: only a dash, distance or killing it
first avoids it. It appears in rooms 1-3 alongside cultists and Drowned Things. Sheet: `raw/BUILD_PUP.sh`.
