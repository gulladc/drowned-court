#!/usr/bin/env python3
"""Procedural north (back-view) attack: reshape the north idle art into a lunge and draw a blade + slash arc.

Feet stay planted: the upper body is stretched (lunge) or squashed (anticipation) by duplicating or dropping
rows, so no new colors appear. The blade and slash arc are drawn in locked-palette colors.
Usage: make_north_attack.py raw/player_pixellab_idle_n.gif raw/attack_n_frames
       make_north_attack.py BODY.gif raw/attack_n_frames --body 0,2,4,5,7,8
With --body, the listed frames of BODY.gif (a PixelLab back-view lunge with a billowing cape) are the body art and
only the blade, arm and slash arc are drawn on top (positions follow each frame's head).
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageSequence

BONE = (0xF2, 0xEE, 0xE6, 255)
STEEL_H = (0x7D, 0x7D, 0x92, 255)
STEEL_L = (0x5A, 0x5A, 0x6E, 255)
SLEEVE = (0x2E, 0x2A, 0x3C, 255)
SLEEVE_L = (0x43, 0x3C, 0x57, 255)
INK = (0x0B, 0x0A, 0x10, 255)
HAZE = (0x5F, 0x57, 0x75, 255)
SKIN_L = (0xD4, 0xC6, 0xC8, 255)
HEAD_TOP, FEET = 19, 75  # rows of the idle art
STRETCH_FROM, STRETCH_TO = 38, 68  # rows that get duplicated/removed
CAPE_FROM, CAPE_TO = 44, 70  # rows the cape billow affects (feet below stay planted)


def reshape(base: Image.Image, delta: int) -> Image.Image:
    """Stretch (delta>0) or squash (delta<0) the body, feet planted at FEET."""
    arr = np.array(base)
    rows = list(range(HEAD_TOP, FEET + 1))
    span = [r for r in rows if STRETCH_FROM <= r <= STRETCH_TO]
    if delta > 0:
        picks = {span[int((i + 0.5) * len(span) / delta)] for i in range(delta)}
        new_rows = [r for src in rows for r in ([src, src] if src in picks else [src])]
    elif delta < 0:
        drops = {span[int((i + 0.5) * len(span) / -delta)] for i in range(-delta)}
        new_rows = [r for r in rows if r not in drops]
    else:
        new_rows = rows
    out = np.zeros_like(arr)
    top = FEET - len(new_rows) + 1
    for i, src in enumerate(new_rows):
        out[top + i] = arr[src]
    return Image.fromarray(out)


def put(img: Image.Image, x: int, y: int, color: tuple[int, int, int, int]) -> None:
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), color)


def line(img: Image.Image, p0: tuple[int, int], p1: tuple[int, int], color, edge=None) -> None:
    (x0, y0), (x1, y1) = p0, p1
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(n + 1):
        x = round(x0 + (x1 - x0) * i / n)
        y = round(y0 + (y1 - y0) * i / n)
        if edge:
            put(img, x + 1, y, edge)
        put(img, x, y, color)


def flare(img: Image.Image, amount: float, sway: float, cx: float = 47.0) -> Image.Image:
    """Billow the cape: widen the hem and swing it sideways (nearest-neighbor, so no new colors)."""
    arr = np.array(img)
    out = arr.copy()
    for y in range(CAPE_FROM, CAPE_TO + 1):
        t = (y - CAPE_FROM) / (CAPE_TO - CAPE_FROM)
        scale = 1.0 + amount * t
        off = sway * t
        out[y] = 0
        for x in range(arr.shape[1]):
            sx = round(cx + (x - cx - off) / scale)
            if 0 <= sx < arr.shape[1]:
                out[y, x] = arr[y, sx]
    return Image.fromarray(out)


def blade(img: Image.Image, base: tuple[int, int], tip: tuple[int, int], width: int) -> None:
    """Tapered blade, `width` px at the hilt narrowing to a point; bone core, steel edges."""
    (x0, y0), (x1, y1) = base, tip
    length = max(math.hypot(x1 - x0, y1 - y0), 1.0)
    ux, uy = (x1 - x0) / length, (y1 - y0) / length
    px, py = -uy, ux
    steps = int(length * 2)
    for i in range(steps + 1):
        t = i / steps
        w = width if t < 0.7 else max(1.0, width * (1 - t) / 0.3)
        cx, cy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        n = int(w)
        for k in range(-n // 2, n - n // 2):
            color = BONE if k == 0 else (STEEL_H if k < 0 else STEEL_L)
            put(img, round(cx + px * k), round(cy + py * k), color)


def arm(img: Image.Image, shoulder: tuple[int, int], hand: tuple[int, int]) -> None:
    """Sleeve from the shoulder to a gloved hand with a small crossguard; the blade is drawn separately."""
    n = max(abs(hand[0] - shoulder[0]), abs(hand[1] - shoulder[1]), 1)
    for i in range(n + 1):
        x = round(shoulder[0] + (hand[0] - shoulder[0]) * i / n)
        y = round(shoulder[1] + (hand[1] - shoulder[1]) * i / n)
        for dx in (-2, 2):
            put(img, x + dx, y, INK)
        for dx in (-1, 0, 1):
            put(img, x + dx, y, SLEEVE_L if dx == 1 else SLEEVE)
    hx, hy = hand
    for dx in (-1, 0, 1):
        put(img, hx + dx, hy, SKIN_L)
    for dx in (-3, -2, -1, 0, 1, 2, 3):
        put(img, hx + dx, hy - 1, STEEL_L)


def arc(img: Image.Image, cx: float, cy: float, rx: float, ry: float, a0: float, a1: float, fade: bool) -> None:
    """Crescent along an ellipse (angles in degrees, screen space, 270 = straight up), thickest in the middle."""
    steps = int(abs(a1 - a0) * 1.5)
    for i in range(steps + 1):
        t = i / steps
        ang = math.radians(a0 + (a1 - a0) * t)
        thick = 1 + round(4 * math.sin(math.pi * t))
        for k in range(thick):
            x = round(cx + (rx - k) * math.cos(ang))
            y = round(cy + (ry - k) * math.sin(ang))
            color = HAZE if fade else (BONE if k == 0 else STEEL_H)
            put(img, x, y, color)


def head_of(img: Image.Image) -> tuple[int, int]:
    """(center x, top row) of the hood: the topmost opaque rows."""
    a = np.array(img)[:, :, 3] > 0
    top = int(np.where(a.any(1))[0].min())
    xs = np.where(a[top : top + 4].any(0))[0]
    return int(xs.mean()), top


def clear_light(img: Image.Image, box: tuple[int, int, int, int]) -> None:
    """Erase leftover bright sword fragments in box (x0, y0, x1, y1)."""
    x0, y0, x1, y1 = box
    for y in range(max(0, y0), min(img.height, y1)):
        for x in range(max(0, x0), min(img.width, x1)):
            r, g, b, a = img.getpixel((x, y))
            if a and (r + g + b) / 3 > 140:
                img.putpixel((x, y), (0, 0, 0, 0))


def overlay_main(src: Path, out_dir: Path, picks: list[int]) -> int:
    body = [f.convert("RGBA") for f in ImageSequence.Iterator(Image.open(src))]
    frames = []
    # per-pick pose: (arm hand offset, blade tip offset, arc (rx, ry, a0, a1, fade) or None, blade?)
    poses = [
        dict(shoulder=(11, 20), hand=(16, 13), tip=(16, -12), arc=None),
        dict(shoulder=(11, 19), hand=(15, 10), tip=(-8, -12), arc=(36, 22, 285, 350, False)),
        dict(shoulder=(11, 17), hand=(9, 5), tip=(9, -14), arc=(38, 24, 190, 350, False)),
        dict(shoulder=(11, 17), hand=(9, 6), tip=(9, -10), arc=(38, 24, 190, 310, True)),
        None,
        None,
    ]
    for pick, pose in zip(picks, poses):
        f = body[pick].copy()
        hx, top = head_of(f)
        if pose:
            clear_light(f, (hx - 30, top - 8, hx + 30, top + 30))
            sh = (hx + pose["shoulder"][0], top + pose["shoulder"][1])
            hand = (hx + pose["hand"][0], top + pose["hand"][1])
            tip = (hx + pose["tip"][0], max(1, top + pose["tip"][1]))
            if pose["arc"]:
                rx, ry, a0, a1, fade = pose["arc"]
                arc(f, hx, top + 10, rx, ry, a0, a1, fade)
            arm(f, sh, hand)
            blade(f, (hand[0], hand[1] - 2), tip, 3)
        frames.append(f)
    for i, fr in enumerate(frames):
        fr.save(out_dir / f"f{i}.png")
    print(f"wrote {len(frames)} frames to {out_dir} from body frames {picks}")
    return 0


def main() -> int:
    if "--body" in sys.argv:
        out = Path(sys.argv[2])
        out.mkdir(parents=True, exist_ok=True)
        picks = [int(v) for v in sys.argv[sys.argv.index("--body") + 1].split(",")]
        return overlay_main(Path(sys.argv[1]), out, picks)
    src = Path(sys.argv[1])
    out_dir = Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)
    base = [f.convert("RGBA") for f in ImageSequence.Iterator(Image.open(src))][0]

    frames: list[Image.Image] = []
    # 0 anticipation: squash, cape pulled in, blade raised over the right shoulder
    f = flare(reshape(base, -2), -0.04, -2)
    arm(f, (60, 38), (64, 31))
    blade(f, (64, 29), (64, 5), 3)
    frames.append(f)
    # 1 swing: stretch, cape starts to billow, blade sweeping across, arc starting
    f = flare(reshape(base, 2), 0.10, -3)
    arm(f, (60, 36), (63, 29))
    arc(f, 47, 30, 34, 20, 290, 350, fade=False)
    blade(f, (62, 27), (40, 4), 3)
    frames.append(f)
    # 2 strike: full lunge, cape flares wide, blade pointing away (up), huge arc
    f = flare(reshape(base, 6), 0.20, 3)
    arm(f, (60, 33), (58, 22))
    arc(f, 47, 26, 36, 22, 190, 350, fade=False)
    blade(f, (58, 21), (58, 1), 3)
    frames.append(f)
    # 3 follow-through: cape swings back, faded arc
    f = flare(reshape(base, 5), 0.14, -3)
    arm(f, (60, 33), (58, 23))
    arc(f, 47, 26, 36, 22, 190, 310, fade=True)
    blade(f, (58, 22), (58, 4), 3)
    frames.append(f)
    # 4 recover
    frames.append(flare(reshape(base, 2), 0.05, 1))
    for i, fr in enumerate(frames):
        fr.save(out_dir / f"f{i}.png")
    print(f"wrote {len(frames)} frames to {out_dir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
