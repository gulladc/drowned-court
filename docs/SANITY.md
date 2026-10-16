# Phase 3: sanity (first pass)

Built, not yet run in Godot. Everything tunable is in `data/sanity.json`; the rules are in `scripts/sanity.gd`.

## Rules
- **No timers.** Sanity only changes on events: pact costs, Witness gaze, shrines, Sanctum rests.
- **The slippery slope.** Every loss is multiplied by `1 + loss_accel * madness` (madness = how empty the meter is).
  With `loss_accel` 1.5 a loss costs 1.0x at 100 sanity, 1.9x at 40 and 2.3x at 15. Gains are never scaled. This is
  what stops "always take the cheap buffs": each buff makes the next one, and every Witness glance, hurt more.
- Pact cards preview the real cost at your current sanity, grey out a pact your mind could not bear, and there is
  always a "Take no pact" button.
- A pact's own `"sanity_loss"` effect (optional, e.g. a Hollow Moon curse) multiplies all future losses.

## States (checked top-down by `min`)
| State | Sanity | Power | Other |
|---|---|---|---|
| Lucid | 70+ | none | |
| Uneasy | 40-69 | damage x1.10 | |
| Fraying | 15-39 | damage x1.25, move x1.05 | phantoms, health readout lies |
| Broken | 1-14 | damage x1.5, move x1.1 | phantoms, lying health readout |
| Unmoored | 0 | | **Final stand** (once per run, see below). A second empty mind ends the run. |

**Witness stares (Oct 14 playtest 2).** A constant drain read as negligible, so gaze is now bursty: with a clear line
and in range the eye charges (`charge` s; the beam thickens and the screen warps), then the stare lands as a flat
`burst` of sanity loss (still multiplied by the accelerating loss), then `cooldown`. Breaking the line (pillars, distance)
bleeds the charge off at twice the build rate. States do not multiply Witness damage. Killing a Witness restores nothing
(it was too easy to stay topped off). A Witness's *melee* hit costs `sanity_on_hit` sanity on top of its health damage. The Drowned Matriarch has a `"trigger": "phase"` stare: it arms when she enters a new phase, so
walking into the boss at low sanity is dangerous.

**Sanity economy.** Sanctum restores 0. One shrine in the run (room 2, +12). Pact costs are 15-25 base. "Take no pact"
stays available and gives nothing: pacts are the run's big power spikes, so skipping one is a real cost, not a reward.
A pact your mind could not bear is selectable while the final stand is still unused: taking it empties the mind on
purpose, you keep the pact, and the fight begins (after the stand is used it is greyed out again).

## Presentation
`presentation` in the data file pushes fog, grade, ambient tint and vignette toward a sickly green as madness rises
(`Atmosphere.set_madness`), eased over time. `scripts/madness_fx.gd` adds a screen warp with colour fringing under the
HUD. A Witness gaze or a state change adds a short extra kick.

## Pieces
- **Pale Watcher** (`data/enemies/pale_watcher.json`, real art from `raw/BUILD_WITNESS.sh` (idle + attack, e/s/n; the attack arm-raise doubles as the orb charge pose)): slow,
  tough, slams up close. Its `gaze` block (range, charge, burst, cooldown) stares in bursts while it has a clear line to you. Pillars block the line, and a green beam shows when it is working. Swap in real art by building a sheet with
  `idle` and `attack` animations named `pale_watcher`.
- **Shrine**: a room's `"shrine": [x, z]` places one. Stand beside it for `shrine_time` seconds to restore
  `shrine_restore`. Taking a hit resets the rite. One use. Only room 2 has one.
- **Sanctum** restores `sanctum_restore` (currently 0) before the pact offer.
- **Hallucinations** (Fraying and below): harmless see-through phantoms of enemy types appear and pop when you
  approach; the health number occasionally shows a false value for about a second.

**Pale Watcher is dodgeable (Oct 14 playtest 4).** A line-of-sight beam was too hard to avoid, so the Watcher's gaze
is `"mode": "projectile"`: it charges (aim line tracks you for the first 70%, then locks), then fires a slow orb along
the line. The orb homes slightly (`turn` rad/s for `home_time` s after launch, then flies straight), so a late
sidestep is not enough. Sidestep it, hide behind a pillar, or dash through it (the dash is invulnerable). A hit costs `burst` sanity.
The Matriarch's phase stare is a dodgeable **lane** (`"mode": "lane"`, Oct 16 playtest 3: as a hitscan beam it read as
an unavoidable sanity tax). A dashed floor lane tracks the hero while the eye charges, locks at `lock` of the charge
(0.6 of 1.8 s, so 0.72 s to react), turns solid, and lands: it costs `burst` sanity only if the hero is still inside the
lane (`width_max` wide plus the hero's radius). A sidestep or dash dodges it; a pillar still bleeds the charge. The
default `"beam"` mode stays hitscan. The planned second Witness is the unavoidable one.

## Drowned Cantor (second Witness, real art from `raw/BUILD_CANTOR.sh`: idle, plus a `sing` animation played while the song winds up and sings)
A stationary channeller (`data/enemies/drowned_cantor.json`, `channel` block, logic in `scripts/cantor_song.gd`).
From the moment it senses you it sings: the first pulse lands after `windup` seconds, then one every `interval`
seconds, each costing sanity wherever you stand (cover does nothing). The ring closes exactly once per pulse, including
the first (the wind-up is the first countdown, not an extra one). Pulses ramp (`pulses`, last value repeats), so a quick kill is cheap and
ignoring it is not. A ring on the floor closes in on it as the countdown. Dealing `interrupt_damage` within one
interval breaks the song for `silence` seconds, after which it restarts from the smallest pulse. Killing it restores nothing. Its swat costs `sanity_on_hit` sanity as well as health. It sits in room 3's second wave with the Drowned Things (slow enemies), so chasing it is not also a
race against the pups. Its melee swat is weak; it is a priority target, not a brawler.

## Feedback (Oct 14 playtest 3)
Crossing a threshold (either direction) triggers a short slow-motion beat (input stays live) and a banner: state
name, what it grants (+% damage / speed, from the data) and a line of flavour (`flavor`, `flavor_rise` when climbing
back). The first time each state is reached in a run the beat and banner are longer (`threshold` block). While a bonus
is active the hero gets a pulsing floor aura and light in the state colour (`scripts/sanity_aura.gd`, strength from
each state's `aura`), and the hero's damage numbers are tinted in that colour and larger.

## Pacts
12 pacts, 4 per patron (`data/pacts/*.json`; `effects` keys are the mods in `slice.gd`; additive ones are listed in
`ADDITIVE_MODS`, the rest multiply). New effects: `hit_slow` (hits slow enemies, bosses half as much), `regen` (health
per second), `kill_heal`, `crit_chance` (double damage, yellow number), `insane_damage` (extra damage while Fraying or
Broken). Hollow Moon: Waxing Glare, Sleepless Vigil, Lunacy (damage while insane, faster drain), Third Eye (crits, take
more damage). Drowned Choir: Dirge, Tidebound, Lullaby of the Deep (slow on hit), Hymn of Still Water (regen). Pale Court:
Elder's Reach, Crimson Thirst, Feast of Elders (heal on kill), Elder's Hunger. `tools/pact_sim.gd` checks the new effects.

## Not built yet
Whisper audio, risky-exit and forbidden-ability sanity costs, Manor effects on max sanity, more Witness types, the
Hollow Moon's "more hallucinations" curse.

## Code layout
- `scripts/sanity.gd`: the rules (meter, accelerating loss, states). No scene code.
- `scripts/sanity_director.gd`: everything sanity does in the scene: threshold banner and slow motion, hero aura, mood
  shifts and screen distortion, Witness stares and orbs, shrines, hallucinations. `slice.gd` creates it (`director`)
  and calls its hooks (listed at the top of the file); the orb and the Cantor's song report back to it.
- `scripts/sanity_orb.gd`, `scripts/cantor_song.gd`, `scripts/sanity_aura.gd`, `scripts/madness_fx.gd`: the pieces
  it builds. `slice.gd` keeps the run, rooms, HUD and combat, and exposes small public helpers the director uses
  (`show_message`, `spawn_damage_label`, `slow_motion`, `apply_mods`, `add_shake`, `is_hero_dead`, `refresh_hp`).

## Stare visuals

`scripts/gaze_beam.gd` draws every Witness stare with two shaders (`assets/shaders/gaze_line.gdshader`, `gaze_ring.gdshader`):
- A ribbon with a dark outline (so it stays visible over bright floor sigils) and chevrons that run from the Witness toward
  the target, faster as the charge builds.
- Pale Watcher: dashed floor aim line along the orb's path that turns solid white-hot when the aim locks.
- Matriarch (lane stare): a wide dashed floor lane that tracks the hero, then locks solid and white-hot; get out of it
  before it lands. An audible cue plays when the charge starts. (The hitscan `beam` mode draws a floor ribbon plus an aerial
  ribbon and a contracting ring instead.)

## Final stand (Unmoored)

Config in `data/sanity.json` ("final_stand"), the enemy in `data/enemies/hollow_self.json`, the controller in
`scripts/final_stand.gd`. The first time sanity reaches 0 in a run (or you take a pact you could not afford):
1. A banner and slow-motion beat; the hero is frozen for `intro` seconds, healed up to `hero_min_health` of max, and
   deals `hero_damage_mult` damage for the fight.
2. Every enemy in the room is suspended (hidden, out of the room-clear count) and orbs and seals are dismissed. The
   screen distortion is capped so the fight stays readable.
3. **Your Hollow Self** appears across the room: the hero's own art, larger, translucent and violet, with a boss bar.
   It leaves a violet tracer (afterimages, data key `afterimage`) when it walks and a denser one when it dashes. Moves
   (new attack types in `scripts/hollow_moves.gd`; none are seal attacks; the crescent and the echo rune circles use Pixel Lab art, assets/vfx/hollow_crescent and hollow_ring_*):
   - **Hollow Slash** (cone) and **Hollow Pulse** (360 close-range burst) up close.
   - **Blink strike** (`dash`): a wide violet lane tracks you, locks, then it dashes through it. Dash through it to dodge.
   - **Crescent wave** (`wave`): slow floor crescents (1, then a fan of 3 after 50% health). Slower than a hero dash,
     so they can be outrun or dashed through; they pop on walls and pillars.
   - **Echoes** (`echoes`, from 50% health): 3 translucent copies appear around you, each shows a lane, then all
     dash across it on a stagger.
   It speeds up at 50% and 25% health, resists knockback and cannot be stun-locked.
4. Win: suspended enemies return, sanity is restored to `restore`, and you take the **Hollow Scar** (sanity loss x1.25
   for the rest of the run, shown on the HUD). Lose: the run ends ("Your Hollow Self took your place").
5. It happens once per run. Reaching 0 again ends the run.

`tools/final_stand_sim.gd` (headless) runs the whole flow, `tools/hollow_moves_sim.gd` fires each move and prints the damage taken, `tools/hollow_shots.gd` screenshots the moves; `tools/stand_shots.gd` takes screenshots under a renderer.
