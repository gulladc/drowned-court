# The Drowned Court: playtest build

A work-in-progress gothic action roguelite (working title). You are the last heir of a drowned noble house: fight
through the flooded halls beneath your family's manor, strike bargains (pacts) for power, try not to lose your mind,
and rebuild the manor between runs. Everything, code and art, is made with AI tools as an experiment, so rough edges
are expected. Thanks for helping test it.

## Run it
Download the latest `DrownedCourt-x.y.z-win.zip` from the **Releases** page, unzip it, and run `DrownedCourt-x.y.z.exe`.
No install and no Godot needed. Windows may say "Windows protected your PC" because the game is unsigned: click
**More info**, then **Run anyway**. If the game crashes, run the `.console.exe` version (if included) and send me the text
in the black window.

## Controls
| | Keyboard and mouse | Controller |
|---|---|---|
| Move | WASD | Left stick |
| Aim | Mouse | Right stick |
| Attack | Left click or J | X |
| Dash | Space | A |
| Blood Plague (hold to aim, release to throw) | Q or right click | B |
| Wave of Blood | E | Y |
| Restore a Manor room | E (stand by the furnishing) | Y |
| Pause | Esc | Start |
| Menus | Mouse, arrows + Enter | Stick or d-pad + A |

## The Manor
The game starts in the great hall of your family's ruined manor. Walk into a door to enter the **Library**, the
**Chapel** or the **Crypt**; the glowing circle at the bottom of a room leads back to the hall. The **cellar door** at
the top right starts a run, and when a run ends the result screen (or the pause menu) brings you home.

Stand by a room's dust-covered furnishing and press E (pad Y) to restore it with coin. Each room has three tiers:
- **Library:** unlocks pacts. Half of them start locked.
- **Chapel:** your sanity drains more slowly, pact costs included.
- **Crypt:** more maximum health; the last tier also makes potions heal more.

Restoring everything is meant to take a long time, roughly 30 winning runs.

## What a run looks like
Three combat rooms, a Sanctum where you choose a pact, then the boss, the Drowned Matriarch.

Everything you need sits in one cluster at the bottom centre of the screen:
- **Health** is the red globe on the left. Dropped potions heal you, but they fade after 12 seconds.
- **Blood** is the globe on the right. Every enemy your swing connects with gives Blood, kills give more. It drains
  slowly all the time and quickly once you stop fighting, so spend it while you have it.
- Between them are your **sanity** (the purple bar), your two abilities, and the dash meter (the thin blue line). An
  ability box is bright red when ready, grey while cooling down, and dark red when you lack the Blood for it.

**Sanity:** some enemies and every pact cost sanity, and the lower it gets the faster you lose it. Low sanity also makes
you stronger and shows you things that are not there. At zero your mind empties and you must fight your Hollow Self
(once per run); win and you go on, scarred. Empty twice and the run ends.

**Coin:** enemies drop it; walk close to collect it, and when a room is won it all flies to you. Coin you carry is at
risk: arriving at the Sanctum sends it home, and a victory banks the rest. Die before the Sanctum and you lose it.

**Abilities:**
- **Blood Plague** (25 Blood): hold the button and a red lane shows where the clot will fly; let go to throw it. It
  passes through every enemy in its path, and each one rots for a few seconds. Infect a Witness, then break line of
  sight.
- **Wave of Blood** (35 Blood): fires on the press, hurting and shoving back everything close around you.

## What to try
- Dash through attacks (you are briefly invulnerable) and attack right out of a dash.
- Watch the telegraphs: each enemy shows where it will hit. Can you read them in time?
- Line up Blood Plague through a crowd, and save Wave of Blood for when you get surrounded.
- Find the Pale Watcher (it charges an orb you can dodge) and the Drowned Cantor (it sings; kill or interrupt it
  before the pulses get big).
- Take a pact at the Sanctum and see how it changes the boss fight.
- Let your sanity fall on purpose and see what changes, then try the Hollow Self fight: dash through the violet lanes,
  sidestep the crescent waves, and watch for the echoes in the second half.
- Restore a Manor room and feel the difference on your next run.

## Feedback I'm hoping for
- Does combat feel responsive and fair? Where did it feel clunky?
- Can you tell when an enemy is about to hit you? What gave it away?
- How often did you use each ability? Did hold-to-aim feel good, and did either ability feel pointless or too strong?
- Is the sanity system clear? Did you understand what was helping or hurting you?
- Is anything on the HUD hard to read or in the way?
- Does coin come in at a good pace, and does losing it before the Sanctum feel fair? Which Manor room did you restore
  first, and why?
- Too easy, too hard, or about right? Which room or enemy spiked?
- Did anything confuse you, look wrong, or break?
- Would you keep playing? What would you want next?

## Run log and save
The game writes one line per finished run (how it ended, room, pact, sanity, damage per room, coin, abilities used) to
`run_log.jsonl` in the game's save folder. On Windows: press Win+R, paste `%APPDATA%\Godot\app_userdata\The Drowned Court`
and press Enter. If you are happy to, send me that file after a play session. It has no personal information.

Your Manor progress and banked coin are saved in `meta.json` in the same folder. Delete it to start the Manor over.

## Known gaps
Sound effects are placeholders (both abilities borrow the sword's sound) and there is no music. There is no title
screen yet. The Manor, the coin, the abilities and the HUD use placeholder art, and the notes in the Manor rooms are
placeholder text.
