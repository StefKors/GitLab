#!/usr/bin/env python3
"""Compose App Store screenshots: a caption above a window, on Merger blue.

Reads the captures made by Scripts/screenshots/make_screenshots.sh and writes
Screenshots/store/mac/ at 2880x1800. It uploads nothing.

Usage: python3 Scripts/make_store_screenshots.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

# Every caption, in store order: capture, appearance, title, subtitle.
CAPTIONS = [
    ("01-list", "dark", "All your merge requests", "From GitLab and GitHub, in the menu bar"),
    ("02-reviews", "light", "See what waits for you", "Every request that needs your review"),
    ("03-repository", "dark", "Look at one repository", "Click it to filter the list"),
    ("04-accounts", "light", "GitLab and GitHub together", "Sign in to both"),
]

SIZE = (2880, 1800)
TITLE_Y, SUBTITLE_Y, TOP, BOTTOM = 170, 300, 410, 90  # centres of the text, then room around the window
ROOT = Path(__file__).resolve().parent.parent / "Screenshots"
FONT = "/System/Library/Fonts/SFNS.ttf"
COLORS = {  # top and bottom of the page, title, subtitle
    "light": ((222, 236, 255), (140, 190, 255), (14, 32, 66), (44, 74, 124)),
    "dark": ((16, 32, 62), (28, 72, 140), (255, 255, 255), (190, 214, 250)),
}


def font(size, weight):
    face = ImageFont.truetype(FONT, size)
    axes = [axis["name"].decode() if isinstance(axis["name"], bytes) else axis["name"] for axis in face.get_variation_axes()]
    defaults = [axis["default"] for axis in face.get_variation_axes()]
    face.set_variation_by_axes([weight if name == "Weight" else size if name == "Optical Size" and size < 28 else value
                                for name, value in zip(axes, defaults)])
    return face


def compose(source, target, appearance, title, subtitle):
    w, h = SIZE
    top, bottom, title_color, subtitle_color = COLORS[appearance]
    ramp = Image.new("RGB", (1, h))
    ramp.putdata([tuple(round(a + (b - a) * y / (h - 1)) for a, b in zip(top, bottom)) for y in range(h)])
    page = ramp.resize((w, h))
    draw = ImageDraw.Draw(page)
    draw.text((w / 2, TITLE_Y), title, font=font(148, 750), fill=title_color, anchor="mm")
    draw.text((w / 2, SUBTITLE_Y), subtitle, font=font(68, 450), fill=subtitle_color, anchor="mm")

    window = Image.open(source)
    solid = window.getchannel("A").point(lambda a: 255 if a > 200 else 0).getbbox()
    scale = min((h - TOP - BOTTOM) / (solid[3] - solid[1]), w * 0.62 / (solid[2] - solid[0]))
    window = window.resize((round(window.width * scale), round(window.height * scale)), Image.LANCZOS)
    left, upper, right, lower = (round(value * scale) for value in solid)
    x = (w - left - right) // 2
    y = TOP + (h - TOP - BOTTOM - (lower - upper)) // 2 - upper
    page.paste(window, (x, y), window)
    target.parent.mkdir(parents=True, exist_ok=True)
    page.save(target, optimize=True)


def main():
    for number, (name, appearance, title, subtitle) in enumerate(CAPTIONS, 1):
        source = ROOT / "mac" / appearance / f"{name}.png"
        if not source.exists():
            raise SystemExit(f"{source} is missing; run Scripts/screenshots/make_screenshots.sh first")
        compose(source, ROOT / "store" / "mac" / f"{number:02}-{name[3:]}.png", appearance, title, subtitle)
    print(f"Wrote {len(CAPTIONS)} images to {ROOT / 'store' / 'mac'}")


if __name__ == "__main__":
    main()
