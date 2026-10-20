# The Manor (meta layer)

Status: 0.5.1 (rooms as separate areas, slower pacing), plus the Training Yard's room and loadout picker (after 0.6.3).
The hub, the save file, the coin economy and four restorable rooms work. The Yard's tiers teach abilities that are not
built yet, so they cannot be bought until they are. The in-run vendor, the other two rooms and story gating are planned
(see the end).

## Narrative frame

The vampire comes home to the family estate he left before he was turned and finds it abandoned and falling apart. He wants
to know how a once prominent house came to this, and he learns it by exploring the biomes around and beneath the manor.
Restoring a room brings back a piece of the house and, through the notes found in it, a piece of the story. The tier notes in
`data/manor.json` are **placeholders** to be rewritten by the author; they only hint at a mystery (the water, the dead
children, a name scratched out). Lore is delivered as item notes, never cutscenes (see GAME_DESIGN.md).

## Currency: one currency, Coin

Coin drops from enemies (`"coin": [min, max]` in each enemy's JSON; the boss gives 40) and, later, from chests. It is
collected by walking close, and when a room is won every coin on the floor flies to the hero. There is no second currency.
Dead Cells' tension comes from the choice instead: coin is **at risk** until it is banked, and later a vendor will let you
spend it in the run, so each coin spent in the run is a coin not spent on the house.

**Decision (2026-10-16): lose unspent coin on death.** Because the first build has no vendor to spend coin on, the rule is
implemented like this so a failed run is not worth nothing:

- Coin carried in a run is at risk.
- **The Sanctum banks it**: arriving there sends what you carry home. A victory banks the rest.
- Dying, being unmoored, or quitting loses only what is still carried. Dying in the boss room keeps rooms 1-3's coin.
- Dying before the Sanctum (rooms 1-3) loses everything earned so far.

`RunPurse` (`scripts/run_purse.gd`) holds `carried / earned / banked / lost`; the run log records `coin_earned`,
`coin_banked`, `coin_lost`. When the vendor exists the Sanctum becomes the place where you choose to spend or bank.
If it proves too harsh, the soft versions are one change each: keep a share on death, or bank per room.

## Rooms and tiers (first build)

Costs and perks live in `data/manor.json`. Perk effects use the same keys as pact effects, so a room is applied with the
same code as a pact (`slice.gd` `_apply_effects`). Total to restore everything built so far: 3,990 coin (0.5.0 was 1,730, about a dozen runs, which the playtester found too
fast). A winning run banks about 140-155 coin (the boss is 40 of that) and a death less, so this is roughly 28 winning runs, more
in practice. The first tier of any room costs about one run, later tiers climb steeply (x2.5-3 per tier). More rooms will add
to the total, and the in-run vendor will take a share of each run's coin. Costs are a first guess to tune from play; the data
test only requires the total to stay above 3,500.

| Room | Theme | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|---|
| Library (150 / 400 / 900) | pacts | +2 pacts in the pool | +2 pacts | last 2 pacts |
| Chapel (120 / 350 / 800) | sanity | sanity loss x0.9 | x0.9 again | x0.9 again |
| Crypt (120 / 350 / 800) | health | max health +10% | +10% | +10%, potions heal 20% more |
| Training Yard (150 / 400 / 900) | abilities | learn Feral Thirst | learn Blood Price | learn Hemorrhage |

The Yard brings the total to 5,440 coin. Its tiers are `unlock_abilities` lists. A tier whose ability is still under
`"planned"` in `abilities.json` cannot be restored (`meta.gd` `tier_ready`; the restore button says "coming in a later
build"), so the coin is never spent on nothing. Moving an ability from `planned` to `abilities` opens its tier.

## The Training Yard and the loadout

The Yard's centrepiece is a training dummy (restore it like any room). To its left stands the **Blood Basin**
(`blood_basin.gd`), there from the start: press E / pad Y by it for the loadout screen (`loadout_menu.gd`). It has one row
of buttons per ability button (Q / right click / pad B, and E / pad Y) with every unlocked ability. Picking the one
already on the other button swaps them. The equipped one is red with a bullet. Below are the focused ability's cost,
cooldown and description, and the abilities not learnt yet with where to learn them. Unlocked = the `starters` in
`abilities.json` plus what restored Yard tiers teach. The choice is saved (`loadout` in `meta.json`) and the run equips
it (`abilities.setup(..., meta.loadout)`); a saved loadout that no longer fits falls back to the JSON default. Standing
by the cellar door shows the current loadout. The run log records `loadout`.

The Library holds back six of the twelve pacts. They start locked and the Sanctum never offers them. The six pacts that
start unlocked cover all three patrons.

## The hub and the rooms

`scenes/manor.tscn` + `scripts/manor.gd`, built on `style_test.gd` for the look. Each upgrade is **its own room**, not a station
in a hall. The north wall has five doors, 3.5 m apart: Library, Chapel, Crypt, Training Yard, cellar (`CELLAR_X`), which
fills it. The great hall is the entrance: it holds a door per room along the north wall (the glow and the floor label show
ruined / tier N of M / restored, and standing near one shows the next tier's cost) plus the cellar door, which starts a run.
Walking into a room's door loads that room: the same scene with Engine metadata `manor_area` set to the room id (`hall` is
the default), so there is one script and one scene file. Inside, the furnishing (`manor_station.gd`: shelf, altar or tomb,
plus rug, pews, side shelves or sarcophagi) starts under a dust sheet; stand by it and press **E / pad Y** for the restore screen
(`manor_menu.gd`). Restoring brightens and warms the room and lights a candle per tier, and its hall door warms to match. Each
room has its own ambient tint. A glowing threshold at the south end of the room returns you to the hall, at that room's door (a door frame there would hide the hero). A run's result
screen and the pause menu lead to the hall ("Return to the Manor"). All of it is placeholder 3D primitives and needs art.
Adding a room = a JSON entry with a `door_x` (doors need 3.5 m between them and the north wall is now full: the next
room, the Servants' quarters, needs a second wall of doors or a wider hall) and, for a new kind, dressing in `manor_station.gd`.

## First numbers (bot, 60 runs each, random pacts)

A fresh Manor won 65% of runs; with every room fully restored 93% (max health 130, a quarter less sanity loss, all pacts).
So a full Manor is worth about 28 points of win rate. The bot overrates the early game compared with a human (your fresh win
rate was about 50%), so use the gap between the two numbers more than the numbers themselves. Run the bot against any
restoration with `--extra tiers=library:2,crypt:1` (`tiers=none` is a fresh Manor, `full` everything, default `library:3`).

## Save file

`user://meta.json` (Windows: `%APPDATA%\Godot\app_userdata\The Drowned Court\meta.json`): version, coin, tiers per room,
the ability loadout, runs, wins, best room. Written atomically (temp file, then rename). A corrupt file is moved to `meta.json.bad` and the game
starts fresh. Headless runs (the balance bot, the sims) never read or write it. To test perks in the bot or a sim, set the
Engine metadata `meta_tiers` to `{room id: tier}` (and `meta_loadout` to `[id, id]`); `meta_path` redirects the save to another file.

## Tests

`python3 -m unittest discover -s tests` checks `manor.json` (costs rise, unlock lists valid, every patron in the starting
pool). `godot --headless --path . --fixed-fps 60 -s tools/manor_sim.gd` checks save and load, restoring, perks in a run,
pact unlocks, the Yard (unbuilt tiers cannot be bought, loadout save, swap, refusal and fallback, the run equipping it, the
Basin opening the picker), coin drops, banking at the Sanctum and losing coin on death. `tools/manor_shots.gd` takes screenshots.

## Planned

- **Vendor** (the old butler's ghost, in the Sanctum): spend coin on a potion, a pact reroll, a candle (sanity) or a temporary
  buff. The Sanctum then offers spend or bank.
- **Servants' quarters** (economy: more coin, a share kept on death, better vendor stock), **Cellar / dining hall** (potions: longer-lived, start with one).
- **Story gating**: restoring a room also needs a find from a biome (a ledger, a key, a portrait), added once there is more
  than one biome.
- Chests and other coin sources, and real art for the hall, the stations and the coin.
