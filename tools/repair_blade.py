#!/usr/bin/env python3
"""Extend a horizontal blade that a generator cut off bluntly at the sprite's right edge.

Generators sometimes truncate a fully extended weapon (a flat, tipless end). This copies the
last full column of the blade to lengthen it, then closes it with a pointed tip. Colors are
copied from the blade itself, so the result stays on the palette.

  repair_blade.py in.png out.png --extend 22

Assumes the cut end is the rightmost opaque column of the image and is one contiguous run of
rows (outline, fill..., outline). Check the result by eye.
"""
from __future__ import annotations

import argparse
import sys

import numpy as np
from PIL import Image


def extend_blade(img: Image.Image, extend: int) -> Image.Image:
    a = np.array(img.convert("RGBA"))
    alpha = a[:, :, 3] > 0
    x_end = int(np.where(alpha.any(axis=0))[0].max())
    rows = np.where(alpha[:, x_end])[0]
    if len(rows) < 3 or rows.max() - rows.min() + 1 != len(rows):
        raise ValueError(f"rightmost column is not one contiguous run of >=3 rows (rows {rows.tolist()})")
    r0, r1 = int(rows.min()), int(rows.max())
    h = r1 - r0 + 1
    template = a[r0 : r1 + 1, x_end - 1].copy()  # a column just inside the cut end
    if not (template[:, 3] > 0).all():
        raise ValueError("column inside the cut end has gaps; cannot use it as a template")
    out = np.pad(a, ((0, 0), (0, extend + h), (0, 0)))
    for k in range(1, extend + 1):
        out[r0 : r1 + 1, x_end + k] = template
    outline, fill = template[0], template[h // 2]
    x = x_end + extend
    for t in range(1, h):
        top, bot = t, h - 1 - t
        if top > bot:
            break
        x += 1
        out[r0 + top, x] = outline
        out[r0 + bot, x] = outline
        out[r0 + top + 1 : r0 + bot, x] = fill
    # Trim empty columns added on the right.
    cols = np.where((out[:, :, 3] > 0).any(axis=0))[0]
    return Image.fromarray(out[:, : cols.max() + 1], "RGBA")


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("input")
    p.add_argument("output")
    p.add_argument("--extend", type=int, required=True, help="pixels of blade to add before the tip")
    args = p.parse_args(argv)
    src = Image.open(args.input)
    result = extend_blade(src, args.extend)
    # Keep the original canvas size when it fits, otherwise grow it to the right.
    canvas = Image.new("RGBA", (max(src.width, result.width), max(src.height, result.height)), (0, 0, 0, 0))
    canvas.paste(result, (0, 0))
    canvas.save(args.output)
    print(f"{args.input}: blade extended by {args.extend}px, canvas {canvas.size[0]}x{canvas.size[1]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
