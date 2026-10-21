# Working Title: THE DROWNED COURT

A run-based action roguelite. You are a vampire descending through the flooded ruins beneath your own decaying manor, bargaining with things older than your bloodline while your sanity frays. Dark gothic horror with Lovecraftian dread, rendered as pixel-art HD-2D.

Personal project. Not for sale. Primary goal: learn how far AI tools can take a complete game, code and assets.

---

## 1. Design Pillars

1. **Sanity is the second health bar.** Losing it is dangerous but also empowering. Every run is a decision about how much mind to spend for power.
2. **Every upgrade has a price.** Pacts give big power and a lasting curse. Builds are defined by what you gave up.
3. **Mood over fidelity.** Light, fog, and silhouette carry the look. Sprites can be modest if the lighting is great.
4. **Short, replayable runs.** 15 to 20 minutes per run, with real progress between runs.
5. **Small and finishable.** Cut scope before cutting polish on the core loop.

---

## 2. Camera and Presentation (HD-2D)

- Godot 4, 3D scene with 2D pixel sprites as billboards. Gameplay logic runs on a flat plane.
- Fixed tilted perspective camera, roughly 50 degrees, no rotation.
- Characters about 48 to 64 px tall. Enemy sprites scale by size class. Tiles 32 px grid.
- One locked palette per biome, enforced by an import script (palette snapping, pixel-grid snapping).
- Rendering effects: dynamic lights (candles, glow from horrors, player light), depth of field (tilt-shift), bloom, volumetric-style fog, floating dust and ember particles, subtle vignette.
- Sanity affects presentation (see section 4).

---

## 3. Core Loop

**Run:** Descend through 4 depths. Each depth has 3 to 4 combat rooms, then a Sanctum (pact offer and rest), then a depth boss or elite on the final depth. About 15 to 20 minutes.

**Between runs:** Return to the Manor hub, spend run rewards on permanent upgrades, unlock new pacts, abilities, and starting options, then descend again.

**In a room:** Enter, fight waves or a set encounter, collect drops, pick an exit. Some exits are marked with a risk or reward icon (more sanity loss for better rewards).

---

## 4. Player and Combat

Real-time, top-down-ish action combat. Mouse and keyboard first, controller later.

- **Move:** WASD.
- **Basic attack:** Fast melee with a short combo (claws or a blade). Aimed at the cursor.
- **Dash:** Short invulnerable dash with a cooldown.
- **Two active abilities:** Cost Blood. Unlockable and swappable at the start of a run.
- **Blood:** Ability resource. Gained by hitting and killing enemies. Drains slowly all the time and fast out of combat
  (decided Oct 2026: abilities are strong, so Blood must not pile up; see `docs/ABILITIES.md`).

**Abilities (decided Oct 2026; Blood and the starters built in 0.6.0, see `docs/ABILITIES.md`).** Two equipped at a time,
chosen before a run; the pool grows through the Training Yard (see section 7).

| Ability | Status | Effect |
|---|---|---|
| Wave of Blood | starter, built | Circular burst that damages everything in a small radius around you. The "surrounded" answer. |
| Blood Plague | starter, built | Skill shot (hold to aim, release to throw): a medium-size, short-range projectile that pierces, infecting every enemy in its path with damage over time. The only ranged tool; infect a Witness, then break line of sight. |
| Feral Thirst | Training Yard, built | Timed buff (not a toggle): basic attacks leech health for a few seconds. No healing cap; the timer and attack speed bound it. Leech counts once per swing (strongest hit), not per enemy, so packs do not multiply it (decided; revisit if it feels weak). |
| Blood Price | Training Yard, built | Pay health instead of Blood for a heavy, slow strike. |
| Hemorrhage | Training Yard, built | Detonate every Blood Plague infection at once. |
| Glamour | Training Yard, later | Charm the nearest enemy to fight for you for 5 s. Needs enemy factions and retargeting; bosses immune. |

Cut: *Open the Eye* (a forbidden ability turning Witness stares on enemies) only works while a Witness is alive, so too
few uses. Forbidden abilities still need a design.
- **Health:** Standard. Restored rarely (Sanctum, specific drops).

### Sanity

Sanity is a 0 to 100 meter. It drains from:
- Line of sight to **Witness** enemies (horrors whose presence erodes the mind).
- Taking pacts (each pact has a sanity cost).
- Using forbidden abilities.
- Choosing risky room exits.

**Decisions (Oct 2026):** no passive or time-based drain (timers are rarely fun; speedrunning stays optional). Losses accelerate as sanity falls (every loss is multiplied by how empty the meter already is), so cheap power from low sanity snowballs into danger. See `docs/SANITY.md`.

It restores from:
- Candle shrines and Sanctum rests.
- Specific kills or items.
- Spending resources at the Manor between runs (sets starting sanity and max).

**Thresholds** (effects grow as sanity falls):

| State | Sanity | Effect |
|---|---|---|
| Lucid | 100 to 70 | Normal. No bonuses. |
| Uneasy | 69 to 40 | Mild visual distortion. Small damage bonus. Whisper audio. |
| Fraying | 39 to 15 | Hallucinated enemies appear (harmless, but distracting). UI occasionally lies (false health or cooldown readouts). Larger damage bonus and access to forbidden abilities. |
| Broken | below 15 | Heavy distortion. Maximum power bonus. Enemy Witnesses become much more dangerous. |
| Unmoored | 0 | **Final stand.** The player is consumed and a boss-style fight begins: you become a horror, or the horror takes you, with its own health bar, attack patterns, and a short window to survive. Winning it restores a small amount of sanity and lets the run continue (with a lasting scar curse). Losing it ends the run. |

The design goal: players should want to be somewhat insane, but not too insane.

---

## 5. Pacts

At each Sanctum, the player is offered 3 pacts from patrons. Each pact has a **Boon**, a **Curse**, and a **Sanity Cost**. Pacts persist for the run and can stack, with synergies by patron.

**Starting patrons (vertical slice target: 3 patrons, 4 pacts each):**

| Patron | Theme | Boons lean toward | Curses lean toward |
|---|---|---|---|
| The Drowned Choir | Water, tentacles, song | Area damage, slows, healing over time | Reduced max health, noise that draws enemies |
| The Hollow Moon | Madness, light, hallucination | Crit chance, damage while insane, reveal hidden things | Faster sanity drain, more hallucinations |
| The Pale Court | Vampiric elders, blood | Blood generation, lifesteal, stronger abilities | Healing from sources is reduced, blood decay faster |

Example pact: *Choir's Lullaby.* Boon: attacks leave a slowing pool of water. Curse: your max health is reduced by 20%. Sanity cost: 10.

---

## 6. Enemies

Three tiers.

- **Mundane:** Ghouls, cultists, plague hounds. Simple melee and ranged behaviors. Do not drain sanity.
- **Witnesses:** Eldritch horrors that drain sanity while visible. Must be killed, avoided, or broken from line of sight. Often slow but dangerous.
- **Elites and Bosses:** Pattern-based fights with clear telegraphs.

**Vertical slice roster:** 3 mundane types, 1 Witness type, 1 elite, 1 boss.

---

## 7. The Manor (Meta Layer)

**Decided Oct 2026; details in `docs/MANOR.md`.** The vampire returns to his family's estate, from before he was turned, and
finds it abandoned and falling apart. He learns how the house fell by exploring the biomes around and beneath it. The Manor is
a walkable hall with a door to each ruined room, every room its own area, each restorable in tiers for a themed set of perks (a full restoration is meant to take dozens of runs):

- **Library:** unlocks pacts (and later abilities and loadouts).
- **Chapel:** sanity. **Crypt:** health and potions. (Built.)
- **Training yard** (abilities): built as a room with the Blood Basin, where you choose which two abilities to equip; its
  tiers teach Feral Thirst, Blood Price and Hemorrhage (all built Oct 2026).
- **Cellar / dining hall** (potions), **Servants' quarters** (economy). (Planned.)
  Build order (Oct 2026): Blood and the two starter abilities, then the Training Yard, then the in-run vendor, then
  Servants' quarters (its perks mostly modify the vendor).

Currency is one currency, **Coin** (the working name Ichor was dropped), from enemy drops and later chests. Coin is at risk
until banked: the Sanctum sends what you carry home, a victory banks the rest, and dying loses what you still carry. Later a
vendor lets you spend coin in the run instead of banking it. Restoring a room will eventually also need a story find from a
biome. Manor appearance improves as rooms are restored, which is also the visible progress marker.

---

## 8. Content Scope

**Vertical slice (Milestone 1):** One depth, 3 rooms, 1 Sanctum with pacts, 1 boss, sanity system at basic fidelity, no Manor.

**Full v1 (target):** 4 depths with distinct palettes and tilesets, 3 patrons with 4 to 5 pacts each, 8 to 10 enemy types, 3 bosses, full sanity effects, working Manor with upgrades, save system.

**Out of scope:** Multiplayer, voiced dialogue, a large narrative campaign, fully procedural levels (use hand-built room templates with randomized selection and layout variants).

---

## 9. Production Plan

| Phase | Goal | Done when |
|---|---|---|
| 0. Style test | Prove the pixel HD-2D pipeline | One character with idle, walk, and attack animations, one enemy, one tileset, one lit gothic room. Looks good. |
| 1. Vertical slice | Core combat is fun | Movement, attacks, dash, 2 enemy types, one room, drops. Five minutes of play is enjoyable. **DONE** (see `docs/PHASE1.md`). |
| 2. Run structure | A full run is playable | Room flow, Sanctum, pacts, one boss, win and loss states. **BUILT** (needs playtest; boss art pending, see `docs/PHASE2.md`). |
| 3. Sanity | The hook works | All thresholds and effects, Witness enemies, shrines. **FIRST PASS BUILT** (see `docs/SANITY.md`). |
| 4. Manor | Meta progression | Hub scene, upgrades, unlocks, save and load. |
| 5. Content and polish | Fill it out | Remaining depths, patrons, enemies, audio pass, game feel tuning. |

Cut order if scope gets tight: Servants, then extra depths, then extra patrons.

---

## 10. Decisions and Open Questions

**Decided:**
- 0 sanity triggers a boss-style final stand (see section 4).
- Controller support is in v1. Input must go through Godot's input action map from day one, with no hardcoded keys, and UI must be navigable without a mouse.
- Story and lore are delivered mostly through item notes (flavor text on pacts, relics, and drops, plus notes found in the Manor). No cutscenes or dialogue trees.
- Audio direction is choral: layered choir and drones for ambience, with the Drowned Choir patron as a natural musical motif.

- Combat feel (Phase 1 playtest): mouse/stick aim with four-direction art; dash is a vampire-to-bat-swarm morph (~4.8 m, brief invulnerability, cancels attacks); heavy enemies telegraph with a long wind-up, light enemies with a short one; the hero's swing arc is a thin hidden-at-rest indicator.
- Enemy telegraphs: Drowned Thing = rune seal on the floor; cultist = pale-blue cone that fills over the wind-up plus a lantern flare. Enemies leave a corpse pile that lingers 6-8 s.
- HUD (Oct 2026, first pass): one cluster at the bottom centre so a single glance reads it all: Diablo-style globes,
  health left and Blood right, flanking the sanity bar, the two ability boxes and the dash meter. Pacts and scars sit top left. Built in
  `scripts/hud.gd`; placeholder look, a later art pass will replace it.
- Art rule: sprite sheets stay on locked palettes (extended per enemy family); unlit VFX art may keep its own colors.

- Phase 2: hand-built set-encounter rooms; pacts have real boons and curses with sanity cost shown but not yet active; death restarts the whole run; the user designs the boss. Boss (Drowned Matriarch) fights with distance-based attacks: close-range melee (cone cleave, 360 degree thrash) and rune seals scattered across the room that detonate after a delay, so both hugging her and kiting her are punished.

**Open:**
- Final title (can wait).
- ~~Exact design of the final stand~~ DECIDED: a separate entity, your Hollow Self (translucent, larger, hero's moveset plus seals), fought one-on-one with no timer; win = ~25 sanity + a scar, once per run; a pact too costly to afford can trigger it on purpose. See docs/SANITY.md.

---

## 11. AI Working Conventions

- This file is the source of truth for design. Update it when decisions change.
- Keep a separate `ARCHITECTURE.md` and `CLAUDE.md` in the repo for code structure, naming, and rules.
- Commit to git after every working change. Never leave the project in a broken state at the end of a session.
- Build the feedback loop early: ability to run the game, capture screenshots, and read logs.
- Data-driven content: enemies, pacts, and items defined in data files (JSON or Godot resources), not hardcoded.
- Generated assets go through the import script before use (palette snap, grid snap, naming convention).
