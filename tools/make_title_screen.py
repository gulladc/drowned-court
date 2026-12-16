"""Build the title screen art from the PixelLab scene and two OFL gothic fonts.

Usage: python3 tools/make_title_screen.py
Reads raw/title/pixellab_title.png (PixelLab output, may have a transparent background) and writes:
  assets/ui/title_background.png  the scene, transparent areas filled with its darkest color (native size)
  assets/ui/title_logo.png        "The Drowned Court" in UnifrakturCook, pixel-rendered with outline (native size)
  assets/ui/press_start.png       "Press Start" in Grenze Gotisch (native size)
  docs/title.png                  README banner: background + logo, 3x nearest-neighbor
Text is rendered without anti-aliasing at the scene's own pixel size, so it scales like the art.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONTS = ROOT / "tools" / "fonts"
WATER = (10, 6, 17)       # the scene's darkest color
OUTLINE = (2, 2, 9)
GLOW = (67, 20, 44)       # crimson drop shadow
FILL = (214, 232, 226)    # moonlit bone
EDGE = (117, 211, 204)    # teal, from the stained glass
LOGO_TOP = 8              # px from the top of the native scene


def text_layer(txt, font_path, size, fill=FILL, edge=EDGE, glow=True, weight=None):
    font = ImageFont.truetype(str(font_path), size)
    if weight is not None:
        font.set_variation_by_axes([weight])
    left, top, right, bottom = font.getbbox(txt)
    w, h = right - left + 8, bottom - top + 8
    mask = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(mask)
    draw.fontmode = "1"  # no anti-aliasing: hard pixel edges
    draw.text((4 - left, 4 - top), txt, font=font, fill=255)
    m = mask.load()
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = out.load()

    def on(x, y):
        return 0 <= x < w and 0 <= y < h and m[x, y] > 0

    for y in range(h):
        for x in range(w):
            if on(x, y):
                px[x, y] = (*(fill if on(x, y + 1) else edge), 255)
            elif any(on(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                px[x, y] = (*OUTLINE, 255)
            elif glow and any(on(x + dx, y - 2) for dx in (-1, 0, 1)):
                px[x, y] = (*GLOW, 255)
    return out


def main():
    src = Image.open(ROOT / "raw" / "title" / "pixellab_title.png").convert("RGBA")
    bg = Image.new("RGBA", src.size, (*WATER, 255))
    bg.alpha_composite(src)
    ui = ROOT / "assets" / "ui"
    ui.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(ui / "title_background.png")

    logo = text_layer("The Drowned Court", FONTS / "UnifrakturCook-Bold.ttf", 28)
    logo.save(ui / "title_logo.png")
    start = text_layer("Press Start", FONTS / "GrenzeGotisch.ttf", 14, fill=(248, 203, 132), edge=(185, 100, 77),
                       glow=False, weight=600)
    start.save(ui / "press_start.png")

    banner = bg.copy()
    banner.alpha_composite(logo, ((bg.width - logo.width) // 2, LOGO_TOP))
    banner.convert("RGB").resize((bg.width * 3, bg.height * 3), Image.NEAREST).save(ROOT / "docs" / "title.png")
    print("logo", logo.size, "press_start", start.size, "background", bg.size)


if __name__ == "__main__":
    main()
