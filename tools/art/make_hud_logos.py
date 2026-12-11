#!/usr/bin/env python3
"""Makes the small transparent team logos the scoreboard uses (#528).

The source logos in assets/ui/logos/ are 1.2k to 1.5k px images on a white
background. This flood-fills the white from the image edges (so white inside a
logo stays), trims the empty border and writes a 256 px square PNG with a
transparent background to assets/ui/logos/hud/. Run it again whenever a source
logo changes: python3 -I tools/art/make_hud_logos.py
"""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets" / "ui" / "logos"
OUT = SRC / "hud"
SIZE = 256
PAD = 8
# Source file -> output name. The compact marks read best at about 40 px.
LOGOS = {
    "Mischievous Raccoon Football Emblem.png": "bandits.png",
    "Riveted Molten Steel W Logo.png": "wreckers.png",
}
# How far from pure white still counts as background.
WHITE_TOLERANCE = 24


def cut_out(src: Path) -> Image.Image:
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    marker = (255, 0, 255, 0)
    work = im.copy()
    # Fill from every edge point, so a white gap that touches the border is cleared
    # but white that the logo's own outline encloses is kept.
    for x in range(0, w, 16):
        for y in (0, h - 1):
            ImageDraw.floodfill(work, (x, y), marker, thresh=WHITE_TOLERANCE)
    for y in range(0, h, 16):
        for x in (0, w - 1):
            ImageDraw.floodfill(work, (x, y), marker, thresh=WHITE_TOLERANCE)
    alpha = work.getchannel("A")
    # Pull the edge in by a pixel and soften it so no white halo shows on dark bars.
    alpha = alpha.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    im.putalpha(alpha)
    return im


def square(im: Image.Image) -> Image.Image:
    box = im.getchannel("A").point(lambda a: 255 if a > 16 else 0).getbbox()
    if box:
        im = im.crop(box)
    side = max(im.size)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    return canvas.resize((SIZE - 2 * PAD, SIZE - 2 * PAD), Image.LANCZOS)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for source, name in LOGOS.items():
        logo = square(cut_out(SRC / source))
        out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        out.paste(logo, (PAD, PAD))
        out.save(OUT / name, optimize=True)
        print("wrote", (OUT / name).relative_to(ROOT), out.size)


if __name__ == "__main__":
    main()
