#!/usr/bin/env python3
"""Generate the PLACEHOLDER sheet for the Pale Watcher (the first Witness enemy).

Hand-drawn in code from gothic_drowned colors so it passes the palette check. Replace with real art by building a
sheet with the same animation names (idle, attack) and frame size; the game only reads assets/sprites/pale_watcher.json.

Usage: python3 tools/make_watcher_art.py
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
    sway = round(math.sin(t * 2 * math.pi) * 1.5) if anim == "idle" else 0
    rise = 0
    arms_up = 0.0
    look = round(math.sin(t * 2 * math.pi + 1.0) * 2) if anim == "idle" else 0
    if anim == "attack":
        arms_up = [0.2, 0.7, 1.0, -0.4, 0.0][min(i, 4)]
        rise = [0, 2, 4, -2, 0][min(i, 4)]
    top = 12 - rise
    # robe: a tall tapering bell
    for y in range(top + 14, base + 1):
        k = (y - (top + 14)) / (base - (top + 14))
        half = round(7 + 13 * k)
        shade = "plum_l" if k < 0.3 else ("plum_m" if k < 0.75 else "plum_d")
        d.line([(cx - half + sway, y), (cx + half + sway, y)], fill=c(shade))
    # hem fringe
    for x in range(cx - 20, cx + 21, 4):
        d.line([(x + sway, base - 1), (x + sway, base)], fill=c("night"))
    # hood and pale face
    d.ellipse([cx - 11 + sway, top, cx + 11 + sway, top + 24], fill=c("plum_d"))
    d.ellipse([cx - 8 + sway, top + 4, cx + 8 + sway, top + 22], fill=c("skin_d"))
    # the eye: the whole face is one eye
    d.ellipse([cx - 7 + sway, top + 7, cx + 7 + sway, top + 19], fill=c("bone"))
    d.ellipse([cx - 4 + sway + look, top + 9, cx + 4 + sway + look, top + 17], fill=c("abyss_h"))
    d.ellipse([cx - 2 + sway + look, top + 11, cx + 2 + sway + look, top + 15], fill=c("ink"))
    d.point([cx - 3 + sway + look, top + 10], fill=c("bone"))
    # arms: long and thin, raised for the slam
    for side in (-1, 1):
        sx = cx + side * 9 + sway
        sy = top + 28
        ex = cx + side * (18 + 4 * arms_up)
        ey = sy + 18 - 30 * arms_up if arms_up > 0 else sy + 18 - 30 * arms_up
        d.line([(sx, sy), (ex, ey)], fill=c("skin_m"), width=3)
        d.ellipse([ex - 3, ey - 3, ex + 3, ey + 3], fill=c("skin_l"))
    # ink outline
    return pi.add_outline(img, PAL["ink"])


def main() -> None:
    anims = {"idle": {"frames": 4, "fps": 4.0, "loop": True}, "attack": {"frames": 5, "fps": 7.0, "loop": False}}
    sheet = Image.new("RGBA", (W * 5, H * len(anims)), (0, 0, 0, 0))
    meta_anims = {}
    for row, (name, a) in enumerate(anims.items()):
        for i in range(a["frames"]):
            sheet.paste(draw_frame(name, i, a["frames"]), (i * W, row * H))
        meta_anims[name] = {"row": row, "frames": a["frames"], "fps": a["fps"], "loop": a["loop"]}
    out = ROOT / "assets" / "sprites"
    sheet.save(out / "pale_watcher.png")
    meta = {"image": "pale_watcher.png", "frame_w": W, "frame_h": H, "animations": meta_anims}
    (out / "pale_watcher.json").write_text(json.dumps(meta, indent=2) + "\n")
    report = pi.audit(sheet, PAL)
    print("palette audit:", report)


if __name__ == "__main__":
    main()
