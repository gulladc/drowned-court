#!/usr/bin/env python3
"""Draws the placeholder coin pickup (assets/vfx/coin.png, 16x16, unlit so it keeps its own gold)."""
from PIL import Image

ROWS = [
    "................",
    "................",
    "......oooo......",
    "....ooyyyyoo....",
    "...oyyhhyyyyo...",
    "...oyhhyyyyyo...",
    "..oyyhyyyyyyyo..",
    "..oyyyyyddyyyo..",
    "..oyyyyyddyyyo..",
    "..oyyyyyyyyydo..",
    "...oyyyyyyydo...",
    "...oyyyyyydDo...",
    "....ooddddoo....",
    "......oooo......",
    "................",
    "................",
]
COLORS = {
    "o": (96, 58, 18, 255),
    "y": (236, 184, 64, 255),
    "h": (255, 236, 150, 255),
    "d": (186, 128, 36, 255),
    "D": (140, 92, 26, 255),
}

img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
for y, row in enumerate(ROWS):
    for x, ch in enumerate(row):
        if ch in COLORS:
            img.putpixel((x, y), COLORS[ch])
img.save("assets/vfx/coin.png")
print("wrote assets/vfx/coin.png")
