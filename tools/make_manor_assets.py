#!/usr/bin/env python3
"""Cut the PixelLab Manor art in raw/manor (docs/MANOR_ART.md) into game-ready assets.

- Tilesets (floor_*.png, wall_*.png): PixelLab block tiles, a 4x4 grid of 32x24 cells 33 px apart starting at (0, 4),
  each a top face (rows 1-14, cols 1-30 inside a 1 px outline) over a side face. Only the top face is used. Floors and
  the wall top are drawn foreshortened (low top-down), so their faces are doubled in height to stand for a square metre
  seen straight down (30x28); the wall faces stay 30x14 (stone courses on an upright wall). Each becomes a strip of
  its 16 variants in assets/tiles/manor/NAME.png with NAME.json (tile_w, tile_h, count); the game mixes them at random.
- Objects (centrepieces, props) go to assets/props/manor/, rugs and decals to assets/decals/manor/, trimmed to their
  content with hard alpha.
Builds assets/palettes/gothic_manor.json (gothic_floor + every color in the Manor art) so the art keeps its exact look.
Run from the project root: python3 tools/make_manor_assets.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

RAW = Path("raw/manor")
TILES = Path("assets/tiles/manor")
PROPS = Path("assets/props/manor")
DECALS = Path("assets/decals/manor")
CELL_X = [0, 33, 66, 99]
CELL_Y = [4, 37, 70, 103]
FACE = (1, 1, 31, 15)  # inside a cell: the top face, without the outline
FLAT_TILESETS = ["floor_hall", "floor_library", "floor_chapel", "floor_servants", "floor_yard", "wall_top"]
WALL_TILESETS = ["wall_manor", "wall_library"]
FLAT_PREFIXES = ("rug_", "decal_")


def hard_alpha(img: Image.Image) -> Image.Image:
    a = np.array(img.convert("RGBA"))
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    a[a[..., 3] == 0] = 0
    return Image.fromarray(a)


def trim(img: Image.Image) -> Image.Image:
    box = img.getbbox()
    return img.crop(box) if box else img


def faces(img: Image.Image, double: bool) -> list[Image.Image]:
    out = []
    for cy in CELL_Y:
        for cx in CELL_X:
            face = img.crop((cx + FACE[0], cy + FACE[1], cx + FACE[2], cy + FACE[3]))
            if double:
                face = face.resize((face.width, face.height * 2), Image.NEAREST)
            out.append(face)
    return out


def write_strip(name: str, tiles: list[Image.Image]) -> None:
    w, h = tiles[0].size
    strip = Image.new("RGBA", (w * len(tiles), h))
    for i, t in enumerate(tiles):
        strip.paste(t, (i * w, 0))
    strip.save(TILES / f"{name}.png")
    meta = {"image": f"{name}.png", "tile_w": w, "tile_h": h, "count": len(tiles)}
    (TILES / f"{name}.json").write_text(json.dumps(meta, indent=2) + "\n")


def colors_of(img: Image.Image) -> set[tuple[int, int, int]]:
    a = np.array(img)
    return {tuple(int(v) for v in p[:3]) for p in a.reshape(-1, 4) if p[3] > 0}


def main() -> int:
    for d in (TILES, PROPS, DECALS):
        d.mkdir(parents=True, exist_ok=True)
    written: list[Image.Image] = []
    report = []
    for path in sorted(RAW.glob("*.png")):
        name = path.stem
        img = hard_alpha(Image.open(path))
        if name in FLAT_TILESETS or name in WALL_TILESETS:
            tiles = faces(img, double=name in FLAT_TILESETS)
            write_strip(name, tiles)
            written += tiles
            report.append(f"{name}: {len(tiles)} x {tiles[0].size}")
            continue
        img = trim(img)
        img.save((DECALS if name.startswith(FLAT_PREFIXES) else PROPS) / f"{name}.png")
        written.append(img)
        report.append(f"{name}: {img.size}")

    pal = json.loads(Path("assets/palettes/gothic_floor.json").read_text())
    pal["name"] = "gothic_manor"
    pal["note"] = "gothic_floor plus the exact colors of the PixelLab Manor art (raw/manor). For Manor art only."
    existing = {tuple(int(h[i : i + 2], 16) for i in (1, 3, 5)) for h in pal["colors"].values()}
    used: set[tuple[int, int, int]] = set()
    for img in written:
        used |= colors_of(img)
    for i, c in enumerate(sorted(used - existing)):
        pal["colors"][f"manor_{i:03d}"] = "#%02x%02x%02x" % c
    Path("assets/palettes/gothic_manor.json").write_text(json.dumps(pal, indent=2) + "\n")
    print(f"palette gothic_manor: {len(pal['colors'])} colors")
    print("\n".join(report))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
