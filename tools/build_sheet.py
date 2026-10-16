#!/usr/bin/env python3
"""Assemble animation sources into a game-ready sprite sheet (PNG) plus metadata (JSON).

Every frame is palette-snapped, then placed in a fixed-size cell so the character's
feet land on the cell's bottom-center. The engine pivots sprites on the cell's
bottom-center, so this is what keeps a character planted while it animates.

Usage
  build_sheet.py NAME --palette P --frame-size 80x64 --anim idle=raw/idle.png,fps=4 \
      --anim walk=raw/walk.gif,fps=9 [--out-dir assets/sprites]

--anim NAME=SOURCE[,fps=N][,loop=0|1][,anchor=X:Y][,frames=I+J+K]
  SOURCE  an animated GIF, a single PNG, or a folder of PNGs (sorted by name = frame order)
  frames  keep only these source frames (0-based), in this order, e.g. frames=1+2+3+8
  anchor  source pixel that becomes the feet pivot. Default: auto = lowest opaque row,
          and the average horizontal center of the feet across the animation's frames.
Sheet rows follow the order of the --anim flags.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageSequence

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pixel_import as pi  # noqa: E402

FEET_ROWS = 8  # how many rows up from the lowest pixel count as "feet" when auto-anchoring


def load_frames(source: Path) -> list[Image.Image]:
    if source.is_dir():
        return [Image.open(p).convert("RGBA") for p in sorted(source.glob("*.png"))]
    img = Image.open(source)
    if getattr(img, "n_frames", 1) > 1:
        return [f.convert("RGBA").copy() for f in ImageSequence.Iterator(img)]
    return [img.convert("RGBA")]


def auto_anchor(frames: list[Image.Image]) -> tuple[int, int]:
    """Feet pivot: lowest opaque row over all frames, mean feet center x across frames."""
    bottom = 0
    for f in frames:
        rows = np.where((np.array(f)[:, :, 3] > 0).any(axis=1))[0]
        bottom = max(bottom, int(rows.max()))
    centers = []
    for f in frames:
        alpha = np.array(f)[:, :, 3] > 0
        feet = alpha[max(0, bottom - FEET_ROWS + 1) : bottom + 1, :]
        cols = np.where(feet.any(axis=0))[0]
        if len(cols):
            centers.append((cols.min() + cols.max()) / 2)
    return round(float(np.mean(centers))), bottom


def place(frame: Image.Image, anchor: tuple[int, int], cell: tuple[int, int]) -> tuple[Image.Image, int]:
    """Crop a cell around the anchor (feet at bottom-center). Returns (cell image, clipped opaque pixels)."""
    cw, ch = cell
    x0 = anchor[0] - cw // 2
    y0 = anchor[1] + 1 - ch
    out = frame.crop((x0, y0, x0 + cw, y0 + ch))  # outside the source is padded transparent
    before = int((np.array(frame)[:, :, 3] > 0).sum())
    after = int((np.array(out)[:, :, 3] > 0).sum())
    return out, before - after


def parse_anim(spec: str) -> dict:
    name, _, rest = spec.partition("=")
    parts = rest.split(",")
    anim = {"name": name, "source": Path(parts[0]), "fps": 8.0, "loop": True, "anchor": None, "frames": None}
    for opt in parts[1:]:
        key, _, val = opt.partition("=")
        if key == "fps":
            anim["fps"] = float(val)
        elif key == "loop":
            anim["loop"] = val not in ("0", "false", "False")
        elif key == "anchor":
            ax, ay = val.split(":")
            anim["anchor"] = (int(ax), int(ay))
        elif key == "frames":
            anim["frames"] = [int(v) for v in val.split("+")]
        else:
            raise SystemExit(f"unknown option {key!r} in --anim {spec!r}")
    return anim


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("name", help="output sheet name (writes NAME.png and NAME.json)")
    p.add_argument("--palette", required=True)
    p.add_argument("--frame-size", required=True, help="cell size WxH, e.g. 80x64")
    p.add_argument("--anim", action="append", required=True, help="NAME=SOURCE[,fps=N][,loop=0|1][,anchor=X:Y]")
    p.add_argument("--out-dir", default="assets/sprites")
    args = p.parse_args(argv)

    cw, ch = (int(v) for v in args.frame_size.lower().split("x"))
    palette = pi.load_palette(args.palette)
    anims = [parse_anim(s) for s in args.anim]

    rows: list[list[Image.Image]] = []
    meta_anims: dict[str, dict] = {}
    total_clipped = 0
    for row, anim in enumerate(anims):
        source_frames = load_frames(anim["source"])
        if anim["frames"] is not None:
            source_frames = [source_frames[i] for i in anim["frames"]]
        frames = [pi.snap_to_palette(f, palette) for f in source_frames]
        anchor = anim["anchor"] or auto_anchor(frames)
        cells = []
        for i, f in enumerate(frames):
            cell, clipped = place(f, anchor, (cw, ch))
            if clipped:
                print(f"WARNING {anim['name']} frame {i}: {clipped} opaque pixels clipped by the {cw}x{ch} cell", file=sys.stderr)
            total_clipped += clipped
            cells.append(cell)
        rows.append(cells)
        meta_anims[anim["name"]] = {"row": row, "frames": len(cells), "fps": anim["fps"], "loop": anim["loop"]}
        print(f"{anim['name']}: {len(cells)} frame(s), anchor {anchor}, fps {anim['fps']}")

    cols = max(len(r) for r in rows)
    sheet = Image.new("RGBA", (cols * cw, len(rows) * ch), (0, 0, 0, 0))
    for r, cells in enumerate(rows):
        for c, cell in enumerate(cells):
            sheet.paste(cell, (c * cw, r * ch))
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    sheet.save(out_dir / f"{args.name}.png")
    meta = {"image": f"{args.name}.png", "frame_w": cw, "frame_h": ch, "animations": meta_anims}
    (out_dir / f"{args.name}.json").write_text(json.dumps(meta, indent=2) + "\n")

    report = pi.audit(sheet, palette)
    print(f"wrote {out_dir / (args.name + '.png')} ({sheet.size[0]}x{sheet.size[1]}), palette-clean={report['clean']}")
    return 1 if total_clipped or not report["clean"] else 0


if __name__ == "__main__":
    sys.exit(main())
