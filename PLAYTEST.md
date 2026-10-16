# The Drowned Court: playtest build

A work-in-progress gothic action roguelite (working title). Fight through a flooded, cursed manor, strike bargains
(pacts) for power, and try not to lose your mind. Everything, code and art, is made with AI tools as an experiment,
so rough edges are expected. Thanks for helping test it.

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
| Pause | Esc | Start |
| Menus | Mouse, arrows + Enter | Stick or d-pad + A |

## What a run looks like
Three combat rooms, a Sanctum where you choose a pact, then the boss, the Drowned Matriarch. Your health is the red
bar. Your **sanity** is the purple bar. Some enemies and every pact cost sanity, and the lower it gets the faster you lose
it, but low sanity also makes you stronger and shows you things that are not there. At zero your mind empties and you
must fight your Hollow Self (once per run); win and you go on, scarred. Empty twice and the run ends.

## What to try
- Dash through attacks (you are briefly invulnerable) and attack right out of a dash.
- Watch the telegraphs: each enemy shows where it will hit. Can you read them in time?
- Find the Pale Watcher (it charges an orb you can dodge) and the Drowned Cantor (it sings; kill or interrupt it
  before the pulses get big).
- Take a pact at the Sanctum and see how it changes the boss fight.
- Let your sanity fall on purpose and see what changes, then try the Hollow Self fight: dash through the violet lanes,
  sidestep the crescent waves, and watch for the echoes in the second half.

## Feedback I'm hoping for
- Does combat feel responsive and fair? Where did it feel clunky?
- Can you tell when an enemy is about to hit you? What gave it away?
- Is the sanity system clear? Did you understand what was helping or hurting you?
- Too easy, too hard, or about right? Which room or enemy spiked?
- Did anything confuse you, look wrong, or break?
- Would you keep playing? What would you want next?

## Run log
The game writes one line per finished run (how it ended, room, pact, sanity, damage per room) to `run_log.jsonl` in
the game's save folder. On Windows: press Win+R, paste `%APPDATA%\Godot\app_userdata\The Drowned Court` and press
Enter. If you are happy to, send me that file after a play session. It has no personal information.

## Known gaps
Sound effects are placeholders and there is no music. There is no title screen yet.

## The Manor (build 0.5.1)

The game now starts in the Manor, the family's ruined great hall.
- Walk into a door (Library, Chapel, Crypt) to enter that room, stand by its furnishing and press **E** (pad **Y**) to
  restore it with coin. The glowing circle at the bottom of a room leads back to the hall. The cellar door at the top right starts a run.
- Restoring everything is meant to take a long time (about 4,000 coin in all).
- Enemies drop **coin**. It is lost if you die before the Sanctum banks it (arriving at the Sanctum sends it home) and kept if
  you die after. A victory banks everything.
- Your progress is saved in `meta.json` next to `run_log.jsonl` (see the Run log section above). Delete it to start over.
- Worth telling me: does the coin come in at a good pace, which room you restore first and why, whether losing the coin before
  the Sanctum feels fair, and whether the hall reads as a ruin coming back to life.
