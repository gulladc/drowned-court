# Blood and abilities

Status: Blood, the two starters, the Training Yard's Blood Basin (choose which ability goes on which button, see
`MANOR.md`) and the three abilities the Yard teaches (Feral Thirst, Blood Price, Hemorrhage, Oct 2026) are built. The
design and the full pool are in `GAME_DESIGN.md` section 4.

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
All three Yard abilities are built now, so `planned` is empty.

## The Training Yard's abilities

Each Yard tier teaches one (150 / 400 / 900 coin); once learnt it can go on either button at the Blood Basin.

| Ability | Cost | Cooldown | Effect |
|---|---|---|---|
| **Feral Thirst** (`buff`) | 30 | 12 s | For 5 s the hardest hit of each swing heals you 40% of its damage (about 4 health a swing). Once per swing, not per enemy, so packs do not multiply it; no cap beyond the timer and swing speed. The hero glows red while it runs; the box shows the seconds left. |
| **Blood Price** (`strike`) | 8 health, no Blood | 6 s | Pay health at once, brace for 0.45 s (moving at 35% speed, a red wedge filling on the floor), then one heavy strike: 50 damage in a 150 degree, 3.2 m arc along the aim locked at the press, from wherever you then stand (a dash during the wind-up carries it). Knocks back hard. Will not spend your last health. Like other abilities it gives no Blood, so it is the tool for when Blood is dry. |
| **Hemorrhage** (`detonate`) | 20 | 5 s | Every infected enemy takes the Blood Plague rot it had left times 1.5, plus 8, at once, and the infection ends. Will not fire (or spend Blood) with nothing infected, so it only makes sense beside Blood Plague. |

- Code: `abilities.gd` (`_thirst` / `on_swing`, `_heavy_strike`, `_hemorrhage`); `slice.gd` `player_swing` passes the
  swing's hardest hit to `on_swing`; `player.gd` `brace` / `brace_speed` slow the wind-up; `enemy.gd` `burst_plague`.
- The HUD shows Blood Price's cost as "8 HP" and Feral Thirst's time left.
- Bot (120 runs each, skill 0.7, Oct 2026; win rates for the same loadout vary by about 7 points between batches):
  Blood Plague + Wave 83-90%, Feral Thirst + Wave 93% (ends wins at 69 health against 47: the strong sustain pick),
  Blood Plague + Hemorrhage 83%, Feral Thirst + Blood Price 89% (Thirst drinks back the health Price costs), Blood Price
  + Wave 81%. Blood Price first cost 12 health for 45 damage and the bot won only 52% with it: too steep, now 8 for 50.
  Run with `--extra loadout=feral_thirst,blood_price` (`bot.gd` restores the Yard so any pair can be equipped).
- Open: Feral Thirst may be strong; no dedicated sounds or art beyond lights, rings and the wedge.

## Code

- `scripts/blood.gd`: the Blood meter (gain, decay, spend). No scene dependencies.
- `scripts/abilities.gd`: loadout, cooldowns, firing, hit resolution, the hold-to-aim lane (`show_aim`, drawn with the
  Witness stare's `gaze_line.gdshader`). Owned by `slice.gd` as `abilities`; on a press the player calls
  `world.aim_ability(slot, aim)` (true: a hold-to-aim ability, keep calling it while held, then `use_ability` on
  release) and otherwise `world.use_ability(slot, aim)` (`player.gd` `_try_abilities`, `_hold_aim`). `scripts/hud.gd` draws the Blood globe and the ability boxes.
- `scripts/blood_plague.gd`: the clot. `enemy.gd` holds the infection (`apply_plague`, `plague_left`) and pulses it.
- `take_damage(..., interrupt := true)` on enemies: pass `false` for damage over time.
- Adding an ability of an existing kind (`burst`, `projectile`, `buff`, `strike`, `detonate`) is a JSON entry; a new kind needs a branch in
  `abilities.gd` `use()`.
- The run log records `abilities_used` (id -> count) per run.

## Tests

`python3 -m unittest discover -s tests` checks `abilities.json` (fields per kind, loadout ids exist, every cost affordable).
`godot --headless --path . --fixed-fps 60 -s tools/ability_sim.gd` checks Blood gain and decay, Wave of Blood's radius,
cost and cooldown, the plague's total damage, the clot piercing two enemies and stopping at its range, that pulses never
interrupt, hold-to-aim through real input (the lane shows along the aim, Blood is paid on the press, nothing fires until
release, Blood running dry mid-aim still throws, a dropped aim refunds), that a clot in flight is cleared on a room
change, and the Yard's three (Feral Thirst heals once per swing from the hardest hit and stops when it runs out; Blood
Price costs health not Blood, slows, lands after the wind-up only in its arc and never spends your last health;
Hemorrhage refuses with nothing infected and bursts the rot left times its multiplier). `tools/ability_shots.gd` (needs a renderer) saves
screenshots of the HUD, the aim lane, a clot in flight, an infected enemy and the wave.

## Open

- The balance bot casts since 0.6.2 (see `BALANCE.md`); it throws Blood Plague as a quick tap with perfect aim.
- No cancel for an aimed Blood Plague (a cancel should refund, like `end_aim`). If needed: pressing the other ability or the dash cancels, or a dedicated button.
- No dedicated sounds (both reuse the swing sound) and no art beyond the clot glow and the floor ring.
- Numbers are a first guess: tune from your runs (`abilities_used` in the run log).
