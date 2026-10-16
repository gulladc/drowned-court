#!/usr/bin/env python3
"""Extend a locked palette with every opaque color found in some art (GIF/PNG), writing a new palette file.

Usage: extend_palette.py BASE.json OUT.json NAME "NOTE" art1.gif art2.gif ...
The art's own colors are added as art_001.. entries, so snapping the art to the new palette is lossless.
"""
import json
import sys
from pathlib import Path

from PIL import Image


def collect(paths):
    cols = set()
    for path in paths:
        im = Image.open(path)
        for k in range(getattr(im, "n_frames", 1)):
            im.seek(k)
            frame = im.convert("RGBA")
            w, h = frame.size
            px = frame.load()
            for y in range(h):
                for x in range(w):
                    r, g, b, a = px[x, y]
                    if a >= 128:
                        cols.add((r, g, b))
    return sorted(cols)


def main(argv):
    base_path, out_path, name, note, *arts = argv
    base = json.loads(Path(base_path).read_text())
    colors = dict(base["colors"])
    have = {v.lower() for v in colors.values()}
    n = 0
    for r, g, b in collect(arts):
        hexv = f"#{r:02x}{g:02x}{b:02x}"
        if hexv in have:
            continue
        n += 1
        colors[f"{name.split('_')[-1]}_{n:03d}"] = hexv
    Path(out_path).write_text(json.dumps({"name": name, "note": note, "colors": colors}, indent=2) + "\n")
    print(f"wrote {out_path}: {len(colors)} colors ({n} from art)")


if __name__ == "__main__":
    main(sys.argv[1:])
