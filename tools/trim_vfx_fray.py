#!/usr/bin/env python3
"""Remove loose, frayed edge pixels from a VFX GIF (pixels with fewer than 4 opaque neighbours, 3 passes), then write
the strip with tools/make_vfx_strip.py's layout. Used for the Hollow crescent so its trail can be made in code.
Usage: trim_vfx_fray.py raw/x.gif NAME   (writes assets/vfx/NAME.png; keep the existing NAME.json)"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

im = Image.open(sys.argv[1])
frames = []
for i in range(im.n_frames):
    im.seek(i)
    a = np.array(im.convert("RGBA"))
    m = a[..., 3] > 0
    for _ in range(3):
        nb = ndi.convolve(m.astype(int), np.ones((3, 3), int), mode="constant") - m
        m = m & (nb >= 4)
    a[~m] = 0
    frames.append(Image.fromarray(a))
w, h = frames[0].size
strip = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
for n, f in enumerate(frames):
    strip.paste(f, (n * w, 0))
strip.save(f"assets/vfx/{sys.argv[2]}.png")
print("wrote", sys.argv[2], len(frames), "frames")
