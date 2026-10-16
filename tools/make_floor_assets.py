#!/usr/bin/env python3
"""Cut the PixelLab terrain set, brick wall and decals out of raw/tiles into game-ready assets.

- raw/tiles/terrain_set.png: 32px cells; cell (0,3) is the plain stone fill (seamless), (1,3) the water fill.
- raw/tiles/brick_wall.png: 48px object with a 1px transparent border; the 46x46 interior is the wall tile.
- raw/tiles/decal_*.png: 48px decals on transparent; trimmed to their content.
Builds assets/palettes/gothic_floor.json (gothic_base + every color used by these art files) so the art keeps its
exact look, then writes assets/tiles/floor_stone.png, wall_brick.png, pit_set.png and assets/decals/*.png.
Run from the project root: python3 tools/make_floor_assets.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

RAW = Path("raw/tiles")


def trim(img: Image.Image) -> Image.Image:
    box = img.getbbox()
    return img.crop(box) if box else img


def colors_of(img: Image.Image) -> set[tuple[int, int, int]]:
    a = np.array(img)
    return {tuple(int(v) for v in p[:3]) for p in a.reshape(-1, 4) if p[3] > 0}


def main() -> int:
    terrain = Image.open(RAW / "terrain_set.png").convert("RGBA")
    floor = terrain.crop((0, 96, 32, 128))
    wall = Image.open(RAW / "brick_wall.png").convert("RGBA").crop((1, 1, 47, 47))
    decals = {n: trim(Image.open(RAW / f"decal_{n}.png").convert("RGBA")) for n in ("crack", "blood", "rubble", "pebbles")}

    pal = json.loads(Path("assets/palettes/gothic_base.json").read_text())
    pal["name"] = "gothic_floor"
    pal["note"] = "gothic_base plus the exact colors of the PixelLab floor, wall and decal art. For environment art only."
    used: set[tuple[int, int, int]] = set()
    for img in [floor, wall, *decals.values()]:
        used |= colors_of(img)
    existing = {tuple(int(h[i : i + 2], 16) for i in (1, 3, 5)) for h in pal["colors"].values()}
    for i, c in enumerate(sorted(used - existing)):
        pal["colors"][f"env_{i:02d}"] = "#%02x%02x%02x" % c
    Path("assets/palettes/gothic_floor.json").write_text(json.dumps(pal, indent=2) + "\n")

    Path("assets/tiles").mkdir(exist_ok=True)
    Path("assets/decals").mkdir(exist_ok=True)
    floor.save("assets/tiles/floor_stone.png")
    wall.save("assets/tiles/wall_brick.png")
    terrain.save("assets/tiles/pit_set.png")
    for n, img in decals.items():
        img.save(f"assets/decals/{n}.png")
    print(f"palette gothic_floor: {len(pal['colors'])} colors; wrote floor {floor.size}, wall {wall.size}, "
          f"decals {[f'{n}:{i.size}' for n, i in decals.items()]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
