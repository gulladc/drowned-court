"""Tests for tools/repair_blade.py. Run: python3 -m unittest discover -s tests"""
import sys
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import repair_blade as rb  # noqa: E402

OUTLINE, FILL = (1, 0, 1, 255), (200, 200, 220, 255)


def truncated_blade() -> Image.Image:
    """A body block on the left and a 5-row blade (outline, 3 fill, outline) cut flat at x=29."""
    img = Image.new("RGBA", (40, 12), (0, 0, 0, 0))
    px = img.load()
    for y in range(2, 10):
        for x in range(0, 8):
            px[x, y] = (90, 80, 90, 255)
    for x in range(10, 30):
        px[x, 4] = OUTLINE
        px[x, 8] = OUTLINE
        for y in (5, 6, 7):
            px[x, y] = FILL
    return img


class RepairBladeTests(unittest.TestCase):
    def test_blade_is_lengthened_and_pointed(self):
        out = np.array(rb.extend_blade(truncated_blade(), 10))
        alpha = out[:, :, 3] > 0
        last = int(np.where(alpha.any(axis=0))[0].max())
        self.assertGreater(last, 29 + 10)  # extended plus a tip
        tip_rows = np.where(alpha[:, last])[0]
        self.assertEqual(len(tip_rows), 1)  # comes to a single-pixel point
        self.assertEqual(tuple(out[tip_rows[0], last]), OUTLINE)

    def test_only_blade_colors_are_used(self):
        before = {tuple(p) for p in np.array(truncated_blade()).reshape(-1, 4) if p[3]}
        after = {tuple(p) for p in np.array(rb.extend_blade(truncated_blade(), 10)).reshape(-1, 4) if p[3]}
        self.assertTrue(after <= before)

    def test_rejects_non_blade_edge(self):
        img = Image.new("RGBA", (10, 10), (0, 0, 0, 0))
        img.putpixel((9, 5), FILL)  # a lone pixel is not a blade
        with self.assertRaises(ValueError):
            rb.extend_blade(img, 5)


if __name__ == "__main__":
    unittest.main()
