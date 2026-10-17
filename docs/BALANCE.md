# Balance harness (bot runs)

A bot plays whole runs headlessly so we can benchmark balance without hand-testing every pact.

```
python3 tools/balance/run_batch.py --runs 60 --pact none --skill 0.7 --out balance/baseline.jsonl
python3 tools/balance/run_batch.py --runs 30 --pact all  --skill 0.7 --out balance/pacts.jsonl   # none + every pact alone
python3 tools/balance/report.py balance/pacts.jsonl
godot --headless --path . --fixed-fps 60 -s tools/balance/bot.gd -- seed=1 pact=moon_glare skill=0.7   # one run
python3 tools/balance/run_batch.py --runs 100 --label "old blood" --extra blood=per_hit:5,drain_per_second:0 --out balance/x.jsonl
```
About 1 s per run (use `--jobs 16` on the 24-thread Windows PC; `run_batch.py` finds Godot via `$GODOT`, PATH, or the
known install in Downloads). Bot args: `seed`, `pact` (none | random | pact id: forced, whatever the Sanctum offers),
`skill` (0..1), `max` (game seconds), `start` (room id), `hp` (start health multiplier), `abilities` (on | off),
`blood` (override any `data/abilities.json` Blood key for the run, `key:value,...`), `label` (group name in the report;
`run_batch.py --label` sets it). The report adds `casts` (abilities per run), `blood` (average Blood while enemies are
alive) and `flush%` (share of that time with enough Blood for the dearest ability). Results are JSON lines in
`balance/` (git-ignored). Files: `bot.gd` (run + recorder), `bot_brain.gd` (decisions), `stub_menus.gd` and
`stub_pact_menu.gd` (replace the menus), `run_batch.py`, `report.py`.

## What the bot does and does not do
Perfect information. Since 0.6.2 it casts (unless `abilities=off`): Wave of Blood when two or more enemies or the boss
are inside its radius, Blood Plague down the line crossing the most enemies not already rotting (two or more), or at a
Witness or the boss out of sword reach (since 0.6.3 a quick tap: pressed, released two frames later, aim held). Casting is not gated by `skill`, and its aim is perfect, so it gets more out of
each cast than a person. It chases the nearest enemy, strikes in range, dashes just before a telegraphed attack
lands, steps away from hazards, grabs potions under 70% health, retreats under 30%, walks to the door. `skill` is the
chance it reacts to each attack or hazard. It sidesteps the Matriarch's locked stare lane (when the skill roll succeeds) but does NOT dodge the
Witnesses' orbs or the Cantor's song, does not visit shrines, and never uses cover. Treat results as relative (compare pacts, rooms, changes) and not as human win rates until
the skill is calibrated against real runs. A win rate needs about 100 runs per group to be trusted within +-5 points
(30 runs is +-9).

## First benchmark (before any tuning, 2026-10-16)
No pact: skill 0.5 / 0.7 / 0.9 won 42% / 72% / 98%. Nearly every death is in the boss room (boss room costs the bot ~80-100
of 100 health; room 1 about 2, room 2 about 25, room 3 about 35-50). Taking any pact drops sanity to about 10 at the lowest
point and triggers the final stand in about 50-60% of runs (10% with no pact). Pact win rates at skill 0.7, 30 runs each,
ranged 50-80% (mostly noise), averaging a little below the no-pact 73%.

## Correction to the first benchmark
The first write-up said the bot reaches the Sanctum at about 35 sanity. That was wrong: 35 was its lowest point, which it
hits in the boss room. At the Sanctum it has about 75. The final stand mostly triggers during the boss fight, after a
pact has taken sanity down to about 55 (see `sanity_at_room_start` in the results).

## Run log (human runs)
`scripts/run_log.gd` appends one JSON line per finished run to `user://run_log.jsonl` (outcome victory / death / unmoored /
abandoned, room, pact, health and sanity at the start of every room, sanity before the pact, damage and time per room, kills,
potions, final stand started/won, build version). Same fields as the bot, so
`python3 tools/balance/report.py balance/bot.jsonl balance/human_log.jsonl` compares them (rows have `source`).

## First human log (2026-10-16, `balance/human/`)
10 runs, each with a different pact: 9 wins, 1 death (boss room). Compared with the bot at skill 0.7, the human took about
twice the bot's damage in rooms 2 and 3 (55 / 75 against 25 / 31), used about 10 potions against 6, and took longer
(142 s against 91 s), but took less boss damage (62 against 75) and won more. Finding: potion drops (about 10 per run, 20 health
each, twice the health bar) made chip damage free, and the Matriarch's hitscan stare was undodgeable.
Changes: every enemy's `drop_chance` halved, at most `POTIONS_PER_ROOM` (2) drops per room, and the Matriarch stare became a
dodgeable lane (see docs/SANITY.md). The human log has no per-source sanity loss, so it cannot show which stares were dodged.

## Second human log (build 0.4.1, 6 runs; the whole log is `balance/human/run_log.jsonl`)
3 wins, 3 deaths (two in the boss room, one in room 2). Potions per run fell from 10.3 to 3.8 and chip damage now matters
(rooms 2-3 damage 47 / 51). Not one stare landed in the 6 runs (sanity lost in the boss room 0.0, against 44 before), so the
lane stare is dodgeable and fair. No final stand in 6 runs, against 3 of 10. Playtest notes: healing pacts feel stronger now
that potions are scarce; potions should expire (done in 0.4.2: 12 s) because the player was avoiding them until the end of a room
to avoid overhealing; the dodge message was redundant (removed).

## Balance philosophy (decided 2026-10-16)
A run is a fraction of the finished game: meta progression (the Manor) will sit on top of it, and later biomes will get harder
and add attrition. So the target is that **most players do not win their first run without meta upgrades**, and a boss kill
at this stage is not a sign that the game is too easy. We do not tune hard targets now. After one more round of testing the
combat and pacts move on, and the real balance pass waits until the Manor and more mechanics exist.

## Manor perks in bot runs (build 0.5.0)
The bot takes a `tiers` argument (see docs/MANOR.md): `library:3` by default (every pact available, no perks, so earlier
benchmarks stay comparable), `none` for a fresh Manor (six pacts), `full` for everything restored. Bot results now include
`coin_earned`, `coin_banked` and `coin_lost`. Fresh Manor 65% win, full Manor 93% (60 runs each).

## Blood economy (build 0.6.2, 2026-10-16, 100 runs per group, skill 0.7, no pact, same seeds)
The bot now uses abilities; the Blood settings of each build are replayed with `blood=` overrides.

| group | win% | casts/run | Blood in fights | flush% | run time |
|---|---|---|---|---|---|
| melee only (`abilities=off`) | 66 | 0 | - | - | 109 s |
| 0.6.0 Blood (5/hit, 8/kill, no drain in combat) | 98 | 20.2 | 60 | 76 | 70 s |
| 0.6.1 Blood (3/hit, 5/kill, no drain in combat) | 84 | 16.5 | 26 | 25 | 71 s |
| 0.6.2 Blood (3/5, drains 3/s always, 12/s out of combat) | 82 | 10.5 | 14 | 4 | 103 s |

Read: the playtester's "Blood is abundant" in 0.6.0 matches the bot sitting on enough for Wave of Blood 76% of the
fight. 0.6.2 halves the casts and almost never lets Blood pile up (4%), yet abilities are still worth about 16 points of
win rate over the sword alone (82 vs 66). Every loss is in the boss room. Run time jumps with 0.6.2 (fewer casts,
Blood does not carry into the boss), close to melee-only. The bot's casting is better than a person's (perfect aim
and timing), so a human gets less than these numbers say.
