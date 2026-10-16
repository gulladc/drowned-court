#!/usr/bin/env python3
"""Generate the PLACEHOLDER sheet for the Drowned Cantor (the second Witness, a channeller).

Drawn in code from gothic_drowned colors so it passes the palette check. Replace with real art by building a sheet
named drowned_cantor with `idle` and `attack` animations at the same frame size.

Usage: python3 tools/make_cantor_art.py
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import pixel_import as pi  # noqa: E402

PAL = pi.load_palette(ROOT / "assets" / "palettes" / "gothic_drowned.json")
W, H = 64, 80


def c(name: str) -> tuple[int, int, int, int]:
    r, g, b = PAL[name]
    return (r, g, b, 255)


def draw_frame(anim: str, i: int, n: int) -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    t = i / n
    cx, base = 32, 78
    sway = round(math.sin(t * 2 * math.pi) * 1.0) if anim == "idle" else 0
    lunge = [0, 3, 1][min(i, 2)] if anim == "attack" else 0
    top = 14
    # a long, thin robe: slate and teal, the colours of drowned stone
    for y in range(top + 20, base + 1):
        k = (y - (top + 20)) / (base - (top + 20))
        half = round(5 + 9 * k)
        shade = "slate_l" if k < 0.25 else ("slate_m" if k < 0.7 else "slate_d")
        d.line([(cx - half + sway, y), (cx + half + sway, y)], fill=c(shade))
    for x in range(cx - 14, cx + 15, 3):
        d.line([(x + sway, base - 1), (x + sway, base)], fill=c("stone_d"))
    # head thrown back, a pale oval with a wide open mouth
    hx = cx + sway
    d.ellipse([hx - 9, top, hx + 9, top + 24], fill=c("skin_d"))
    d.ellipse([hx - 7, top + 2, hx + 7, top + 22], fill=c("skin_l"))
    d.ellipse([hx - 5, top + 10, hx + 5, top + 21], fill=c("ink"))  # the open mouth
    d.ellipse([hx - 3, top + 15, hx + 3, top + 21], fill=c("blood_m"))
    d.rectangle([hx - 5, top + 4, hx - 3, top + 6], fill=c("ink"))  # closed, sunken eyes
    d.rectangle([hx + 3, top + 4, hx + 5, top + 6], fill=c("ink"))
    # arms: down at the sides while it sings, swiping forward on the attack
    for side in (-1, 1):
        sx = cx + side * 8 + sway
        sy = top + 28
        ex = cx + side * (11 + lunge)
        ey = sy + 18 - lunge * 4
        d.line([(sx, sy), (ex, ey)], fill=c("skin_m"), width=3)
        d.ellipse([ex - 3, ey - 3, ex + 3, ey + 3], fill=c("skin_l"))
    # the song: arcs of sound leaving the mouth, growing across the idle frames
    if anim == "idle":
        for k in range(2):
            r = 8 + ((t + k * 0.5) % 1.0) * 14
            d.arc([hx - r, top + 15 - r, hx + r, top + 15 + r], 220, 320, fill=c("abyss_h"), width=1)
    return pi.add_outline(img, PAL["ink"])


def main() -> None:
    anims = {"idle": {"frames": 4, "fps": 5.0, "loop": True}, "attack": {"frames": 3, "fps": 8.0, "loop": False}}
    sheet = Image.new("RGBA", (W * 4, H * len(anims)), (0, 0, 0, 0))
    meta_anims = {}
    for row, (name, a) in enumerate(anims.items()):
        for i in range(a["frames"]):
            sheet.paste(draw_frame(name, i, a["frames"]), (i * W, row * H))
        meta_anims[name] = {"row": row, "frames": a["frames"], "fps": a["fps"], "loop": a["loop"]}
    out = ROOT / "assets" / "sprites"
    sheet.save(out / "drowned_cantor.png")
    meta = {"image": "drowned_cantor.png", "frame_w": W, "frame_h": H, "animations": meta_anims}
    (out / "drowned_cantor.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("palette audit:", pi.audit(sheet, PAL))


if __name__ == "__main__":
    main()
