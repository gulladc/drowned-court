#!/usr/bin/env python3
"""Turn an animated GIF into an unlit VFX strip (assets/vfx/NAME.png + NAME.json), no palette snapping.
Usage: make_vfx_strip.py raw/x.gif NAME [--fps 7] [--frames 0+1+2]   (unlit VFX may keep its own colours, see CLAUDE.md)"""
import argparse
import json
from pathlib import Path

from PIL import Image

ap = argparse.ArgumentParser()
ap.add_argument("src")
ap.add_argument("name")
ap.add_argument("--fps", type=float, default=7.0)
ap.add_argument("--frames", default="")
a = ap.parse_args()
im = Image.open(a.src)
idx = [int(i) for i in a.frames.split("+")] if a.frames else list(range(im.n_frames))
frames = []
for i in idx:
    im.seek(i)
    frames.append(im.convert("RGBA"))
w, h = frames[0].size
strip = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
for n, f in enumerate(frames):
    strip.paste(f, (n * w, 0))
out = Path("assets/vfx")
strip.save(out / f"{a.name}.png")
(out / f"{a.name}.json").write_text(
    json.dumps({"image": f"{a.name}.png", "frame_w": w, "frame_h": h, "frames": len(frames), "fps": a.fps}, indent=2) + "\n")
print(f"{a.name}: {len(frames)} frames of {w}x{h}")
