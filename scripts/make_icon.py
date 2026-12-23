#!/usr/bin/env python3
"""Draws the app icon: one sung line in white, with two softer voices around it, on the brand gradient.

Usage: uv run --with pillow scripts/make_icon.py App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png
"""
import sys

from PIL import Image, ImageDraw

SIZE, SCALE = 1024, 4
INDIGO, PURPLE = (0x4F, 0x46, 0xC8), (0x8E, 0x3B, 0xC4)
# Bar heights of the lead voice, as shares of the icon.
BARS = (0.16, 0.30, 0.50, 0.36, 0.60, 0.42, 0.24, 0.13)


def gradient(n):
    line = Image.new("RGB", (2 * n - 1, 1))
    line.putdata([tuple(round(a + (b - a) * i / (2 * n - 2)) for a, b in zip(INDIGO, PURPLE)) for i in range(2 * n - 1)])
    picture = Image.new("RGB", (n, n))
    for y in range(n):
        picture.paste(line.crop((y, 0, y + n, 1)), (0, y))
    return picture


def voice(picture, dx, dy, scale, opacity):
    n = picture.width
    layer = Image.new("L", picture.size, 0)
    draw = ImageDraw.Draw(layer)
    width, gap = 0.054 * n, 0.036 * n
    left = (n - (len(BARS) * width + (len(BARS) - 1) * gap)) / 2 + dx * n
    for i, height in enumerate(BARS):
        h = max(width, height * scale * n)
        x, y = left + i * (width + gap), n * (0.5 + dy) - h / 2
        draw.rounded_rectangle((x, y, x + width, y + h), radius=width / 2, fill=round(255 * opacity))
    picture.paste((255, 255, 255), (0, 0), layer)


def main(path):
    icon = gradient(SIZE * SCALE)
    voice(icon, 0.0, -0.17, 0.62, 0.28)
    voice(icon, 0.0, 0.17, 0.62, 0.28)
    voice(icon, 0.0, 0.0, 1.0, 1.0)
    icon.resize((SIZE, SIZE), Image.LANCZOS).save(path, "PNG", optimize=True)


if __name__ == "__main__":
    main(sys.argv[1])
