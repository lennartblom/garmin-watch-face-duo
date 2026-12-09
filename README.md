# Duo

A digital Garmin watch face: plain time, plus a compact status glyph in the
style of the iPhone battery indicator.

- **Arc** (open at the bottom): battery. Turns red below 20 %, and the
  percentage then sits in a gap at the top. Green while charging.
- **Four dots** in the bottom gap, on the same circle: goal progress in
  quarters (steps, floors or weekly intensity minutes).
- **Centre**: phone connection icon (grey when disconnected), heart rate or empty.

Runs on MIP (fenix 8 Solar, fenix 9 Pro Solar, Enduro 3/4) and AMOLED
(fenix 8 / 8 Pro / 9 / 9 Pro). On AMOLED, always-on switches to a thin grey
layout that moves a few pixels every minute (about 5 % of pixels lit).

## Build

```bash
./tools/build.sh           # bin/Duo-mip.prg (fenix8solar47mm), bin/Duo-amoled.prg (fenix843mm)
./tools/build.sh --store   # plus bin/Duo.iq for all devices
```

Signs with `../garmin-watchface/developer_key.der` unless `KEY` is set.

## Fonts and icons

Per-resolution bitmap fonts (Roboto, Apache 2.0) and launcher icons are
generated into `resources-round-<W>x<W>/`:

```bash
python tools/make_assets.py   # needs Pillow
```

Change `FACE_*` in that script to try another typeface.

## Settings

Set in the Connect IQ app: **Centre** (phone / heart rate / empty) and
**Dots** (steps / floors / intensity minutes).
