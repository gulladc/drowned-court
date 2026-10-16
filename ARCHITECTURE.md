# Architecture

Early stage: this describes what exists now and the intended direction. Update it as the code grows.

## Layout

```
project.godot            Godot project (Forward+, autoload InputSetup)
scenes/                  .tscn files (kept thin; scenes mostly attach scripts)
scripts/
  input_setup.gd         Autoload. Registers all input actions (keyboard, mouse, controller)
  style_test.gd          Phase 0 scene: builds a lit gothic room entirely in code
assets/
  palettes/              Locked palettes (JSON name -> hex)
  sprites/               Sprite sheets (PNG) + metadata (JSON: frame size, animations)
  tiles/                 Tilesets (one row of 32x32 cells)
  props/                 Single-image props
tools/
  pixel_import.py        Grid snap + palette snap + alpha cleanup + audit (--check)
  make_placeholder_art.py  Procedural placeholder sprites in the locked palette
tests/                   Python tests for the pipeline
docs/                    Design doc and phase notes
```

## Rendering model (HD-2D)

- Gameplay happens on the XZ plane. Y is up. One world unit (1 m) = 32 pixels.
- Sprites are `Sprite3D` / `AnimatedSprite3D` with nearest filtering, hard alpha cut, shaded (so lights affect them),
  standing on a root node whose origin is the feet; a lean pivot at the feet tilts them back about 18 degrees to face the fixed camera. Shadows come only from real lights (no blob shadows).
- Camera never rotates. Narrow FOV, long distance, tilt ~50 degrees.
- Mood comes from `Environment` (volumetric fog, glow, tonemapping) and `CameraAttributesPractical` (depth of field),
  plus dynamic `OmniLight3D` for candles and horror glows.

## Planned direction (not built yet)

- `systems/`: sanity, pacts, run state, loot (data-driven, no scene dependencies)
- `entities/`: player, enemies (state machines), projectiles
- `data/`: pacts, enemies, items as JSON/resources
- `ui/`: HUD, pact selection, hub menus (controller-navigable)
- Signals up, calls down. Systems expose signals; UI and effects listen.
