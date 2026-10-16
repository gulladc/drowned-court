"""Tests for tools/pixel_import.py. Run: python3 -m unittest discover -s tests"""
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import pixel_import as pi  # noqa: E402

PALETTE = pi.load_palette(ROOT / "assets" / "palettes" / "gothic_base.json")


def make_clean_sprite() -> Image.Image:
    """A small hand-built sprite using only palette colors, with transparency."""
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    px = img.load()
    for y in range(3, 10):
        for x in range(3, 9):
            px[x, y] = (*PALETTE["blood_m"], 255)
    for x in range(3, 9):
        px[x, 3] = (*PALETTE["blood_h"], 255)
    px[5, 6] = (*PALETTE["bone"], 255)
    return img


def make_fake_pixel(clean: Image.Image, factor: int) -> Image.Image:
    """Simulate a general image model: upscale smoothly, add noise, soften alpha."""
    big = clean.resize((clean.width * factor, clean.height * factor), Image.BICUBIC)
    arr = np.array(big).astype(np.int16)
    rng = np.random.default_rng(0)
    arr[:, :, :3] += rng.integers(-6, 7, size=arr[:, :, :3].shape)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


class PaletteTests(unittest.TestCase):
    def test_palette_loads(self):
        self.assertEqual(len(PALETTE), 26)
        self.assertEqual(PALETTE["ink"], (11, 10, 16))

    def test_snap_makes_image_clean(self):
        noisy = make_fake_pixel(make_clean_sprite(), 1)
        self.assertFalse(pi.audit(noisy, PALETTE)["clean"])
        snapped = pi.snap_to_palette(noisy, PALETTE)
        self.assertTrue(pi.audit(snapped, PALETTE)["clean"])

    def test_snap_is_idempotent(self):
        once = pi.snap_to_palette(make_fake_pixel(make_clean_sprite(), 1), PALETTE)
        twice = pi.snap_to_palette(once, PALETTE)
        self.assertTrue(np.array_equal(np.array(once), np.array(twice)))


class GridTests(unittest.TestCase):
    def test_factor_recovers_original_sprite(self):
        clean = make_clean_sprite()
        fake = make_fake_pixel(clean, 4)
        result = pi.process(fake, PALETTE, factor=4)
        self.assertEqual(result.size, clean.size)
        self.assertTrue(pi.audit(result, PALETTE)["clean"])
        # The recovered sprite should match the original almost everywhere.
        a, b = np.array(result), np.array(clean)
        mismatched = (a != b).any(axis=2).sum()
        self.assertLessEqual(mismatched, 4, f"{mismatched} pixels differ from the original")

    def test_target_height(self):
        out = pi.process(make_fake_pixel(make_clean_sprite(), 4), PALETTE, target_height=12)
        self.assertEqual(out.size[1], 12)
        self.assertTrue(pi.audit(out, PALETTE)["clean"])


class OutlineTests(unittest.TestCase):
    def test_outline_grows_canvas_and_stays_clean(self):
        out = pi.process(make_clean_sprite(), PALETTE, outline="ink")
        self.assertEqual(out.size, (14, 14))
        self.assertTrue(pi.audit(out, PALETTE)["clean"])
        # The sprite's top row was y=3; after 1px padding it is y=4, so the outline is y=3.
        self.assertEqual(tuple(int(v) for v in np.array(out)[3, 5]), (*PALETTE["ink"], 255))
        self.assertEqual(int(np.array(out)[0, 0, 3]), 0)  # corner stays transparent


class CliTests(unittest.TestCase):
    def test_check_flags_dirty_and_passes_clean(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            make_clean_sprite().save(d / "clean.png")
            make_fake_pixel(make_clean_sprite(), 1).save(d / "dirty.png")
            pal = str(ROOT / "assets" / "palettes" / "gothic_base.json")
            self.assertEqual(pi.main([str(d / "clean.png"), "--palette", pal, "--check"]), 0)
            self.assertEqual(pi.main([str(d / "dirty.png"), "--palette", pal, "--check"]), 1)

    def test_folder_processing(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / "in").mkdir()
            make_fake_pixel(make_clean_sprite(), 4).save(d / "in" / "a.png")
            pal = str(ROOT / "assets" / "palettes" / "gothic_base.json")
            code = pi.main([str(d / "in"), str(d / "out"), "--palette", pal, "--factor", "4"])
            self.assertEqual(code, 0)
            self.assertEqual(pi.main([str(d / "out"), "--palette", pal, "--check"]), 0)


if __name__ == "__main__":
    unittest.main()
