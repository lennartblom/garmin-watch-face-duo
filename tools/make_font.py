"""Render a TTF into a BMFont (.fnt text + .png atlas) for Connect IQ.

Usage: python make_font.py <font.ttf> <px size> <chars> <out basename> [weight name]
The optional weight name picks a named instance of a variable font (e.g. Regular).
Glyphs are white on transparent; Connect IQ tints them with the draw colour.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ttf, size, chars, out = sys.argv[1], int(sys.argv[2]), sys.argv[3], Path(sys.argv[4])
font = ImageFont.truetype(ttf, size)
if len(sys.argv) > 5:
    font.set_variation_by_name(sys.argv[5])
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
img.save(out.with_suffix(".png"))

lines = [
    f'info face="{Path(ttf).stem}" size={size} bold=0 italic=0 charset="" unicode=1 '
    f'stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=0,0',
    f"common lineHeight={ascent + descent} base={ascent} scaleW={width} scaleH={height} pages=1 packed=0",
    f'page id=0 file="{out.with_suffix(".png").name}"',
    f"chars count={len(places)}",
]
for ch, gx, gy, w, h, l, t in places:
    adv = round(font.getlength(ch))
    if ch == " ":
        w = h = 0
    lines.append(
        f"char id={ord(ch)} x={gx} y={gy} width={w} height={h} "
        f"xoffset={l} yoffset={t} xadvance={adv} page=0 chnl=15"
    )
out.with_suffix(".fnt").write_text("\n".join(lines) + "\n")
print(out, len(places), "glyphs", f"{width}x{height}")
