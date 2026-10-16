"""Tests for tools/build_sheet.py. Run: python3 -m unittest discover -s tests"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import build_sheet as bs  # noqa: E402
import pixel_import as pi  # noqa: E402

PALETTE_PATH = str(ROOT / "assets" / "palettes" / "gothic_base.json")
PALETTE = pi.load_palette(PALETTE_PATH)


def figure(canvas=(40, 40), feet_x=20, bottom=30, color="blood_m", shift=0) -> Image.Image:
    """A 6px wide, 10px tall figure standing on `bottom`, feet centered on feet_x."""
    img = Image.new("RGBA", canvas, (0, 0, 0, 0))
    px = img.load()
    for y in range(bottom - 9, bottom + 1):
        for x in range(feet_x - 3 + shift, feet_x + 3 + shift):
            px[x, y] = (*PALETTE[color], 255)
    return img


class AnchorTests(unittest.TestCase):
    def test_auto_anchor_finds_feet(self):
        self.assertEqual(bs.auto_anchor([figure(feet_x=20, bottom=30)]), (20, 30))

    def test_place_puts_feet_on_bottom_center(self):
        cell, clipped = bs.place(figure(feet_x=22, bottom=31), (22, 31), (16, 16))
        self.assertEqual(clipped, 0)
        alpha = np.array(cell)[:, :, 3] > 0
        rows = np.where(alpha.any(axis=1))[0]
        cols = np.where(alpha.any(axis=0))[0]
        self.assertEqual(int(rows.max()), 15)  # feet on the bottom row
        self.assertAlmostEqual((cols.min() + cols.max()) / 2, 7.5, delta=1.0)  # centered in a 16px cell

    def test_place_reports_clipping(self):
        _, clipped = bs.place(figure(feet_x=20, bottom=30), (20, 30), (4, 16))  # cell far too narrow
        self.assertGreater(clipped, 0)


class SheetTests(unittest.TestCase):
    def test_frame_selection(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            frames = d / "swing"
            frames.mkdir()
            for i in range(5):
                figure(shift=i - 2).save(frames / f"f{i}.png")
            code = bs.main(
                ["hero", "--palette", PALETTE_PATH, "--frame-size", "24x20",
                 "--anim", f"swing={frames},fps=12,frames=1+3+4", "--out-dir", str(d / "out")]
            )
            self.assertEqual(code, 0)
            meta = json.loads((d / "out" / "hero.json").read_text())
            self.assertEqual(meta["animations"]["swing"]["frames"], 3)
            self.assertEqual(Image.open(d / "out" / "hero.png").size, (72, 20))

    def test_builds_sheet_and_metadata(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            frames = d / "walk"
            frames.mkdir()
            for i in range(3):
                figure(shift=i - 1).save(frames / f"f{i}.png")
            figure(color="blood_h").save(d / "idle.png")
            code = bs.main(
                ["hero", "--palette", PALETTE_PATH, "--frame-size", "24x20",
                 "--anim", f"idle={d / 'idle.png'},fps=4",
                 "--anim", f"walk={frames},fps=9", "--out-dir", str(d / "out")]
            )
            self.assertEqual(code, 0)
            meta = json.loads((d / "out" / "hero.json").read_text())
            self.assertEqual((meta["frame_w"], meta["frame_h"]), (24, 20))
            self.assertEqual(meta["animations"]["idle"], {"row": 0, "frames": 1, "fps": 4.0, "loop": True})
            self.assertEqual(meta["animations"]["walk"]["frames"], 3)
            sheet = Image.open(d / "out" / "hero.png")
            self.assertEqual(sheet.size, (72, 40))
            self.assertTrue(pi.audit(sheet, PALETTE)["clean"])


if __name__ == "__main__":
    unittest.main()
