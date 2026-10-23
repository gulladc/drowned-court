# The Manor (meta layer)

Status: 0.5.1 (rooms as separate areas, slower pacing), plus the Training Yard's room and loadout picker (after 0.6.3).
The hub, the save file, the coin economy and five restorable rooms work. The Yard's three tiers teach Feral Thirst,
Blood Price and Hemorrhage (all built, Oct 2026). The butler's shop in the Sanctum and the Servants' Quarters that
improve it are built (Oct 2026, see "The butler's shop"). The Cellar, story gating and real Servants' art are planned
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
Dead Cells' tension comes from the choice instead: coin is **at risk** until it is banked, and the butler's shop lets you
spend it in the run, so each coin spent in the run is a coin not spent on the house.

**Decision (2026-10-16): lose unspent coin on death.** **Decision (2026-10-23): banking at the Sanctum is a choice.**

- Coin carried in a run is at risk.
- **Only a Sanctum or a victory sends coin home.** At the Sanctum the butler's panel offers to send everything you carry
  home; you can also spend it there, or keep it (still at risk) for a later shop once a run has more than one boss.
  A victory banks whatever is still carried.
- Dying, being unmoored, or quitting loses only what is still carried. Dying in the boss room keeps what you sent home.
- Dying before the Sanctum (rooms 1-3) loses everything earned so far.
- Restart, Return to the Manor and Quit in the pause menu abandon the run. While coin is carried, an "Abandon the run?"
  panel says how much will be lost (Stay is the default button; Esc or B goes back to the pause menu).

`RunPurse` (`scripts/run_purse.gd`) holds `carried / earned / banked / spent / lost`; the run log records `coin_earned`,
`coin_banked`, `coin_spent`, `coin_lost` and `bought`. If it proves too harsh, the soft versions are one change each: keep a share on death, or bank per room.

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
| Servants' Quarters (150 / 400 / 800) | the shop | Bitter Tonic and pact reroll stocked | two of everything | prices x0.75 |

The Yard brings the total to 5,440 coin. Its tiers are `unlock_abilities` lists. A tier whose ability is still under
`"planned"` in `abilities.json` cannot be restored (`meta.gd` `tier_ready`; the restore button says "coming in a later
build"), so the coin is never spent on nothing. Moving an ability from `planned` to `abilities` opens its tier.

## The butler's shop (Sanctum) and the Servants' Quarters

Entering the Sanctum heals as before, then the butler's panel opens (`scripts/sanctum_shop.gd` holds the stock and rules,
`scripts/vendor_menu.gd` draws it, `data/vendor.json` the items). Buying pays from the carried coin and works at once.
Below the items: **Send N coin home** (banks everything carried) and **Go on to the altar**, which opens the pact offer.
Coin not sent home stays carried. Stock is per visit.

| Item | Price | Does | Needs |
|---|---|---|---|
| Blood-Wine Draught | 25 | heal 35% of max health | - |
| Votive Candle | 20 | restore 25 sanity | - |
| Bitter Tonic | 30 | +25% damage for the next room (the boss), then wears off | Servants' tier 1 |
| A Word with the Patrons | 12 | reroll the pact offer (a button under the cards) | Servants' tier 1 |

A Sanctum sees about 110 coin, so buying everything costs most of a run's coin. Locked items show greyed with "restore the
Servants' Quarters". The tonic's name shows by the pact list while it works.

The Servants' Quarters open off the great hall (the fallen beams are gone). Their tiers carry a `vendor` entry instead of
run `effects`: `unlock` (item ids), `stock` (+1 of every item), `price` (multiplier); `meta.gd` `vendor_perks()` adds them
up. The room is furnished with placeholder art (the reading table and two pews as the servants' table) until its own
art exists (MANOR_ART.md section 7). The total to restore everything is now 6,790 coin.

The balance bot shops by `--extra shop=bank` (default: buys nothing and banks all, like the old Sanctum), `shop=buy`
(a draught when below 60% health, a candle below 60 sanity, the tonic when stocked, then banks) or `shop=keep`.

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

## The hub and the rooms (open plan)

`scenes/manor.tscn` + `scripts/manor.gd`, built on `style_test.gd` for the look. Above ground the Manor is **one open
floor plan** (the user's sketch, Oct 2026) instead of a hall with a wall of doors: rooms flow into each other.

```
  LIBRARY  |  .  CELLAR STAIRS (descend)  .  |   CHAPEL (windows in its north wall)
           =                                 =
  ---------|          GREAT HALL             |----------------
           |                                 >>> CRYPT STAIRS (down)
  TRAINING =                                 |
  YARD (Blood Basin)                         |
           |                                 =  SERVANTS' QUARTERS (the butler's shop)
```

- `data/manor_layout.json` holds the plan: area rects (one cell = 1 m; areas one cell apart, that cell becomes wall),
  openings (walkable rects bridging the gap; `blocked` ones get a barricade), stairs (walkable rects with a trigger and a
  `down` direction), each room's furnishing spot, the Basin, candle spots and the arrival points per stairs.
- `scripts/manor_map.gd` builds it: a walkable grid (collision slides along walls), a floor cut away outside the plan and
  over the stairs, and the walls, each with a pale stone cap. **Walls between rooms stand full height and solid, and
  fade** (alpha-hash dither, `FADED_ALPHA`) while you are in the room whose floor they hide (the 4 cells north of them),
  so from the hall you see only part of the Library, and inside it the wall dithers away. In an opening or on stairs
  the room you came from counts. Outer walls (no floor south of them) are cut down instead: only as tall as the blocked
  ground north of them allows (`tan 50` per cell, 0.5 to 4 m), so the outer north walls stand full height and the south
  edge is knee-high. Stairs are steps
  going down into the dark with a coloured light at the bottom.
- The camera follows the hero, clamped to the plan's edges. Walking into a room names it (and its tier); there are no
  doors to announce it.
- Each room's furnishing (`manor_station.gd`) stands in its area at scale 1.0, under a dust sheet until restored; stand by
  it and press **E / pad Y** for the restore screen (`manor_menu.gd`). Restoring warms its light and lights a candle per
  tier. Each room has a tinted light of its own.
- **Stairs instead of doors** for what lies below: the Crypt stairs (east side of the hall) load the Crypt, a separate
  area (the same scene with Engine metadata `manor_area` = `crypt`; `underground` in the layout); the glowing circle there
  leads back up, to the top of the stairs. The cellar stairs (north wall) start a run; a run's result screen and the pause
  menu bring you back up them.
- An area with no `room` is drawn (dark floor, walls) but sealed, and a `blocked` opening gets fallen beams. Nothing
  uses either now that the Servants' Quarters are built.
- Adding a room above ground = a `manor.json` entry plus an area in the layout with `room`, `station` and an opening to
  the hall (and dressing in `manor_station.gd` for a new kind). Below ground = an `underground` id plus stairs.
- Art (Oct 2026, docs/MANOR_ART.md): each area names its floor and wall art in the layout (`floor`, `wall`, plus the
  plan's `wall_top`), PixelLab tilesets cut by `tools/make_manor_assets.py` into variant strips and mixed at random.
  Each room's furnishing and the props around it are sprites laid out by `data/manor_dressing.json` (ruined art at
  tier 0, restored after; greyed while ruined); `decals` in the layout scatter dust and wax on the floor. The Basin and
  the fallen beams are sprites too. The stairs are still 3D blocks.
- Windows (`windows` in the layout, [x, z] on a north wall's face): red stained glass (`tools/make_manor_window.py`
  draws a placeholder; `raw/manor/window.png` replaces it) with a shaft of red light falling through: additive sheets
  (`assets/shaders/light_ray.gdshader`) widening to the floor plus a red spotlight for the pool and the fog. Two in
  the hall's north wall, two in the Library's, two in the Chapel's (it swapped places with the Training Yard to get an
  outside north wall: only north walls face the camera).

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
Basin opening the picker), coin drops, the Sanctum opening the shop and banking only when asked, losing coin on death,
and walking into the Servants' Quarters. `tools/shop_sim.gd` checks the shop: prices, stock, locks, the draught, candle
and tonic (on for one room, then off), banking, keeping, and the pact reroll. `tools/manor_shots.gd` takes screenshots.

## Planned

- **The butler in the Sanctum**: a sprite for him (MANOR_ART.md section 7); today only the panel says he is there.
- **Cellar / dining hall** (potions: longer-lived, start with one).
- **Story gating**: restoring a room also needs a find from a biome (a ledger, a key, a portrait), added once there is more
  than one biome.
- Chests and other coin sources, and real art for the hall, the stations and the coin.
