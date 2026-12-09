# Duo

A digital Garmin watch face: big, tall time, a small date above it and a
compact status glyph below, in the style of the iPhone battery indicator.

- **Arc** (open at the bottom): steps towards the daily goal.
- **Four dots** in the bottom gap, on the same circle: battery, one dot per
  25 %. Red below 20 %, green while charging.
- **Stairs** in the middle: floors climbed, one block per 20 % of the goal.
- **Side labels** (Hairline's battery-days type, Roboto Condensed in grey):
  battery days left of the glyph, percent of the step goal right of it
  (not capped, so it can read 112%).
- **Top gap**: opens for one number, the battery percentage (red) when low,
  otherwise the floors factor (`2×`, `3×`) once the goal is reached twice.

Runs on MIP (fenix 8 Solar, fenix 9 Pro Solar, Enduro 3/4) and AMOLED
(fenix 8 / 8 Pro / 9 / 9 Pro). On AMOLED, always-on switches to a thin grey
layout without the date that moves a few pixels every minute.

## Build

```bash
./tools/build.sh           # bin/Duo-mip.prg (fenix8solar47mm), bin/Duo-amoled.prg (fenix843mm)
./tools/build.sh --store   # plus bin/Duo.iq for all devices
```

Signs with `../garmin-watchface/developer_key.der` unless `KEY` is set.
Debug builds (without `-r`) show fixed demo values (74 % steps, 2.3× floors,
68 % battery, 5 battery days) for screenshots.

## Type

The numerals are Roboto Flex (OFL, `tools/fonts/`) at width 25 and maximum
figure height: tall and narrow by design, not stretched. The date uses the
same family at normal width. Bitmap fonts and launcher icons per resolution
are generated into `resources-round-<W>x<W>/`:

```bash
python tools/make_assets.py   # needs Pillow
```

Axis values and sizes are at the top of that script.
