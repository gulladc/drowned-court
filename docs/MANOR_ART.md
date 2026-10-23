# Manor art pass: PixelLab prompts

**Status (Oct 2026):** batch 1-3 are in the game. `python3 tools/make_manor_assets.py` turns `raw/manor/` into
`assets/tiles/manor/` (variant strips), `assets/props/manor/`, `assets/decals/manor/` and `gothic_manor.json`; placement
is `data/manor_layout.json` (floors, walls, hall decals) and `data/manor_dressing.json` (each room's furniture).
Still missing: `side_shelf.png`,
`candelabra.png` (both optional). Optional: `window.png` (about 32x60, upright gothic window, front view) to
replace the drawn placeholder. Tilesets came out as PixelLab block tiles (a 4x4 grid of 32x24 cells, top face over
a side face); the tool keeps only the 30x14 top faces, so make new ones the same way or as flat 32x32 tiles and adjust
`FACE` in the tool.

Everything in the Manor except the candles, the hero and the stone floor/brick wall is placeholder 3D boxes. This is
the shopping list, in priority order, with a prompt for each. Save what you keep in `raw/manor/` under the file name
given; I import it (palette, cleanup), wire it in and take screenshots.

## How the Manor uses art (read once)

- **Scale: 32 px = 1 m.** The hero is about 64 px tall (2 m). A doorway is ~3 m wide, a bookshelf ~3 m tall.
- **Camera: fixed, tilted about 50 degrees, looking north.** Two kinds of art follow from that:
  - **Upright things** (furniture, dummies, the basin, beams) are flat sprites standing up and leaning slightly toward the
    camera, like the candles and the hero. Draw them **front-facing, seen a little from above (3/4 view)**. In PixelLab
    pick the *low top-down* view (or "front, high angle" in a plain image prompt). Feet / base at the bottom edge.
  - **Flat things** (floor tiles, rugs, floor decals, wall tops) lie on the floor. Draw them **straight top-down**
    (*high top-down* / top-down tileset).
- **Transparent background** on everything except seamless tiles. Hard pixel edges, no anti-aliasing.
- **Colours:** stay muted (the shared style sentence). I build a Manor palette from what you keep, like the floor art's
  `gothic_floor.json`, so you do not need to match exact colours, only the mood.
- **Ruined and restored:** each room's centrepiece needs **two images of the same object**, same size and framing:
  *ruined* (under a dust sheet, broken) and *restored*. Make the restored one first, then use it as the reference /
  init image for the ruined one so they line up. Candles and light still mark each tier in between.
- Generate several, keep the best; bring me rejects too if a detail is right, I can composite.

**Shared style sentence** (end every prompt with it; same one as the run art):
> dark gothic horror pixel art, limited muted palette with deep purples, charcoal, crimson and teal accents, hard pixel
> edges, no anti-aliasing, no outline glow

Add `transparent background` for objects, and `seamless tileable texture` for tiles.

---

## 1. Floor tiles (highest impact)

Seamless 32x32, straight top-down, one per room so each room reads as a different place the moment you walk in.
PixelLab: the **Tileset** tool (as for the current stone floor), keep the fill tile. Code change on my side: a floor per
area (small).

| File | Room | Prompt |
|---|---|---|
| `floor_hall.png` | Great Hall | seamless tileable top-down floor texture, 32x32, large worn grey-blue flagstones of a ruined noble great hall, faint old wax and dirt in the joints, a few hairline cracks, [style] |
| `floor_library.png` | Library | seamless tileable top-down floor texture, 32x32, dark oak parquet in a herringbone pattern, scuffed and dusty, warped boards, [style] |
| `floor_chapel.png` | Chapel | seamless tileable top-down floor texture, 32x32, cold pale stone chapel tiles in a diamond pattern with dark slate inlay, worn smooth, damp stains, [style] |
| `floor_yard.png` | Training Yard | seamless tileable top-down ground texture, 32x32, packed dark sand and dirt of an old training yard, scattered straw, small pebbles, boot scuffs, [style] |
| `floor_servants.png` | Servants' quarters | seamless tileable top-down floor texture, 32x32, rough narrow pine floorboards, rotten and stained, gaps between boards, [style] |

Optional variants for any of them (cracked, stained) as extra tiles: I mix them in at random so big rooms do not
look repetitive.

## 2. Walls and wall tops

The walls are boxes textured all round with one tile (world-space, 32 px per metre).

| File | Prompt |
|---|---|
| `wall_manor.png` (32x32 or 48x48) | seamless tileable gothic manor wall texture, front view, dark cut stone blocks with mortar, moss and water stains, a little crumbling, [style] |
| `wall_library.png` (optional) | seamless tileable wall texture, front view, dark carved wood panelling, tall vertical panels, worn varnish, [style] |
| `wall_top.png` 32x32 | seamless tileable top-down texture, 32x32, the flat top of a thick stone wall: weathered coping stones, cracked, dusty, [style] |

`wall_top` replaces the plain grey cap you see on every wall, so it matters more than it sounds.

## 3. Room centrepieces (ruined + restored each)

Upright, front-facing 3/4 view, transparent background, base at the bottom. Two files each: `_ruined` and `_restored`.

| Files | Size (px) | Restored prompt | Ruined prompt (use restored as reference) |
|---|---|---|---|
| `bookshelf_*.png` | 96 wide x 112 tall | tall gothic bookcase of dark carved oak, front view seen slightly from above, packed with old leather books, a ladder rail, brass fittings, candle on a shelf, [style], transparent background | the same bookcase ruined: draped in a grey dust sheet, books spilled on the floor, a broken shelf, cobwebs, [style], transparent background |
| `altar_*.png` | 96 x 96 | gothic stone family altar, front view seen slightly from above, white altar cloth with crimson trim, tall brass cross and two candlesticks, carved stone front, [style], transparent background | the same altar ruined: covered by a stained dust sheet, cross fallen over, wax puddles, cracked stone, [style], transparent background |
| `tomb_*.png` | 96 x 64 | stone sarcophagus of a noble family, front view seen slightly from above, carved lid with a sleeping effigy, family crest on the side, [style], transparent background | the same sarcophagus ruined: lid pushed askew, cracked, dust sheet half over it, rubble, [style], transparent background |
| `dummy_*.png` | 48 x 72 | straw training dummy on a wooden post, crossbar arms, sackcloth head with a painted target, front view seen slightly from above, [style], transparent background | the same dummy ruined: slumped and split, straw spilling out, arm hanging off, [style], transparent background |

## 4. Room props (one state; tinted by the room's tier in code)

| File | Size (px) | Prompt (end with [style], transparent background) |
|---|---|---|
| `blood_basin.png` | 48 x 56 | stone pedestal basin filled with dark glossy blood, carved runes on the rim, a faint red glow, front view seen slightly from above |
| `reading_table.png` | 64 x 40 | heavy wooden reading table with an open book and a candle stub, front view seen slightly from above |
| `side_shelf.png` | 32 x 96 | narrow tall bookshelf seen from the side, end-on, books visible on its edge, for along a wall |
| `pew.png` | 64 x 40 | wooden chapel pew with a high carved back, front view from behind seen slightly from above |
| `small_tomb.png` | 64 x 40 | small stone burial slab with an inscription, seen slightly from above |
| `weapon_rack.png` | 48 x 64 | wooden weapon rack holding practice swords and a spear, front view seen slightly from above |
| `fallen_beams.png` | 64 x 64 | pile of fallen charred roof beams and broken planks blocking a doorway, seen slightly from above |
| `candelabra.png` | 24 x 56 | tall iron floor candelabra with three candles, front view (lit; I add the light) |

## 5. Flat floor pieces (straight top-down, transparent background)

| File | Size (px) | Prompt (end with [style], transparent background) |
|---|---|---|
| `rug_library.png` | 96 x 128 | top-down view of a long faded crimson rug with a gold border and frayed edges |
| `rug_chapel.png` | 64 x 144 | top-down view of a narrow purple aisle runner, worn through in places |
| `decal_dust.png` | ~48 | top-down view of a patch of grey dust and cobweb strands on a floor |
| `decal_papers.png` | ~48 | top-down view of scattered yellowed letters and torn book pages |
| `decal_wax.png` | ~32 | top-down view of old candle wax drips and a melted stub |
| `decal_straw.png` | ~48 | top-down view of loose scattered straw |

## 6. Light sources (candles and sconces, for the Manor and the run rooms)

**Status (Oct 2026):** in the game: `candle_stick`, `candle_pricket`, `candle_cluster` (each with `_unlit`),
`candle_lantern`, `sconce_double`, `sconce_gargoyle`, `sconce_lantern`. The tool writes `assets/props/lights/`
(lit, unlit, flame-only art and `lights.json`); `scripts/light_props.gd` builds them; sizes and odds are in
`data/light_props.json`. Run rooms: random floor lights (small ones on pit rims), 2-4 sconces on the north wall and on
masonry faces. Manor: candle spots at an outer north wall become sconces (not on walls between rooms, which fade, nor
beside windows); the rest are random floor lights, the same every visit. The restoration candles in front of each
centrepiece are candlesticks, unlit until their tier is restored. The shrine keeps its old candles. Not yet supported:
`.gif` flicker.

Today every light is the same 16x32 `candle.png`. These replace it with a mix: the code picks one at random per light,
puts sconces only on north walls, and finds the flame by its brightest pixels to hang the light there.

- **Names:** `raw/manor/candle_NAME.png` for things that stand on the floor, `raw/manor/sconce_NAME.png` for things on a
  wall. Optional, same size and framing: `candle_NAME_unlit.png` (for ruined rooms) and `candle_NAME.gif` (flicker).
- **Canvas:** 48x48 (the size your Manor props worked at), 64x64 for the candelabra. Ask for the object to fill the
  canvas height; I scale it in game, so a too-small object (a few blurry pixels) is the thing to avoid.
- **View:** floor pieces as the props, *low top-down* / "front view seen slightly from above". Sconces are seen
  **straight from the front** (they hang flat on the wall).
- **Same style:** use a kept Manor prop (`altar_restored.png` or `weapon_rack.png`) as the style reference image, and
  keep the shared style sentence.
- **Flames:** small and solid, a few pixels of yellow-white core inside orange. No glow halo or light pool: the game
  adds real light, and painted glow looks like a smudge.
- **Unlit:** take the lit image as the init image and inpaint just the flame with "unlit black wick, thin smoke".
- **Flicker (optional):** PixelLab's animate tool on the lit image, "candle flame flickering gently", 4 frames.

Every prompt ends with: `single object, centered, fills the canvas, [style], transparent background, no floor, no
cast shadow, no glow`.

| File | Prompt |
|---|---|
| `candle_stick.png` | one tall white wax candle in a tarnished iron candlestick with a drip tray, wax running down the side, small lit flame, front view seen slightly from above |
| `candle_cluster.png` | cluster of four melted church candles of different heights standing in a pool of old wax, small lit flames, front view seen slightly from above |
| `candle_pricket.png` | tall gothic brass floor pricket stand with one thick pillar candle, ornate tripod feet, small lit flame, front view seen slightly from above |
| `candle_skull.png` | squat melted candle on top of an old cracked skull, wax dripped over the brow, small lit flame, front view seen slightly from above |
| `candle_lantern.png` | small iron floor lantern with cracked glass panes and a candle burning inside, ring handle on top, front view seen slightly from above |
| `candle_bottle.png` | stub of a candle stuck in the neck of a dusty green wine bottle, thick wax drips, small lit flame, front view seen slightly from above (for the Servants' quarters) |
| `candelabra.png` (64x64) | tall wrought-iron floor candelabra with three curling arms and three lit candles, front view seen slightly from above |
| `sconce_iron.png` | single-arm wrought-iron wall sconce holding one lit candle, drip pan, mounting plate with rivets, straight front view, flat against a wall |
| `sconce_double.png` | two-armed tarnished brass wall sconce with a dented round reflector plate behind two lit candles, straight front view |
| `sconce_gargoyle.png` | small stone gargoyle head mounted on a wall, holding a lit candle in its jaws, straight front view |
| `sconce_torch.png` | iron wall bracket ring holding a burning wooden torch wrapped in pitch-soaked cloth, straight front view (for the dungeon) |
| `sconce_lantern.png` | iron wall arm with a small hanging lantern on a short chain, candle burning inside, straight front view |

## 7. Later (not needed yet)

- Stairs: the steps are 3D blocks today; a `stair_step.png` (seamless top-down worn stone step edge) would texture them.
- The Crypt below ground gets its own pass when it is built out.
- The Servants' Quarters (built Oct 2026 with placeholder furniture). Same style as section 3; the code reads them as
  `servants_table_ruined.png` / `servants_table_restored.png` once `data/manor_dressing.json` "pantry" points at them:

| Files | Size (px) | Restored prompt | Ruined prompt (use restored as reference) |
|---|---|---|---|
| `servants_table_*.png` | 96 x 64 | long plain servants' dining table of scrubbed pine with two benches, pewter plates, a candle stub and a ledger, a row of brass service bells on a board behind it, front view seen slightly from above, [style], transparent background | the same table ruined: one bench overturned, plates broken on the floor, the bell board hanging askew, plaster rubble and dust, [style], transparent background |
| `butler.png` | 48 x 72 | ghost of an old butler in a tailcoat, standing straight with a ledger under one arm, pale translucent blue-grey, faint glow, front view seen slightly from above, [style], transparent background | (one state: he stands in the Sanctum by the shop; not wired yet) |
- Wall hangings (portraits, banners) need wall decals, which the code does not support yet.

## Suggested order

1. `floor_hall`, `floor_library`, `floor_chapel`, `floor_yard` and `wall_top`: biggest visual change for the least art.
2. The four centrepieces (ruined + restored), then the Blood Basin.
3. Props and rugs, then decals.

Bring me batch 1 and I will wire per-room floors and the new wall tops, so you can judge them in the game before
doing the rest.
