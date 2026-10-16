#!/usr/bin/env python3
"""Generate placeholder pixel art (player, enemy, tileset, props) in the locked palette.

These are NOT final art. They exist so the HD-2D rendering pipeline (lighting,
fog, depth of field, sprite animation, sheet metadata) can be judged before we
invest in real asset generation. Replace them with real sheets that follow the
same layout and JSON format (see docs/STYLE_TEST.md).

Usage: python3 tools/make_placeholder_art.py
"""
from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import pixel_import as pi  # noqa: E402

PAL = pi.load_palette(ROOT / "assets" / "palettes" / "gothic_base.json")


def c(name: str, a: int = 255) -> tuple[int, int, int, int]:
    r, g, b = PAL[name]
    return (r, g, b, a)


def new(w: int, h: int) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def polar(origin: tuple[float, float], angle_deg: float, length: float) -> tuple[float, float]:
    a = math.radians(angle_deg)
    return origin[0] + math.cos(a) * length, origin[1] + math.sin(a) * length


# ----------------------------------------------------------------- player ---
PLAYER_W, PLAYER_H = 48, 64


def draw_player(anim: str, i: int, n: int) -> Image.Image:
    """A caped vampire hunter facing right. Feet at the bottom center of the frame."""
    img, d = new(PLAYER_W, PLAYER_H)
    t = i / n
    cx, base = 24, 62
    bob = step = sway = 0
    arm_angle = 80.0
    slash = False
    if anim == "idle":
        bob = round(math.sin(t * 2 * math.pi) * 0.9)
        sway = round(math.sin(t * 2 * math.pi + 1.0) * 1.5)
        arm_angle = 80 + 4 * math.sin(t * 2 * math.pi)
    elif anim == "walk":
        bob = -abs(round(1.6 * math.sin(t * 2 * math.pi)))
        step = round(5 * math.sin(t * 2 * math.pi))
        sway = round(-3 + 2 * math.sin(t * 2 * math.pi + 1.0))
        arm_angle = 80 - 22 * math.sin(t * 2 * math.pi)
    elif anim == "attack":
        angles = [-115, -70, -15, 25, 55, 75]
        arm_angle = angles[min(i, len(angles) - 1)]
        slash = i in (2, 3, 4)
        sway = -2 - (1 if i >= 2 else 0)
        step = 2 if 2 <= i <= 4 else 0

    # Cape (behind the body).
    top = 24 + bob
    d.polygon(
        [(cx - 6, top), (cx + 2, top), (cx + 1 + sway, 58), (cx - 15 + sway, 59), (cx - 12 + sway // 2, 44)],
        fill=c("blood_d"),
    )
    d.line([(cx - 5, top + 2), (cx - 10 + sway, 56)], fill=c("blood_m"), width=1)
    d.line([(cx - 2, top + 3), (cx - 5 + sway, 57)], fill=c("blood_m"), width=1)

    # Legs (back leg darker).
    d.polygon([(cx - 5 - step, 43 + bob), (cx - 1 - step, 43 + bob), (cx - 1 - step // 2, base), (cx - 6 - step // 2, base)], fill=c("void"))
    d.rectangle([cx - 7 - step // 2, base - 4, cx - 1 - step // 2, base], fill=c("ink"))
    d.polygon([(cx - 1 + step, 43 + bob), (cx + 4 + step, 43 + bob), (cx + 5 + step // 2, base), (cx - 1 + step // 2, base)], fill=c("night"))
    d.line([(cx + 3 + step, 44 + bob), (cx + 4 + step // 2, base - 5)], fill=c("shade"), width=1)
    d.rectangle([cx - 1 + step // 2, base - 4, cx + 6 + step // 2, base], fill=c("ink"))
    d.line([(cx + 6 + step // 2, base - 4), (cx + 6 + step // 2, base - 1)], fill=c("dusk"))

    # Coat.
    d.rectangle([cx - 7, 24 + bob, cx + 6, 46 + bob], fill=c("dusk"))
    d.polygon([(cx - 7, 44 + bob), (cx + 6, 44 + bob), (cx + 8, 50 + bob), (cx - 9, 50 + bob)], fill=c("dusk"))
    d.line([(cx + 6, 25 + bob), (cx + 6, 46 + bob)], fill=c("shade"), width=1)
    d.line([(cx - 1, 25 + bob), (cx - 1, 49 + bob)], fill=c("night"), width=1)  # coat seam
    d.rectangle([cx - 7, 37 + bob, cx + 6, 38 + bob], fill=c("flame_d"))  # belt
    d.rectangle([cx, 37 + bob, cx + 2, 38 + bob], fill=c("flame_l"))  # buckle
    # High collar.
    d.polygon([(cx - 8, 22 + bob), (cx - 4, 22 + bob), (cx - 1, 27 + bob), (cx - 9, 28 + bob)], fill=c("blood_l"))
    d.polygon([(cx + 3, 22 + bob), (cx + 7, 22 + bob), (cx + 7, 28 + bob), (cx + 1, 27 + bob)], fill=c("blood_m"))

    # Head.
    d.ellipse([cx - 5, 9 + bob, cx + 5, 24 + bob], fill=c("skin_l"))
    d.ellipse([cx - 6, 10 + bob, cx - 1, 23 + bob], fill=c("skin_m"))  # shaded back of head
    d.polygon([(cx - 7, 9 + bob), (cx + 5, 8 + bob), (cx + 5, 14 + bob), (cx + 1, 12 + bob), (cx - 6, 15 + bob)], fill=c("ink"))  # slicked hair
    d.rectangle([cx - 8, 12 + bob, cx - 5, 21 + bob], fill=c("ink"))  # long hair behind
    d.point([(cx + 2, 17 + bob), (cx + 4, 17 + bob)], fill=c("blood_h"))  # eyes
    d.point([(cx + 3, 21 + bob)], fill=c("bone"))  # fang
    d.line([(cx + 1, 21 + bob), (cx + 4, 21 + bob)], fill=c("skin_d"))  # mouth

    # Weapon arm: shoulder, forearm, blade.
    shoulder = (cx + 3, 27 + bob)
    hand = polar(shoulder, arm_angle, 10)
    tip = polar(hand, arm_angle - 12, 17)
    if slash:
        d.arc([shoulder[0] - 22, shoulder[1] - 22, shoulder[0] + 22, shoulder[1] + 22], arm_angle - 55, arm_angle + 8, fill=c("bone"), width=2)
        d.arc([shoulder[0] - 19, shoulder[1] - 19, shoulder[0] + 19, shoulder[1] + 19], arm_angle - 45, arm_angle, fill=c("abyss_h"), width=1)
    d.line([shoulder, hand], fill=c("night"), width=4)
    d.line([shoulder, hand], fill=c("shade"), width=1)
    d.line([hand, tip], fill=c("stone_l"), width=3)
    d.line([hand, tip], fill=c("bone"), width=1)
    d.rectangle([hand[0] - 1, hand[1] - 1, hand[0] + 1, hand[1] + 1], fill=c("skin_l"))
    return img


# ------------------------------------------------------------------ enemy ---
ENEMY_W, ENEMY_H = 64, 64


def draw_enemy(anim: str, i: int, n: int) -> Image.Image:
    """The Drowned Thing: a bloated, tentacled horror. Faces right."""
    img, d = new(ENEMY_W, ENEMY_H)
    t = i / n
    cx = 32
    lunge = 0
    reach = 1.0
    mouth_open = 2
    bob = round(math.sin(t * 2 * math.pi))
    if anim == "attack":
        lunge = [-2, 2, 5, 2][min(i, 3)]
        reach = [1.0, 1.25, 1.7, 1.2][min(i, 3)]
        mouth_open = [3, 6, 9, 5][min(i, 3)]
        bob = 0
    bx = cx + lunge

    # Tentacles (drawn first, behind the body).
    for k in range(7):
        sx = bx - 16 + k * 5.5
        sy = 46 + bob
        phase = t * 2 * math.pi + k * 0.9
        pts = [(sx, sy)]
        length = (13 + (k % 3) * 3) * reach
        for s in range(1, 8):
            f = s / 7
            ox = (k - 3) * 2.2 * f + math.sin(phase + f * 3.0) * 3.5 * f
            if anim == "attack" and k >= 4:
                ox += lunge * 0.8 * f  # right-hand tentacles lash forward
            pts.append((sx + ox, sy + f * length))
        pts = [(x, min(y, 62)) for x, y in pts]
        d.line(pts, fill=c("abyss_d"), width=4)
        d.line(pts, fill=c("abyss_m"), width=2)
        d.point([pts[-1]], fill=c("abyss_h"))

    # Body.
    d.ellipse([bx - 21, 14 + bob, bx + 21, 54 + bob], fill=c("abyss_d"))
    d.ellipse([bx - 18, 16 + bob, bx + 18, 50 + bob], fill=c("abyss_m"))
    d.ellipse([bx - 15, 18 + bob, bx + 8, 38 + bob], fill=c("abyss_l"))  # wet highlight
    for hx, hy in [(bx - 8, 21), (bx - 4, 24), (bx - 11, 28), (bx + 2, 20)]:
        d.point([(hx, hy + bob)], fill=c("abyss_h"))
    # Barnacle-like growths.
    for gx, gy in [(bx - 17, 40), (bx + 15, 36), (bx + 11, 46), (bx - 12, 47)]:
        d.ellipse([gx - 2, gy - 2 + bob, gx + 2, gy + 2 + bob], fill=c("stone_l"))
        d.point([(gx, gy + bob)], fill=c("stone_d"))

    # Eyes: a cluster of three.
    for ex, ey, er in [(bx + 4, 25, 3), (bx + 11, 29, 2), (bx - 2, 31, 2)]:
        d.ellipse([ex - er, ey - er + bob, ex + er, ey + er + bob], fill=c("flame_h"))
        d.ellipse([ex - er + 1, ey - er + 1 + bob, ex + er - 1, ey + er - 1 + bob], fill=c("flame_l"))
        d.point([(ex + 1, ey + bob)], fill=c("ink"))

    # Mouth with teeth.
    my = 40 + bob
    d.polygon([(bx + 1, my), (bx + 17, my), (bx + 15, my + mouth_open), (bx + 3, my + mouth_open)], fill=c("blood_d"))
    for tx in range(bx + 3, bx + 16, 3):
        d.point([(tx, my), (tx, my + mouth_open)], fill=c("bone"))
    return img


# ---------------------------------------------------------------- tileset ---
TILE = 32


def stone_tile(seed: int, cracks: int = 0, blood: bool = False, wet: bool = False) -> Image.Image:
    rnd = random.Random(seed)
    img, d = new(TILE, TILE)
    d.rectangle([0, 0, TILE - 1, TILE - 1], fill=c("stone_m"))
    # Four slabs separated by grout.
    d.line([(15, 0), (15, TILE - 1)], fill=c("stone_d"))
    d.line([(0, 15), (TILE - 1, 15)], fill=c("stone_d"))
    d.line([(0, TILE - 1), (TILE - 1, TILE - 1)], fill=c("stone_d"))
    d.line([(TILE - 1, 0), (TILE - 1, TILE - 1)], fill=c("stone_d"))
    d.line([(0, 0), (14, 0)], fill=c("stone_l"))
    d.line([(16, 0), (30, 0)], fill=c("stone_l"))
    d.line([(0, 16), (14, 16)], fill=c("stone_l"))
    d.line([(16, 16), (30, 16)], fill=c("stone_l"))
    for _ in range(95):
        x, y = rnd.randrange(TILE), rnd.randrange(TILE)
        d.point([(x, y)], fill=c(rnd.choice(["stone_l", "stone_d", "stone_d", "stone_l", "stone_h"])))
    for _ in range(cracks):
        x, y = rnd.randrange(4, 28), rnd.randrange(4, 28)
        for _ in range(rnd.randrange(8, 15)):
            d.point([(x, y)], fill=c("stone_d"))
            x = max(1, min(30, x + rnd.choice([-1, 0, 1])))
            y = max(1, min(30, y + rnd.choice([0, 1, 1])))
    if blood:
        cx, cy = rnd.randrange(9, 22), rnd.randrange(9, 22)
        d.ellipse([cx - 7, cy - 5, cx + 7, cy + 5], fill=c("blood_d"))
        d.ellipse([cx - 4, cy - 3, cx + 4, cy + 3], fill=c("blood_m"))
        for _ in range(10):
            d.point([(cx + rnd.randrange(-9, 10), cy + rnd.randrange(-7, 8))], fill=c("blood_d"))
        d.point([(cx - 1, cy - 1), (cx, cy - 1)], fill=c("blood_l"))
    if wet:
        cx, cy = rnd.randrange(10, 22), rnd.randrange(10, 22)
        d.ellipse([cx - 9, cy - 6, cx + 9, cy + 6], fill=c("abyss_d"))
        d.ellipse([cx - 6, cy - 3, cx + 6, cy + 3], fill=c("abyss_m"))
        for _ in range(7):
            d.point([(cx + rnd.randrange(-6, 7), cy + rnd.randrange(-3, 4))], fill=c("abyss_h"))
    return img


def brick_tile(seed: int, mossy: bool = False) -> Image.Image:
    rnd = random.Random(seed)
    img, d = new(TILE, TILE)
    d.rectangle([0, 0, TILE - 1, TILE - 1], fill=c("stone_d"))  # mortar
    for row in range(4):
        y0 = row * 8
        offset = 0 if row % 2 == 0 else 8
        for bx in range(-1, 3):
            x0 = bx * 16 + offset
            x1 = x0 + 14
            if x1 < 0 or x0 > TILE - 1:
                continue  # entirely off this tile
            fill = c(rnd.choice(["stone_m", "stone_m", "stone_l", "shade" if mossy else "stone_m"]))
            d.rectangle([max(x0, 0), y0 + 1, min(x1, TILE - 1), y0 + 6], fill=fill)
            d.line([(max(x0, 0), y0 + 1), (min(x1, TILE - 1), y0 + 1)], fill=c("stone_h"))
            if mossy and rnd.random() < 0.5:
                d.line([(max(x0, 0) + 2, y0 + 6), (min(x0 + 9, TILE - 1), y0 + 6)], fill=c("abyss_m"))
    for _ in range(40):
        d.point([(rnd.randrange(TILE), rnd.randrange(TILE))], fill=c(rnd.choice(["stone_d", "stone_l", "night"])))
    return img


def rubble_tile(seed: int) -> Image.Image:
    rnd = random.Random(seed)
    img = stone_tile(seed, cracks=2)
    d = ImageDraw.Draw(img)
    for _ in range(7):
        x, y = rnd.randrange(3, 27), rnd.randrange(3, 27)
        w, h = rnd.randrange(3, 7), rnd.randrange(2, 5)
        d.polygon([(x, y + h), (x + 1, y), (x + w, y + 1), (x + w + 1, y + h)], fill=c("stone_l"))
        d.line([(x + 1, y), (x + w, y + 1)], fill=c("stone_h"))
        d.line([(x, y + h), (x + w + 1, y + h)], fill=c("stone_d"))
    return img


def build_tileset() -> Image.Image:
    tiles = [
        stone_tile(1),  # 0 floor
        stone_tile(2, cracks=2),  # 1 cracked floor
        stone_tile(3, blood=True),  # 2 bloodstained floor
        stone_tile(4, wet=True),  # 3 wet floor with a puddle
        stone_tile(5, cracks=1),  # 4 worn floor
        brick_tile(6),  # 5 wall brick
        brick_tile(7, mossy=True),  # 6 mossy wall brick
        rubble_tile(8),  # 7 rubble
    ]
    sheet = Image.new("RGBA", (TILE * len(tiles), TILE), (0, 0, 0, 0))
    for k, tile in enumerate(tiles):
        sheet.paste(tile, (k * TILE, 0))
    return sheet


# ------------------------------------------------------------------ props ---
def draw_candle() -> Image.Image:
    """A tall iron candlestick with a lit candle. 16x32; light is added in-engine."""
    img, d = new(16, 32)
    d.rectangle([6, 14, 9, 28], fill=c("stone_d"))  # stem
    d.line([(9, 14), (9, 28)], fill=c("stone_m"))
    d.polygon([(2, 31), (13, 31), (10, 27), (5, 27)], fill=c("stone_d"))  # base
    d.line([(3, 30), (12, 30)], fill=c("stone_m"))
    d.rectangle([4, 12, 11, 13], fill=c("stone_d"))  # cup
    d.rectangle([6, 5, 9, 11], fill=c("bone"))  # candle
    d.line([(6, 5), (6, 11)], fill=c("skin_l"))
    d.line([(9, 5), (9, 11)], fill=c("skin_m"))
    d.point([(8, 12)], fill=c("bone"))
    d.polygon([(7, 4), (8, 4), (9, 2), (8, 0), (7, 2)], fill=c("flame_l"))
    d.point([(8, 3), (8, 2)], fill=c("flame_h"))
    return img


def draw_pillar() -> Image.Image:
    """A fluted gothic pillar. 32x64."""
    img, d = new(32, 64)
    d.rectangle([6, 8, 25, 56], fill=c("stone_m"))
    d.rectangle([6, 8, 11, 56], fill=c("stone_d"))
    d.rectangle([20, 8, 25, 56], fill=c("stone_l"))
    for x in (13, 16, 19):
        d.line([(x, 9), (x, 55)], fill=c("stone_d"))
    d.rectangle([3, 0, 28, 8], fill=c("stone_l"))  # capital
    d.line([(3, 0), (28, 0)], fill=c("stone_h"))
    d.line([(3, 8), (28, 8)], fill=c("stone_d"))
    d.rectangle([3, 56, 28, 63], fill=c("stone_l"))  # base
    d.line([(3, 56), (28, 56)], fill=c("stone_h"))
    d.line([(3, 63), (28, 63)], fill=c("stone_d"))
    rnd = random.Random(11)
    for _ in range(40):
        d.point([(rnd.randrange(6, 26), rnd.randrange(9, 56))], fill=c(rnd.choice(["stone_d", "stone_l", "night"])))
    return img


# ------------------------------------------------------------------ sheets --
def build_sheet(draw_fn, frame_w: int, frame_h: int, anims: dict[str, dict]) -> Image.Image:
    cols = max(a["frames"] for a in anims.values())
    sheet = Image.new("RGBA", (cols * frame_w, len(anims) * frame_h), (0, 0, 0, 0))
    for name, a in anims.items():
        for i in range(a["frames"]):
            sheet.paste(draw_fn(name, i, a["frames"]), (i * frame_w, a["row"] * frame_h))
    return sheet


def write_sheet(name: str, draw_fn, frame_w: int, frame_h: int, anims: dict[str, dict]) -> None:
    sheet = build_sheet(draw_fn, frame_w, frame_h, anims)
    out = ROOT / "assets" / "sprites"
    sheet.save(out / f"{name}.png")
    meta = {"image": f"{name}.png", "frame_w": frame_w, "frame_h": frame_h, "animations": anims}
    (out / f"{name}.json").write_text(json.dumps(meta, indent=2) + "\n")


def main() -> None:
    write_sheet(
        "player",
        draw_player,
        PLAYER_W,
        PLAYER_H,
        {
            "idle": {"row": 0, "frames": 4, "fps": 4, "loop": True},
            "walk": {"row": 1, "frames": 6, "fps": 10, "loop": True},
            "attack": {"row": 2, "frames": 6, "fps": 14, "loop": False},
        },
    )
    write_sheet(
        "drowned_thing",
        draw_enemy,
        ENEMY_W,
        ENEMY_H,
        {
            "idle": {"row": 0, "frames": 4, "fps": 5, "loop": True},
            "attack": {"row": 1, "frames": 4, "fps": 8, "loop": False},
        },
    )
    build_tileset().save(ROOT / "assets" / "tiles" / "tileset.png")
    draw_candle().save(ROOT / "assets" / "props" / "candle.png")
    draw_pillar().save(ROOT / "assets" / "props" / "pillar.png")

    # Everything we just wrote must already conform to the pipeline's rules.
    bad = 0
    for path in sorted((ROOT / "assets").rglob("*.png")):
        report = pi.audit(Image.open(path), PAL)
        print(f"{'OK ' if report['clean'] else 'BAD'} {path.relative_to(ROOT)} {report['size']}")
        bad += 0 if report["clean"] else 1
    if bad:
        raise SystemExit(f"{bad} generated asset(s) are not palette-clean")


if __name__ == "__main__":
    main()
