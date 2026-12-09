"""Make tools/fonts/InterDate.ttf: Inter with its open 6 and 9 (cv03, cv04)
as the default glyphs. Small bitmap sizes, MIP especially, close the
counters of the standard 6 and 9 so 9 reads as 8.

Usage: python tools/open_digits.py   # needs fonttools
"""
from pathlib import Path

from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent
font = TTFont(ROOT / "tools/fonts/Inter.ttf")
for table in font["cmap"].tables:
    if table.isUnicode():
        table.cmap[ord("6")] = "six.ss01"
        table.cmap[ord("9")] = "nine.ss01"
font.save(ROOT / "tools/fonts/InterDate.ttf")
print("tools/fonts/InterDate.ttf")
