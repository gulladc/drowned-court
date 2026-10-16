# Atmosphere pass

`scripts/atmosphere.gd` applies the mood; every number is in `data/atmosphere.json` (missing keys use code defaults).

- `ambient`, `moon`: how dark the room is and the cold fill light.
- `fog`: volumetric fog density and tint (also lit by the candles: `candle.fog_energy`).
- `grade`: contrast, saturation, and `split_tone` (0-1: cold shadows, warm highlights).
- `candle`: pool size (`range`), falloff (`attenuation`, higher is tighter), `energy`, `flicker`.
- `wet_floor` (`coverage`, `scale` = pool size (lower is bigger), `min_area` = smallest pool kept, in pixels): puddle `coverage`, how much they `darken`, their gloss (`roughness`, lower is glossier) and `ssr` reflections.
- `mist`: low drifting haze layers (`alpha`, `color`, `speed`, `height`). `dust` (drifting silt) and `embers` (spores off the candles): particle counts plus a `color` each, pale teal and sickly green by default.
- `vignette`: edge darkening strength.

F6 in game toggles the mist, dust, embers and grade so you can compare before and after.
Not per-room yet: all rooms share these settings. A `mood` block in each room file would be the next step, and the
sanity system (Phase 3) will drive the same values (fog, vignette, grade) at runtime.
