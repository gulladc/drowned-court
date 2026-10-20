#!/usr/bin/env python3
"""Draw the placeholder Manor window: a pointed gothic arch of stone round two red-glass lancets with leading.

Writes assets/props/manor/window.png (32x60, gothic_manor colors). Real art dropped in as raw/manor/window.png wins:
tools/make_manor_assets.py then overwrites this file with it. manor_map.gd sets it into north walls and shines a red
shaft of light through it. Run from the project root: python3 tools/make_manor_window.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image

W, H = 32, 60
OUT = Path("assets/props/manor/window.png")


def main() -> int:
    if Path("raw/manor/window.png").exists():
        print("raw/manor/window.png exists: run tools/make_manor_assets.py instead")
        return 0
    pal = json.loads(Path("assets/palettes/gothic_manor.json").read_text())["colors"]

    def c(name: str) -> tuple[int, int, int, int]:
        h = pal[name]
        return int(h[1:3], 16), int(h[3:5], 16), int(h[5:7], 16), 255

    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    px = img.load()
    cx = (W - 1) / 2.0

    def inside(x: float, y: float, mid: float, half: float, top: float, bottom: float) -> bool:
        """Inside a pointed (equilateral) arch: arcs of radius 2*half, point at row `top`, sides down to `bottom`."""
        if y > bottom or abs(x - mid) > half:
            return False
        spring = top + half * math.sqrt(3.0)  # where the arcs meet the straight sides
        if y >= spring:
            return True
        r = 2.0 * half
        return all(math.hypot(x - (mid - side * half), y - spring) <= r for side in (-1, 1))

    for y in range(H):
        for x in range(W):
            if inside(x, y, cx, 15.5, 0, H - 1):
                px[x, y] = c("stone_m")
            if inside(x, y, cx, 13.5, 2.5, H - 3):
                px[x, y] = c("stone_d")
            for mid in (cx - 6.5, cx + 6.5):  # two lancets of glass with lead lines, brighter toward the top
                if inside(x, y, mid, 4.5, 9.0, H - 5):
                    col = "blood_h" if y < 22 else ("blood_l" if y < 40 else "blood_m")
                    if y % 8 == 0 or (x + y) % 10 == 0:
                        col = "blood_d"
                    px[x, y] = c(col)
            d = math.hypot(x - cx, y - 9.5)  # a small rose window above them
            if d < 3.3:
                px[x, y] = c("blood_d") if abs(d - 2.3) < 0.55 else c("blood_h")
    # sill
    for x in range(1, W - 1):
        px[x, H - 2] = c("stone_l")
        px[x, H - 1] = c("stone_d")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print(f"wrote {OUT} {img.size}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
