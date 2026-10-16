# Blood and abilities

Status: 0.6.0. Blood and the two starter abilities are built. The Training Yard (more abilities, choosing a loadout) is
next. The design and the full pool are in `GAME_DESIGN.md` section 4.

## Blood

Blood pays for abilities. All numbers live in `data/abilities.json` (`"blood"`).

- Starts each run at 0, max 100.
- **+5 per enemy a swing connects with** (a swing into three enemies gives 15), **+8 per kill** (any kill, including by an
  ability). Abilities themselves give no Blood, so they cannot fuel each other.
- **Decays out of combat:** after 4 s with no hit dealt or taken it drains at 6 per second. Spending Blood counts as combat.
  So it leaks away between rooms: you start each room with less than you finished the last one with.
- The `blood_gain` mod (pacts, Manor perks) multiplies every gain. Nothing uses it yet; it is there for the Pale Court and
  the Training Yard.

## The starters

| Slot | Button | Ability | Cost | Cooldown | Effect |
|---|---|---|---|---|---|
| 1 | Q / right click / pad B | **Blood Plague** | 25 | 2.5 s | A clot flies 10 m along your aim (11 m/s) and strikes the first enemy it touches: 5 damage, then 7 per second for 4 s (33 total). Pops on pillars and walls. A second infection refreshes the time and keeps the stronger rate. |
| 2 | E / pad Y | **Wave of Blood** | 35 | 4 s | Everything within 3.2 m (the swing reaches 2.6) takes 20 damage and is shoved away. |

- Both are instant: they fire along your current aim without stopping movement and can be used mid-swing, but not during
  the dash.
- Damage scales like the swing (pact damage, the sanity bonus, the insane-damage pact) but abilities never crit, never
  trigger lifesteal and never apply the pact hit-slow. The plague's rate is fixed when you cast it.
- Plague pulses (every 0.5 s) hurt and flash but never break a wind-up or knock back. An infected enemy throbs with a red
  light.
- Abilities do nothing in the Manor; there E / pad Y is interact.

## Feral Thirst (Training Yard, not built)

Decided: a timed buff whose leech counts **once per swing, from the strongest hit**, not once per enemy, so the timer and
attack speed are the cap and packs do not multiply it. Revisit if it does not feel impactful.

## Code

- `scripts/blood.gd`: the Blood meter (gain, decay, spend). No scene dependencies.
- `scripts/abilities.gd`: loadout, cooldowns, firing, hit resolution and the HUD (Blood bar, one box per slot). Owned by
  `slice.gd` as `abilities`; the player calls `world.use_ability(slot, aim)`.
- `scripts/blood_plague.gd`: the clot. `enemy.gd` holds the infection (`apply_plague`, `plague_left`) and pulses it.
- `take_damage(..., interrupt := true)` on enemies: pass `false` for damage over time.
- Adding an ability of an existing kind (`burst`, `projectile`) is a JSON entry; a new kind needs a branch in
  `abilities.gd` `use()`.
- The run log records `abilities_used` (id -> count) per run.

## Tests

`python3 -m unittest discover -s tests` checks `abilities.json` (fields per kind, loadout ids exist, every cost affordable).
`godot --headless --path . --fixed-fps 60 -s tools/ability_sim.gd` checks Blood gain and decay, Wave of Blood's radius,
cost and cooldown, the plague's total damage, that pulses never interrupt, and that a clot in flight is cleared on a room
change. `tools/ability_shots.gd` (needs a renderer) saves screenshots of the HUD, a clot in flight, an infected enemy and
the wave.

## Open

- The balance bot does not use abilities yet, so bot win rates do not include them.
- No dedicated sounds (both reuse the swing sound) and no art beyond the clot glow and the floor ring.
- Numbers are a first guess: tune from your runs (`abilities_used` in the run log).
