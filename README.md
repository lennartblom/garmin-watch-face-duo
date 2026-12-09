# Duo

A digital Garmin watch face: big, tall time, a small date above it and a
compact status glyph below, in the style of the iPhone battery indicator.

- **Arc** (open at the bottom): steps towards the daily goal, labelled by a
  small footprints icon in a gap at the top.
- **Four dots** in the bottom gap, on the same circle: battery in eight
  steps (each dot off, grey or white, 12.5 % per step). Red below 20 %,
  green while charging.
- **Stairs** in the middle: floors climbed, one block per 20 % of the goal.
  From twice the goal on, the factor (`2×`, `3×`) sits in black inside the
  lit stairs.
- **Battery days** (`6d`) under the dots, in Hairline's battery-days type
  (Roboto Condensed, grey); red when the battery is low.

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
68 % battery, 6 battery days) for screenshots.

## Type

The numerals are Roboto Flex (OFL, `tools/fonts/`) at width 25 and maximum
figure height: tall and narrow by design, not stretched. The date and the
battery days use Garmin's Roboto Condensed system font, as on Hairline. Bitmap fonts and launcher icons per resolution
are generated into `resources-round-<W>x<W>/`:

```bash
python tools/make_assets.py   # needs Pillow
```

Axis values and sizes are at the top of that script.
