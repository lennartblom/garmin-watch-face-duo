"""Generate the per-resolution bitmap fonts and launcher icons.

Usage: python tools/make_assets.py
Needs Pillow. Writes generated/round-<W>x<W>/{fonts,drawables,digits}/.

The big time is not a font but one bitmap per digit (digits/): Connect IQ
imports custom fonts as 1-bit whatever the antialias flag says, so large
numerals came out with hard, stepped edges. Bitmaps keep smooth edges, the
edge pre-blended onto the black background (the compiler would dither soft
alpha): every grey on AMOLED, on MIP the two of its palette (#555555,
#AAAAAA).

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

import json

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FLEX = ROOT / "tools/fonts/RobotoFlex.ttf"
INTER = ROOT / "tools/fonts/InterDate.ttf"  # see tools/open_digits.py
TIME_AXES = "opsz=144,wdth=25,YTFI=788"

# Screen width -> launcher icon size (from the device compiler.json files).
SCREENS = {260: 40, 280: 40, 416: 60, 454: 65, 466: 65}

DIGITS = "0123456789"
UPPER = "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ"

# Big time digits, drawn as bitmaps: prefix -> (size as fraction of width,
# axes, colour). T: as large as the round screen allows, the outer digits
# bleed off it. A: always-on, same size, thinnest weight and grey, so only
# about 4 % of pixels light (AMOLED only).
DIGIT_SETS = {
    "T": (294 / 280, TIME_AXES + ",wght=420", (0xF2, 0xF2, 0xF7)),
    "A": (294 / 280, TIME_AXES + ",wght=100", (0x8E, 0x8E, 0x93)),
}

# id -> (font file, size as fraction of width, characters, axes, tracking as fraction of width)
FONTS = {
    "date": (INTER, 11.9 / 280, UPPER + DIGITS + ",. ", "opsz=14,wght=550", 0.7 / 280),
    "num": (FLEX, 10 / 280, DIGITS + "×", "opsz=10,wdth=70,wght=700", 0),
}

# MIP screens draw a larger glyph (see FaceView GLYPH_R_MIP), so the floors
# factor inside the stairs grows with it.
MIP = (260, 280)
# ...and needs a wider gap between hours and minutes, so the big time
# shrinks a little to keep the outer digits on the screen.
TIME_MIP = 272 / 280
# On MIP the date is one pixel larger and regular weight, so the letters and
# the counters of 6, 8 and 9 stay open on the coarse pixels.
DATE_MIP_AXES = "opsz=14,wght=400"
DATE_MIP = 12.9 / 280
MONO_MIP = ()
AXIS_NAMES = {"opsz": "optical size", "wdth": "width", "wght": "weight",
              "YTFI": "parametric figure height"}


def load_font(ttf: Path, px: int, axes: str) -> ImageFont.FreeTypeFont:
    font = ImageFont.truetype(str(ttf), px)
    info = font.get_variation_axes()
    values = [a["default"] for a in info]
    for kv in axes.split(","):
        tag, v = kv.split("=")
        idx = next(i for i, a in enumerate(info)
                   if a["name"].decode().lower() == AXIS_NAMES[tag])
        values[idx] = float(v)
    font.set_variation_by_axes(values)
    return font


# The floors factor ("2x", "3x") on MIP: hand-drawn pixel glyphs, since any
# outline font at 7 px comes out blotchy in 1-bit. Drawn 1 px wide, then
# widened to the right, so stems are 2 px and the figures read bold.
PIXEL_GLYPHS = {
    "0": ".XX.|X..X|X..X|X..X|X..X|X..X|.XX.",
    "1": "..X.|.XX.|..X.|..X.|..X.|..X.|..X.",
    "2": ".XX.|X..X|...X|..X.|.X..|X...|XXXX",
    "3": ".XX.|X..X|...X|.XX.|...X|X..X|.XX.",
    "4": "X..X|X..X|X..X|XXXX|...X|...X|...X",
    "5": "XXXX|X...|XXX.|...X|...X|X..X|.XX.",
    "6": ".XX.|X...|X...|XXX.|X..X|X..X|.XX.",
    "7": "XXXX|...X|...X|..X.|..X.|.X..|.X..",
    "8": ".XX.|X..X|X..X|.XX.|X..X|X..X|.XX.",
    "9": ".XX.|X..X|X..X|.XXX|...X|...X|.XX.",
    "\u00d7": "....|....|X..X|.XX.|.XX.|X..X|....",
}


def make_pixel_font(out: Path) -> None:
    """Writes out.png / out.fnt (BMFont text) from PIXEL_GLYPHS."""
    gw, gh = 5, 7
    keys = list(PIXEL_GLYPHS)
    img = Image.new("RGBA", (len(keys) * (gw + 1) + 1, gh + 2), (255, 255, 255, 0))
    lines = []
    for i, ch in enumerate(keys):
        x0 = 1 + i * (gw + 1)
        for y, row in enumerate(PIXEL_GLYPHS[ch].split("|")):
            for x, v in enumerate(row):
                if v == "X":
                    for dx in (0, 1):
                        img.putpixel((x0 + x + dx, 1 + y), (255, 255, 255, 255))
        lines.append(f"char id={ord(ch)} x={x0} y=1 width={gw} height={gh} xoffset=0 "
                     f"yoffset=0 xadvance={gw + 1} page=0 chnl=15")
    img.save(out.with_suffix(".png"))
    out.with_suffix(".fnt").write_text(
        f'info face="Pixel" size={gh} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 '
        f'aa=0 padding=0,0,0,0 spacing=0,0\n'
        f"common lineHeight={gh + 1} base={gh} scaleW={img.width} scaleH={img.height} pages=1 packed=0\n"
        f'page id=0 file="{out.name}.png"\nchars count={len(keys)}\n' + "\n".join(lines) + "\n")


def make_digits(w: int, out: Path) -> list:
    """One PNG per digit and set, all as tall as the tallest digit. Writes
    digits.json: per set the image top relative to the baseline (negative),
    the left padding for glyphs that overhang their origin, and the advance
    of each digit."""
    out.mkdir(parents=True, exist_ok=True)
    entries, metrics = [], {}
    mip = w in MIP
    for prefix, (frac, axes, color) in DIGIT_SETS.items():
        px = round(w * (TIME_MIP if mip else frac))
        font = load_font(FLEX, px, axes)
        boxes = {d: font.getbbox(d, anchor="ls") for d in DIGITS}
        top = min(b[1] for b in boxes.values())
        bottom = max(b[3] for b in boxes.values())
        pad = max(0, -min(b[0] for b in boxes.values()))
        advs = []
        for d in DIGITS:
            adv = round(font.getlength(d))
            advs.append(adv)
            width = pad + max(adv, boxes[d][2])
            cov = Image.new("L", (width, bottom - top), 0)
            ImageDraw.Draw(cov).text((pad, -top), d, font=font, fill=255, anchor="ls")
            if mip:
                # Two palette greys, pre-blended onto black; no alpha blending.
                lv = cov.point(lambda a: round(a / 85) * 85)
                img = Image.merge("RGBA", (lv, lv, lv, lv.point(lambda a: 255 if a else 0)))
            else:
                # Pre-blended onto black too: the compiler dithers soft alpha
                # into a pixel pattern, but keeps opaque greys as they are.
                ch = [cov.point(lambda a, c=c: round(a * c / 255)) for c in color]
                img = Image.merge("RGBA", ch + [cov.point(lambda a: 255 if a else 0)])
            name = f"{prefix}{d}"
            img.save(out / f"{name.lower()}.png")
            extra = ' dithering="none"'
            entries.append(f'        <bitmap id="{name}" filename="{name.lower()}.png"{extra} />')
        metrics[prefix] = {"top": top, "pad": pad, "adv": advs}
    (out / "digits.json").write_text(json.dumps(metrics) + "\n")
    (out / "digits.xml").write_text(
        "<resources>\n    <drawables>\n" + "\n".join(entries) + "\n    </drawables>\n"
        '    <jsonData id="DigitTops" filename="digits.json" />\n</resources>\n')
    return metrics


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
                make_pixel_font(fonts / fid)
                entries.append(f'    <font id="Num" filename="num.fnt" antialias="false" />')
                continue
            if fid == "date" and w in MIP:
                axes, frac = DATE_MIP_AXES, DATE_MIP
            px = round(w * frac)
            mono = w in MIP and fid in MONO_MIP
            subprocess.run([sys.executable, str(maker), str(ttf), str(px), chars, str(fonts / fid),
                            axes, f"{w * track:.2f}"] + (["mono"] if mono else []), check=True)
            aa = "false" if mono else "true"
            entries.append(f'    <font id="{fid.capitalize()}" filename="{fid}.fnt" antialias="{aa}" />')
        (fonts / "fonts.xml").write_text("<fonts>\n" + "\n".join(entries) + "\n</fonts>\n")
        make_digits(w, base / "digits")
        make_icon(icon, draw / "launcher_icon.png")
        (draw / "drawables.xml").write_text(
            '<drawables>\n    <bitmap id="LauncherIcon" filename="launcher_icon.png" />\n</drawables>\n')


if __name__ == "__main__":
    main()
