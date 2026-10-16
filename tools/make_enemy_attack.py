#!/usr/bin/env python3
"""Build the Drowned Thing attack frames from one rest pose and one lunge pose (both 128x128, facing east).

The lunge pose's arm tips touch its canvas edge (cut off by the generator), so the tips are re-capped with a
taper. Frames are the two poses nudged forward/back and squashed, so no new colors appear.
Usage: make_enemy_attack.py raw/enemy raw/enemy/attack_frames
Output frames are 176x176 canvases aligned with the 176x176 idle frames (poses pasted at 24,24).
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

CANVAS = 176
OFFSET = 24
CAP = 7  # columns added to each cut arm tip


def cap_right_edge(img: Image.Image) -> Image.Image:
    """Taper every opaque run that touches the rightmost occupied column into a rounded tip."""
    arr = np.array(img)
    alpha = arr[:, :, 3] > 0
    x_edge = int(np.where(alpha.any(0))[0].max())
    col = alpha[:, x_edge]
    rows = np.where(col)[0]
    runs, start = [], rows[0]
    for a, b in zip(rows, rows[1:]):
        if b != a + 1:
            runs.append((start, a))
            start = b
    runs.append((start, rows[-1]))
    for r0, r1 in runs:
        h = r1 - r0 + 1
        if h < 3:
            continue
        for i in range(1, CAP + 1):
            shrink = round((h / 2 - 1) * (i / CAP) ** 2)
            top, bot = r0 + shrink, r1 - shrink
            for y in range(top, bot + 1):
                src = min(max(y, r0), r1)
                arr[y, x_edge + i] = arr[src, x_edge]
            # keep the dark outline on the rim of the tip
            outline = arr[r0, x_edge]
            arr[top, x_edge + i] = outline
            arr[bot, x_edge + i] = outline
    return Image.fromarray(arr)


def on_canvas(pose: Image.Image, dx: int = 0) -> Image.Image:
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.alpha_composite(pose, (OFFSET + dx, OFFSET))
    return canvas


def squash(img: Image.Image, rows_dropped: int, feet: int = 131, top: int = 46) -> Image.Image:
    """Drop evenly spaced body rows (feet stay planted)."""
    arr = np.array(img)
    span = list(range(top + 6, feet - 20))
    drops = {span[int((i + 0.5) * len(span) / rows_dropped)] for i in range(rows_dropped)}
    keep = [r for r in range(top - 2, feet + 1) if r not in drops]
    out = np.zeros_like(arr)
    for i, src in enumerate(reversed(keep)):
        out[feet - i] = arr[src]
    return Image.fromarray(out)


SHADOWS = ((29, 32, 44), (34, 30, 48))  # baked-in floor shadow colors on the north/south poses (no body pixel uses them)
FACINGS = ("east", "north", "south")


SHADOW_MIN_ROW = 84  # in the 128x128 pose: the shadow ellipse starts here; the same colors higher up are body shading


def strip_shadow(img: Image.Image) -> Image.Image:
    """Remove the baked floor shadow so every direction matches the east art (which has none). Only the shadow
    colors below SHADOW_MIN_ROW are cleared, because a few body pixels use the same colors higher up."""
    arr = np.array(img.convert("RGBA"))
    pad = (arr.shape[0] - 128) // 2  # idle frames are 160x160 canvases around the same 128x128 pose
    low = np.zeros(arr.shape[:2], dtype=bool)
    low[SHADOW_MIN_ROW + pad :, :] = True
    for r, g, b in SHADOWS:
        arr[low & (arr[:, :, 0] == r) & (arr[:, :, 1] == g) & (arr[:, :, 2] == b)] = 0
    return Image.fromarray(arr)


def cap_edge(img: Image.Image, facing: str) -> Image.Image:
    """Re-cap the arm/tentacle tips the generator cut off at the canvas edge the lunge reaches toward."""
    k = {"east": 0, "north": -1, "south": 1}[facing]  # rotate so that edge becomes the right edge
    arr = np.rot90(np.array(img), k)
    out = np.rot90(np.array(cap_right_edge(Image.fromarray(np.ascontiguousarray(arr)))), -k)
    return Image.fromarray(np.ascontiguousarray(out))


def bbox(img: Image.Image) -> tuple[int, int, int, int]:
    return img.getchannel("A").getbbox()


def build_directional(src: Path, out_dir: Path, facing: str, idle_src: Path | None, idle_out: Path | None) -> None:
    """North/south attack frames (see build_east for the east ones) plus idle frames re-canvased to 176x176."""
    rest = strip_shadow(Image.open(src / f"rest_{facing}.png"))
    lunge = strip_shadow(Image.open(src / f"lunge_{facing}.png"))
    x0, y0, x1, y1 = bbox(on_canvas(rest))
    feet, top = y1 - 1, y0 - 1
    big = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    big.alpha_composite(lunge, (OFFSET, OFFSET))
    capped = cap_edge(big, facing)
    # Facing south the tentacles reach below the rest pose's feet; lift the strike so the tips sit on the ground line.
    lift = max(0, bbox(capped)[3] - 1 - feet) if facing == "south" else 0

    def raised(extra: int) -> Image.Image:
        return Image.fromarray(np.roll(np.array(capped), -(lift + extra), axis=0))

    frames = [
        squash(on_canvas(rest), 4, feet=feet, top=top),  # anticipation: squash
        raised(2 if facing == "south" else 0),  # lunge begins
        raised(0),  # strike
        raised(0),  # hold
        on_canvas(rest),  # recover
    ]
    out_dir.mkdir(parents=True, exist_ok=True)
    for i, f in enumerate(frames):
        f.save(out_dir / f"f{i}.png")
    print(f"{facing}: anchor {(x0 + x1) // 2}:{feet} (rest bbox {x0, y0, x1, y1}), strike lift {lift}px")
    if idle_src is not None and idle_out is not None:
        idle_out.mkdir(parents=True, exist_ok=True)
        for p in sorted(idle_src.glob("*.png")):
            frame = strip_shadow(Image.open(p))
            pad = (CANVAS - frame.width) // 2
            canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
            canvas.alpha_composite(frame, (pad, pad))
            canvas.save(idle_out / p.name)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("src", type=Path)
    ap.add_argument("out_dir", type=Path)
    ap.add_argument("--facing", choices=FACINGS, default="east")
    ap.add_argument("--idle-src", type=Path)
    ap.add_argument("--idle-out", type=Path)
    args = ap.parse_args()
    if args.facing != "east":
        build_directional(args.src, args.out_dir, args.facing, args.idle_src, args.idle_out)
        return 0
    src, out_dir = args.src, args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)
    rest = Image.open(src / "rest_east.png").convert("RGBA")
    lunge = Image.open(src / "lunge_east.png").convert("RGBA")
    big = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    big.alpha_composite(lunge, (OFFSET, OFFSET))
    lunge_capped = cap_right_edge(big)  # already on the 176 canvas, so there is room for the new tips
    frames = [
        squash(on_canvas(rest, -5), 4),  # anticipation: recoil + squash
        Image.fromarray(np.roll(np.array(lunge_capped), -3, axis=1)),  # lunge begins, arms rising
        Image.fromarray(np.roll(np.array(lunge_capped), 5, axis=1)),  # strike
        Image.fromarray(np.roll(np.array(lunge_capped), 8, axis=1)),  # hold
        on_canvas(rest, 3),  # recover
    ]
    for i, f in enumerate(frames):
        f.save(out_dir / f"f{i}.png")
    print(f"wrote {len(frames)} frames to {out_dir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
