"""Render a TTF into a BMFont (.fnt text + .png atlas) for Connect IQ.

Usage: python make_font.py <font.ttf> <px size> <chars> <out basename> [variation]
The optional variation is either a named instance of a variable font
(e.g. Regular) or axis values like "wdth=25,wght=420,YTFI=788,opsz=144",
or "-" for none. An optional sixth argument adds tracking (px between letters);
a seventh, "mono", renders crisp 1-bit glyphs for MIP: smooth glyphs cut at
half coverage, so edges follow the true outline as an even pixel staircase
(MIP can't show the grey edge pixels and rounds them unevenly).
Glyphs are white on transparent; Connect IQ tints them with the draw colour.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ttf, size, chars, out = sys.argv[1], int(sys.argv[2]), sys.argv[3], Path(sys.argv[4])
font = ImageFont.truetype(ttf, size)
AXIS_TAGS = {
    "opsz": b"Optical Size", "wght": b"Weight", "GRAD": b"Grade", "wdth": b"Width",
    "slnt": b"Slant", "XOPQ": b"Parametric Thick Stroke", "YOPQ": b"Parametric Thin Stroke",
    "XTRA": b"Parametric Counter Width", "YTUC": b"Parametric Uppercase Height",
    "YTLC": b"Parametric Lowercase Height", "YTAS": b"Parametric Ascender Height",
    "YTDE": b"Parametric Descender Depth", "YTFI": b"Parametric Figure Height",
}
tracking = float(sys.argv[6]) if len(sys.argv) > 6 else 0.0
mono = len(sys.argv) > 7 and sys.argv[7] == "mono"
if len(sys.argv) > 5 and sys.argv[5] != "-":
    var = sys.argv[5]
    if "=" in var:
        wanted = dict(kv.split("=") for kv in var.split(","))
        axes = font.get_variation_axes()
        values = [a["default"] for a in axes]
        for tag, v in wanted.items():
            name = AXIS_TAGS[tag]
            idx = next(i for i, a in enumerate(axes) if a["name"].lower() == name.lower())
            values[idx] = float(v)
        font.set_variation_by_axes(values)
    else:
        font.set_variation_by_name(var)
ascent, descent = font.getmetrics()
chars = sorted(set(chars), key=ord)

pad, width = 2, 512
x = y = pad
row_h = 0
places = []
for ch in chars:
    l, t, r, b = font.getbbox(ch, anchor="la")
    w, h = max(r - l, 1), max(b - t, 1)
    if x + w + pad > width:
        x, y, row_h = pad, y + row_h + pad, 0
    places.append((ch, x, y, w, h, l, t))
    x += w + pad
    row_h = max(row_h, h)
height = y + row_h + pad

img = Image.new("RGBA", (width, height), (255, 255, 255, 0))
draw = ImageDraw.Draw(img)
for ch, gx, gy, w, h, l, t in places:
    draw.text((gx - l, gy - t), ch, font=font, fill=(255, 255, 255, 255), anchor="la")
if mono:
    alpha = img.getchannel("A").point(lambda a: 255 if a >= 128 else 0)
    img.putalpha(alpha)
img.save(out.with_suffix(".png"))

lines = [
    f'info face="{Path(ttf).stem}" size={size} bold=0 italic=0 charset="" unicode=1 '
    f'stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=0,0',
    f"common lineHeight={ascent + descent} base={ascent} scaleW={width} scaleH={height} pages=1 packed=0",
    f'page id=0 file="{out.with_suffix(".png").name}"',
    f"chars count={len(places)}",
]
for ch, gx, gy, w, h, l, t in places:
    adv = round(font.getlength(ch) + tracking)
    if ch == " ":
        w = h = 0
    lines.append(
        f"char id={ord(ch)} x={gx} y={gy} width={w} height={h} "
        f"xoffset={l} yoffset={t} xadvance={adv} page=0 chnl=15"
    )
out.with_suffix(".fnt").write_text("\n".join(lines) + "\n")
print(out, len(places), "glyphs", f"{width}x{height}")
