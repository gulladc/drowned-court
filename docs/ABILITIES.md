# Blood and abilities

Status: 0.6.3, plus the loadout. Blood and the two starter abilities are built. The Training Yard room and its Blood
Basin (choose which ability goes on which button) are built (see `MANOR.md`); the abilities it teaches are next, Feral
Thirst first. The design and the full pool are in `GAME_DESIGN.md` section 4.

## Blood

Blood pays for abilities. All numbers live in `data/abilities.json` (`"blood"`).

- Starts each run at 0, max 100.
- **+3 per enemy a swing connects with** (a swing into three enemies gives 9), **+5 per kill** (any kill, including by an
  ability). Abilities themselves give no Blood, so they cannot fuel each other. Cut by about 40% in 0.6.1 (was 5 / 8):
  in playtest Blood was too plentiful and abilities were usable whenever wanted. 0.6.2 then added the constant drain below,
  because Blood still felt abundant.
- **Always drains** (0.6.2): 3 per second even mid-fight, so holding Blood costs you and keeping abilities going needs
  steady hitting (a single target gives about 7 per second at full swing rate). **Out of combat** (2 s with no hit
  dealt or taken) it drains at 12 per second. Spending Blood counts as combat. 0.6.1 had no drain in combat at all
  (6 per second after 4 s out of combat), which made the out-of-combat rate irrelevant to how often you could cast.
- The `blood_gain` mod (pacts, Manor perks) multiplies every gain. Nothing uses it yet; it is there for the Pale Court and
  the Training Yard.

## The starters

| Slot | Button | Ability | Cost | Cooldown | Effect |
|---|---|---|---|---|---|
| 1 | Q / right click / pad B (hold, release) | **Blood Plague** | 25 | 2.5 s | Skill shot: hold to aim, release to throw. A clot flies 7 m along your aim (11 m/s) and **pierces**: every enemy it passes through takes 5 damage and rots for 7 per second for 4 s (33 total each). Pops on pillars, walls and at the end of its range. A second infection refreshes the time and keeps the stronger rate. |
| 2 | E / pad Y | **Wave of Blood** | 35 | 4 s | Everything within 3.2 m (the swing reaches 2.6) takes 20 damage and is shoved away. |

- **Blood Plague is a skill shot** (0.6.3, like a MOBA skill shot): holding the button shows a blood-red lane on the floor
  along your aim, as wide as the clot and as long as its flight (cut short where a pillar or the floor's edge would pop
  it); releasing throws it. You keep moving and can swing or dash while aiming; release mid-dash and it flies when the
  dash ends. The Blood is paid on the press, so once the aim starts the throw is locked in however long you hold
  (drain cannot take it away); an aim dropped without a throw (room change, death) refunds it. A quick tap still throws
  at once. There is no cancel yet. Set by `"aim": "hold"` in
  the JSON; abilities without it fire on the press.
- **Wave of Blood is instant**: it fires on the press. Neither ability stops movement, both work mid-swing, and neither
  fires during the dash.
- Damage scales like the swing (pact damage, the sanity bonus, the insane-damage pact) but abilities never crit, never
  trigger lifesteal and never apply the pact hit-slow. The plague's rate is fixed when you cast it.
- Plague pulses (every 0.5 s) hurt and flash but never break a wind-up or knock back. An infected enemy throbs with a red
  light.
- Abilities do nothing in the Manor; there E / pad Y is interact.

## Loadout

`abilities.json` has `starters` (unlocked from the start), `loadout` (the default pair, must be starters), `abilities`
(built) and `planned` (id, name and description only: shown as "not yet learnt", never equipped). The Training Yard's tiers
teach the rest (`unlock_abilities` in `manor.json`). The player picks the pair at the Yard's Blood Basin; any ability can
go on either button, and hold-to-aim follows the ability, not the button. To build a planned ability: move its entry to
`abilities` with a `kind` and its numbers (a new kind needs a branch in `use()`), and its Yard tier becomes buyable.

## Feral Thirst (Training Yard, not built)

Decided: a timed buff whose leech counts **once per swing, from the strongest hit**, not once per enemy, so the timer and
attack speed are the cap and packs do not multiply it. Revisit if it does not feel impactful.

## Code

- `scripts/blood.gd`: the Blood meter (gain, decay, spend). No scene dependencies.
- `scripts/abilities.gd`: loadout, cooldowns, firing, hit resolution, the hold-to-aim lane (`show_aim`, drawn with the
  Witness stare's `gaze_line.gdshader`). Owned by `slice.gd` as `abilities`; on a press the player calls
  `world.aim_ability(slot, aim)` (true: a hold-to-aim ability, keep calling it while held, then `use_ability` on
  release) and otherwise `world.use_ability(slot, aim)` (`player.gd` `_try_abilities`, `_hold_aim`). `scripts/hud.gd` draws the Blood globe and the ability boxes.
- `scripts/blood_plague.gd`: the clot. `enemy.gd` holds the infection (`apply_plague`, `plague_left`) and pulses it.
- `take_damage(..., interrupt := true)` on enemies: pass `false` for damage over time.
- Adding an ability of an existing kind (`burst`, `projectile`) is a JSON entry; a new kind needs a branch in
  `abilities.gd` `use()`.
- The run log records `abilities_used` (id -> count) per run.

## Tests

`python3 -m unittest discover -s tests` checks `abilities.json` (fields per kind, loadout ids exist, every cost affordable).
`godot --headless --path . --fixed-fps 60 -s tools/ability_sim.gd` checks Blood gain and decay, Wave of Blood's radius,
cost and cooldown, the plague's total damage, the clot piercing two enemies and stopping at its range, that pulses never
interrupt, hold-to-aim through real input (the lane shows along the aim, Blood is paid on the press, nothing fires until
release, Blood running dry mid-aim still throws, a dropped aim refunds), and that a clot in flight is cleared on a room change. `tools/ability_shots.gd` (needs a renderer) saves
screenshots of the HUD, the aim lane, a clot in flight, an infected enemy and the wave.

## Open

- The balance bot casts since 0.6.2 (see `BALANCE.md`); it throws Blood Plague as a quick tap with perfect aim.
- No cancel for an aimed Blood Plague (a cancel should refund, like `end_aim`). If needed: pressing the other ability or the dash cancels, or a dedicated button.
- No dedicated sounds (both reuse the swing sound) and no art beyond the clot glow and the floor ring.
- Numbers are a first guess: tune from your runs (`abilities_used` in the run log).
