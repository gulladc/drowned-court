# The Drowned Court

![The Drowned Court title screen](docs/title.png)

A gothic, Lovecraftian action roguelite in the spirit of Diablo: a fixed tilted camera over lit pixel-art sprites, run-based
progression, pacts that trade power for sanity, and a mind that frays the more you use it. Built in Godot 4.3 as a personal,
non-commercial experiment in making a game entirely with AI tools (code and art).

<p align="center">
  <img src="docs/gameplay.gif" width="720" alt="Combat in The Drowned Court">
</p>

**Playtesters:** see [PLAYTEST.md](PLAYTEST.md) and grab the latest build from the Releases page.

## For developers
- Engine: Godot 4.3+ (Forward+), GDScript with static typing. Main scene: `scenes/slice.tscn`.
- Design source of truth: `docs/GAME_DESIGN.md`. Working rules for AI sessions: `CLAUDE.md`.
- Content is data-driven (`data/`): enemies, pacts, rooms, sanity.
- Checks: `python3 -m unittest discover -s tests`, `gdparse scripts/*.gd && gdlint scripts`,
  `godot --headless --path . --import`.
- Releasing a build: `docs/RELEASING.md`.
