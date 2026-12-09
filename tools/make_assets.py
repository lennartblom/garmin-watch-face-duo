"""Generate the per-resolution bitmap fonts and launcher icons.

Usage: python tools/make_assets.py
Needs Pillow. Writes resources-round-<W>x<W>/{fonts,drawables}/.

The time is Roboto Flex (OFL, tools/fonts/), a variable font whose width and
figure-height axes give the tall, narrow, Apple-like numerals without
stretching. Axis values are set per font below. The date is M PLUS Rounded 1c
(OFL), the closest open match to Apple's SF Compact Rounded.
Sizes are fractions of the screen width, tuned on the 280 px sketch.
"""
import os
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
FLEX = ROOT / "tools/fonts/RobotoFlex.ttf"
ROUNDED = ROOT / "tools/fonts/MPLUSRounded1c-Medium.ttf"
ROUNDED_REGULAR = ROOT / "tools/fonts/MPLUSRounded1c-Regular.ttf"
TIME_AXES = "opsz=144,wdth=25,YTFI=788"

# Screen width -> launcher icon size (from the device compiler.json files).
SCREENS = {260: 40, 280: 40, 416: 60, 454: 65, 466: 65}

DIGITS = "0123456789"
UPPER = "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ"

# id -> (font file, size as fraction of width, characters, axes, tracking as fraction of width)
FONTS = {
    # As large as the round screen allows; the outer digits bleed off it.
    "time": (FLEX, 294 / 280, DIGITS, TIME_AXES + ",wght=420", 0),
    # Always-on: same size, thinnest weight, so only about 4 % of pixels light.
    "timeaod": (FLEX, 294 / 280, DIGITS, TIME_AXES + ",wght=100", 0),
    "date": (ROUNDED, 12 / 280, UPPER + DIGITS + ",. ", "-", 0.45 / 280),
    "num": (FLEX, 10 / 280, DIGITS + "×", "opsz=10,wdth=70,wght=700", 0),
}

# MIP screens draw a larger glyph (see FaceView GLYPH_R_MIP), so the floors
# factor inside the stairs grows with it.
MIP = (260, 280)
NUM_MIP = 12.5 / 280
# ...and needs a wider gap between hours and minutes, so the big time
# shrinks a little to keep the outer digits on the screen.
TIME_MIP = 272 / 280
# Small smoothed text crumbles on MIP's four grey levels, so the date there is
# the lighter Regular weight, 13/14 px, crisp 1-bit, with 1 px extra spacing.
DATE_MIP = (ROUNDED_REGULAR, 13 / 260, 1)


def make_icon(size: int, out: Path) -> None:
    """The glyph itself: open white arc, four dots, on black."""
    s = 4  # supersample
    n = size * s
    img = Image.new("RGBA", (n, n), (0, 0, 0, 255))
    d = ImageDraw.Draw(img)
    c, r = n / 2, n * 0.36
    sw = max(int(r * 0.17), 1)
    box = [c - r, c - r, c + r, c + r]
    # PIL angles: 0 = 3 o'clock, clockwise. Clock 238..482 -> PIL 148..392.
    d.arc(box, 148, 392, fill=(72, 72, 74, 255), width=sw)
    d.arc(box, 148, 300, fill=(255, 255, 255, 255), width=sw)
    import math
    for a in (214.8, 191.6, 168.4, 145.2):
        t = math.radians(a - 90)
        x, y = c + r * math.cos(t) - sw / 2 * 0.0, c + r * math.sin(t)
        dr = sw * 0.66
        d.ellipse([x - dr, y - dr, x + dr, y + dr], fill=(255, 255, 255, 255))
    img.resize((size, size), Image.LANCZOS).save(out)


def main() -> None:
    maker = ROOT / "tools/make_font.py"
    for w, icon in SCREENS.items():
        base = ROOT / f"resources-round-{w}x{w}"
        fonts = base / "fonts"
        draw = base / "drawables"
        fonts.mkdir(parents=True, exist_ok=True)
        draw.mkdir(parents=True, exist_ok=True)
        entries = []
        for fid, (ttf, frac, chars, axes, track) in FONTS.items():
            if fid == "num" and w in MIP:
                frac = NUM_MIP
            if fid == "time" and w in MIP:
                frac = TIME_MIP
            mono = fid == "date" and w in MIP
            if mono:
                ttf, frac, track_px = DATE_MIP
                track = track_px / w
            px = round(w * frac)
            subprocess.run([sys.executable, str(maker), str(ttf), str(px), chars, str(fonts / fid),
                            axes, f"{w * track:.2f}"] + (["mono"] if mono else []), check=True)
            aa = "false" if mono else "true"
            entries.append(f'    <font id="{fid.capitalize()}" filename="{fid}.fnt" antialias="{aa}" />')
        (fonts / "fonts.xml").write_text("<fonts>\n" + "\n".join(entries) + "\n</fonts>\n")
        make_icon(icon, draw / "launcher_icon.png")
        (draw / "drawables.xml").write_text(
            '<drawables>\n    <bitmap id="LauncherIcon" filename="launcher_icon.png" />\n</drawables>\n')


if __name__ == "__main__":
    main()
