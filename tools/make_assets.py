"""Generate the per-resolution bitmap fonts and launcher icons.

Usage: python tools/make_assets.py
Needs Pillow. Writes resources-round-<W>x<W>/{fonts,drawables}/.

The type is Roboto (Apache 2.0), taken from the Connect IQ SDK font folder.
To try another face (e.g. Inter), change FACE_* below and run again.
Sizes are fractions of the screen width, tuned on the 280 px sketch.
"""
import os
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
GARMIN_FONTS = Path.home() / "Library/Application Support/Garmin/ConnectIQ/Fonts"
FACE_MEDIUM = GARMIN_FONTS / "Roboto-Medium.ttf"
FACE_REGULAR = GARMIN_FONTS / "Roboto-Regular.ttf"

# Screen width -> launcher icon size (from the device compiler.json files).
SCREENS = {260: 40, 280: 40, 416: 60, 454: 65, 466: 65}

DIGITS = "0123456789"
LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyzÄÖÜäöüß"

# id -> (ttf, size as fraction of width, characters)
FONTS = {
    "time": (FACE_MEDIUM, 0.257, DIGITS + ":"),
    "timeaod": (FACE_REGULAR, 0.230, DIGITS + ":"),
    "date": (FACE_MEDIUM, 0.054, LETTERS + DIGITS + ". -"),
    "num": (FACE_MEDIUM, 0.085, DIGITS + "-"),
}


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
        for fid, (ttf, frac, chars) in FONTS.items():
            px = round(w * frac)
            subprocess.run([sys.executable, str(maker), str(ttf), str(px), chars, str(fonts / fid)], check=True)
            entries.append(f'    <font id="{fid.capitalize()}" filename="{fid}.fnt" antialias="true" />')
        (fonts / "fonts.xml").write_text("<fonts>\n" + "\n".join(entries) + "\n</fonts>\n")
        make_icon(icon, draw / "launcher_icon.png")
        (draw / "drawables.xml").write_text(
            '<drawables>\n    <bitmap id="LauncherIcon" filename="launcher_icon.png" />\n</drawables>\n')


if __name__ == "__main__":
    main()
