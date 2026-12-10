"""Generate the per-resolution bitmap fonts and launcher icons.

Usage: python tools/make_assets.py
Needs Pillow. Writes generated/round-<W>x<W>/{fonts,drawables}/.

The time is Roboto Flex (OFL, tools/fonts/), a variable font whose width and
figure-height axes give the tall, narrow, Apple-like numerals without
stretching. Axis values are set per font below. The date is Inter (OFL), the
closest open match to Apple's SF Pro.
Sizes are fractions of the screen width, tuned on the 280 px sketch.
"""
import os
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
FLEX = ROOT / "tools/fonts/RobotoFlex.ttf"
INTER = ROOT / "tools/fonts/InterDate.ttf"  # see tools/open_digits.py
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
    "date": (INTER, 11.9 / 280, UPPER + DIGITS + ",. ", "opsz=14,wght=550", 0.7 / 280),
    "num": (FLEX, 10 / 280, DIGITS + "×", "opsz=10,wdth=70,wght=700", 0),
}

# MIP screens draw a larger glyph (see FaceView GLYPH_R_MIP), so the floors
# factor inside the stairs grows with it.
MIP = (260, 280)
NUM_MIP = 12.5 / 280
# ...and needs a wider gap between hours and minutes, so the big time
# shrinks a little to keep the outer digits on the screen.
TIME_MIP = 272 / 280
# On MIP the date is one pixel larger and regular weight, so the letters and
# the counters of 6, 8 and 9 stay open on the coarse pixels.
DATE_MIP_AXES = "opsz=14,wght=400"
DATE_MIP = 12.9 / 280
# MIP can't show grey edge pixels, so the big digits there are crisp 1-bit
# glyphs with an even staircase instead of smoothed ones it rounds unevenly.
MONO_MIP = ("time",)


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
        base = ROOT / f"generated/round-{w}x{w}"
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
            if fid == "date" and w in MIP:
                axes, frac = DATE_MIP_AXES, DATE_MIP
            px = round(w * frac)
            mono = w in MIP and fid in MONO_MIP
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
