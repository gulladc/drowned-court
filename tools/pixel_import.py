#!/usr/bin/env python3
"""Pixel-art import pipeline: grid snap + palette snap + alpha cleanup.

Generated art (especially from general image models) is usually "fake pixel"
art: soft edges, mixed pixel sizes, thousands of near-duplicate colors. This
script forces it onto a hard pixel grid and a locked palette so assets from any
source look like one game.

Examples
  # Collapse 4x4 blocks into single pixels, snap to palette:
  pixel_import.py in.png out.png --palette assets/palettes/gothic_base.json --factor 4

  # Resize to an exact height (area-average first), then snap:
  pixel_import.py in.png out.png --palette ... --target-height 64

  # Palette snap only (art is already on the grid), add a 1px dark outline:
  pixel_import.py in.png out.png --palette ... --outline ink

  # Verify an asset is already clean (exit code 1 if not):
  pixel_import.py in.png --palette ... --check

  # Whole folder:
  pixel_import.py raw_dir/ clean_dir/ --palette ... --factor 4
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image

ALPHA_THRESHOLD = 128


# ---------------------------------------------------------------- palette ---
def hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.strip().lstrip("#")
    if len(value) != 6:
        raise ValueError(f"bad hex color: {value!r}")
    return int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16)


def load_palette(path: str | Path) -> dict[str, tuple[int, int, int]]:
    """Load a palette from .json ({"colors": {name: "#rrggbb"}}) or .hex (one per line)."""
    path = Path(path)
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text())
        colors = data["colors"] if "colors" in data else data
        return {name: hex_to_rgb(v) for name, v in colors.items()}
    out: dict[str, tuple[int, int, int]] = {}
    for i, line in enumerate(path.read_text().splitlines()):
        line = line.strip()
        if not line or line.startswith((";", "//")):
            continue
        out[f"c{i}"] = hex_to_rgb(line)
    return out


# ------------------------------------------------------------ color space ---
def srgb_to_lab(rgb: np.ndarray) -> np.ndarray:
    """rgb: (N,3) uint8 -> (N,3) CIELAB (D65)."""
    c = rgb.astype(np.float64) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    m = np.array(
        [
            [0.4124564, 0.3575761, 0.1804375],
            [0.2126729, 0.7151522, 0.0721750],
            [0.0193339, 0.1191920, 0.9503041],
        ]
    )
    xyz = c @ m.T
    xyz /= np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 216 / 24389, np.cbrt(xyz), (24389 / 27 * xyz + 16) / 116)
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], axis=1)


# ----------------------------------------------------------------- steps ----
def snap_rgb_keep_alpha(img: Image.Image, palette: dict[str, tuple[int, int, int]]) -> Image.Image:
    """Snap RGB of every non-transparent pixel to the palette but leave alpha untouched."""
    arr = np.array(img.convert("RGBA"))
    h, w = arr.shape[:2]
    flat = arr.reshape(-1, 4).copy()
    visible = flat[:, 3] > 0
    pal_rgb = np.array(list(palette.values()), dtype=np.uint8)
    pal_lab = srgb_to_lab(pal_rgb)
    if visible.any():
        uniq, inverse = np.unique(flat[visible, :3], axis=0, return_inverse=True)
        dist = ((srgb_to_lab(uniq)[:, None, :] - pal_lab[None, :, :]) ** 2).sum(axis=2)
        flat[visible, :3] = pal_rgb[dist.argmin(axis=1)][inverse.reshape(-1)]
    return Image.fromarray(flat.reshape(h, w, 4), "RGBA")


def collapse_blocks(img: Image.Image, factor: int, palette: dict[str, tuple[int, int, int]] | None = None) -> Image.Image:
    """Collapse each factor x factor block to one pixel using the most common color.

    Uses the mode (not the average) so edges stay hard instead of blurring. If a
    palette is given, colors are snapped first so noise cannot split the vote.
    Only the center of each block votes (edges of a block are where smooth
    upscaling blends neighboring pixels), preferring fully opaque pixels.
    Alpha: a block is opaque if at least half its pixels are opaque.
    """
    if factor <= 1:
        return img
    if palette is not None:
        img = snap_rgb_keep_alpha(img, palette)
    arr = np.array(img.convert("RGBA"))
    h, w = arr.shape[:2]
    h2, w2 = h // factor, w // factor
    if h2 == 0 or w2 == 0:
        raise ValueError(f"image {w}x{h} is smaller than factor {factor}")
    arr = arr[: h2 * factor, : w2 * factor]
    margin = factor // 4
    out = np.zeros((h2, w2, 4), dtype=np.uint8)
    for by in range(h2):
        for bx in range(w2):
            block = arr[by * factor : (by + 1) * factor, bx * factor : (bx + 1) * factor]
            flat = block.reshape(-1, 4)
            if (flat[:, 3] >= ALPHA_THRESHOLD).sum() * 2 < len(flat):
                continue  # mostly transparent: stays fully transparent
            inner = block[margin : factor - margin, margin : factor - margin].reshape(-1, 4)
            # Prefer near-fully-opaque pixels: semi-transparent edge pixels carry
            # color that has bled toward the transparent background (usually darker).
            pool = inner[inner[:, 3] >= 240]
            if not len(pool):
                pool = flat[flat[:, 3] >= 240]
            if not len(pool):
                pool = flat[flat[:, 3] >= ALPHA_THRESHOLD]
            counts = Counter(map(tuple, pool[:, :3]))
            r, g, b = counts.most_common(1)[0][0]
            out[by, bx] = (r, g, b, 255)
    return Image.fromarray(out, "RGBA")


def resize_height(img: Image.Image, target_h: int) -> Image.Image:
    """Area-average resize to an exact height, keeping aspect ratio."""
    w, h = img.size
    target_w = max(1, round(w * target_h / h))
    # Premultiply so transparent pixels do not bleed color into edges.
    return img.convert("RGBA").resize((target_w, target_h), Image.BOX)


def snap_to_palette(img: Image.Image, palette: dict[str, tuple[int, int, int]]) -> Image.Image:
    """Snap every opaque pixel to the nearest palette color (CIELAB) and make alpha binary."""
    arr = np.array(img.convert("RGBA"))
    h, w = arr.shape[:2]
    flat = arr.reshape(-1, 4)
    opaque = flat[:, 3] >= ALPHA_THRESHOLD

    pal_rgb = np.array(list(palette.values()), dtype=np.uint8)
    pal_lab = srgb_to_lab(pal_rgb)

    rgb_opaque = flat[opaque, :3]
    out = np.zeros_like(flat)
    if len(rgb_opaque):
        uniq, inverse = np.unique(rgb_opaque, axis=0, return_inverse=True)
        uniq_lab = srgb_to_lab(uniq)
        dist = ((uniq_lab[:, None, :] - pal_lab[None, :, :]) ** 2).sum(axis=2)
        nearest = dist.argmin(axis=1)
        out[opaque, :3] = pal_rgb[nearest][inverse.reshape(-1)]
        out[opaque, 3] = 255
    return Image.fromarray(out.reshape(h, w, 4), "RGBA")


def add_outline(img: Image.Image, color: tuple[int, int, int]) -> Image.Image:
    """Add a 1px outer outline (4-neighborhood) around opaque pixels, growing the canvas by 1px per side."""
    arr = np.array(img.convert("RGBA"))
    arr = np.pad(arr, ((1, 1), (1, 1), (0, 0)))
    solid = arr[:, :, 3] > 0
    grown = solid.copy()
    grown[1:, :] |= solid[:-1, :]
    grown[:-1, :] |= solid[1:, :]
    grown[:, 1:] |= solid[:, :-1]
    grown[:, :-1] |= solid[:, 1:]
    edge = grown & ~solid
    arr[edge] = (*color, 255)
    return Image.fromarray(arr, "RGBA")


def audit(img: Image.Image, palette: dict[str, tuple[int, int, int]]) -> dict:
    """Report whether an image already conforms: palette-only colors and binary alpha."""
    arr = np.array(img.convert("RGBA")).reshape(-1, 4)
    pal = set(palette.values())
    off_palette: Counter = Counter()
    soft_alpha = 0
    used: Counter = Counter()
    for r, g, b, a in map(tuple, arr):
        if a not in (0, 255):
            soft_alpha += 1
        if a >= ALPHA_THRESHOLD:
            if (r, g, b) in pal:
                used[(r, g, b)] += 1
            else:
                off_palette[(r, g, b)] += 1
    names = {v: k for k, v in palette.items()}
    return {
        "size": img.size,
        "colors_used": {names[c]: n for c, n in used.most_common()},
        "off_palette_colors": len(off_palette),
        "off_palette_pixels": sum(off_palette.values()),
        "soft_alpha_pixels": soft_alpha,
        "clean": not off_palette and soft_alpha == 0,
    }


# ------------------------------------------------------------------- CLI ----
def process(
    img: Image.Image,
    palette: dict[str, tuple[int, int, int]],
    factor: int = 1,
    target_height: int | None = None,
    outline: str | None = None,
) -> Image.Image:
    if factor > 1:
        img = collapse_blocks(img, factor, palette)
    if target_height:
        img = resize_height(img, target_height)
    img = snap_to_palette(img, palette)
    if outline:
        if outline not in palette:
            raise SystemExit(f"--outline color {outline!r} is not in the palette")
        img = add_outline(img, palette[outline])
    return img


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("input", help="PNG file or folder of PNGs")
    p.add_argument("output", nargs="?", help="output file or folder (not needed with --check)")
    p.add_argument("--palette", required=True, help="palette .json or .hex file")
    p.add_argument("--factor", type=int, default=1, help="collapse NxN blocks to one pixel (fake-pixel cleanup)")
    p.add_argument("--target-height", type=int, help="resize to this exact height before snapping")
    p.add_argument("--outline", help="palette color name for a 1px outline")
    p.add_argument("--check", action="store_true", help="only audit; exit 1 if any file is not clean")
    args = p.parse_args(argv)

    palette = load_palette(args.palette)
    src = Path(args.input)
    files = sorted(src.glob("*.png")) if src.is_dir() else [src]
    if not files:
        print(f"no PNG files found in {src}", file=sys.stderr)
        return 2

    if args.check:
        bad = 0
        for f in files:
            report = audit(Image.open(f), palette)
            status = "OK " if report["clean"] else "BAD"
            print(
                f"{status} {f.name}: {report['size'][0]}x{report['size'][1]}, "
                f"{report['off_palette_colors']} off-palette colors "
                f"({report['off_palette_pixels']} px), {report['soft_alpha_pixels']} soft-alpha px"
            )
            bad += 0 if report["clean"] else 1
        return 1 if bad else 0

    if not args.output:
        p.error("output is required unless --check is used")
    dst = Path(args.output)
    for f in files:
        out_path = dst / f.name if src.is_dir() else dst
        out_path.parent.mkdir(parents=True, exist_ok=True)
        result = process(Image.open(f), palette, args.factor, args.target_height, args.outline)
        result.save(out_path)
        rep = audit(result, palette)
        print(f"{f.name} -> {out_path} ({result.size[0]}x{result.size[1]}, clean={rep['clean']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
