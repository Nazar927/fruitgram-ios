"""Draws the app icons and the logo from one picture (runs on any computer).

Usage: python make_icons.py art-notext.png

The picture is the logo without a background. Every icon is the same logo with
other colours, the result goes to assets/. Needs Pillow and numpy.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ASSETS = Path(__file__).resolve().parent.parent / "assets"

# name: colour at the top, colour at the bottom, turn of the fruit, turn of the plane (degrees)
ICONS = {
    "FruitLime": ((139, 222, 74), (18, 138, 84), 50, -125),
    "FruitCherry": ((255, 107, 139), (190, 16, 72), -46, 75),
    "FruitBlueberry": ((84, 178, 255), (24, 62, 200), 205, -40),
    "FruitLemon": ((255, 226, 92), (247, 146, 22), 17, 140),
    "FruitNight": ((58, 58, 72), (9, 9, 15), 0, 0),
}
DEFAULT = ((183, 44, 254), (86, 5, 213), 0, 0)
SIZES = {"60x60@2x": 120, "60x60@3x": 180, "76x76@2x~ipad": 152, "83.5x83.5@2x~ipad": 167}


def turn(art, fruit, plane):
    """Other colours for the fruit and for the shadows of the paper plane."""
    if not fruit and not plane:
        return art
    hsv = np.asarray(art.convert("RGB").convert("HSV")).astype(int)
    hue, saturation, value = hsv[..., 0] * 360 / 255, hsv[..., 1], hsv[..., 2]
    rows = np.arange(art.height)[:, None]
    is_fruit = ((hue < 62) | (hue > 340)) & (saturation > 60) & (value > 222) & (rows < 540)
    is_plane = (hue > 225) & (hue < 300) & (saturation > 8)
    hue = np.where(is_fruit, hue + fruit, np.where(is_plane, hue + plane, hue)) % 360
    hsv[..., 0] = np.round(hue * 255 / 360).astype(int)
    result = Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGBA")
    result.putalpha(art.getchannel("A"))
    return result


def icon(art, size, top, bottom):
    big = size * 4
    column = np.linspace(0, 1, big)[:, None]
    gradient = np.array(top)[None, :] * (1 - column) + np.array(bottom)[None, :] * column
    image = Image.fromarray(np.repeat(np.round(gradient).astype(np.uint8)[:, None, :], big, axis=1), "RGB").convert("RGBA")
    side = round(big * 0.9377)
    image.alpha_composite(art.resize((side, side), Image.LANCZOS), (round(big * 0.0423), round(big * 0.128)))
    return image.resize((size, size), Image.LANCZOS)


def main():
    art = Image.open(sys.argv[1]).convert("RGBA")
    for name, (top, bottom, fruit, plane) in ICONS.items():
        colored = turn(art, fruit, plane)
        for suffix, size in SIZES.items():
            icon(colored, size, top, bottom).convert("RGB").save(ASSETS / f"{name}{suffix}.png", optimize=True)

    # The logo for pages inside the app, with round corners.
    logo = icon(art, 360, *DEFAULT[:2])
    mask = Image.new("L", (1440, 1440), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 1439, 1439), radius=330, fill=255)
    logo.putalpha(mask.resize((360, 360), Image.LANCZOS))
    logo.save(ASSETS / "FruitgramLogo@3x.png", optimize=True)


if __name__ == "__main__":
    main()
