# Enemy behavior tuning (Oct 14)

Data-driven fields in `data/enemies/*.json`, handled in `scripts/enemy.gd`:

- `knockback_resist` (0..1) scales the knockback the hero's hits apply; `attack_armor` makes the enemy immune to knockback
  while it is mid-swing. The Drowned Thing has both (0.7 / true) and its swing `range` is 3.4 so the hero can no longer hit it
  from just outside its own AOE and stun-lock it. A test keeps `thing range + hero radius > hero reach + thing radius`.
- `rush` {duration, recover_min, recover_max, retreat_speed}: Tentacle Pups rush, bite, then back off and rest 1-2 s before
  rushing again (a rush that never connects also ends after `duration`).
- `engage` {slots, hold_distance}: only the `slots` nearest enemies of that kind close in; the rest hold at
  `hold_distance` and circle until a slot frees. Cultists: 2 slots, hold 5 m, speed 2.6 (hero 4.2, pups 5.2).
- `sanity_on_hit`: sanity lost when that enemy's melee hit connects (Pale Watcher 10, Drowned Cantor 6), in addition to
  health damage. Witnesses and the Cantor no longer restore sanity on death.

`tools/behavior_sim.gd` (headless: `godot --headless --path . --fixed-fps 60 -s tools/behavior_sim.gd`) logs a pack of
cultists and pups around a stationary hero so these patterns can be checked without playing.
