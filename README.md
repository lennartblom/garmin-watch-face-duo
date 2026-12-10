# Duo

A digital Garmin watch face. Hours and minutes are as large as the round
screen allows and bleed off its edge; there is no colon. In the gap between
them sits a compact status glyph in the style of the iPhone battery
indicator, and a small rounded date runs along the top.

- **Arc** (open at the bottom): steps towards the daily goal, labelled by a
  small footprints icon in a gap at the top.
- **Four dots** in the bottom gap, on the same circle: battery in eight
  steps (each dot off, grey or white, 12.5 % per step). Red below 20 %,
  green while charging.
- **Stairs** in the middle: floors climbed, one block per 20 % of the goal.
  Past the goal all blocks stay lit and the next lap starts over from the
  left in a quieter colour (grey, or off-white on the green of the *Green
  goals* style). From twice the goal on, the factor (`2×`, `3×`) sits in
  black inside the lit stairs.
- **Battery days** (`6d`) under the glyph, in Hairline's battery-days type
  (Roboto Condensed, grey); red when the battery is low.

**Press and hold** on the glyph to open Garmin's own view: the stairs open
floors, the upper half of the ring steps, the dots and battery days the
battery. Watch faces only get press-and-hold, not a plain tap; the zones are
as wide as the gap between hours and minutes.

**Styles** in the watch's own watch face editor (fenix 8 and newer, API 5.1):
*Clean* (default) and *Green goals*, which turns the steps arc and the stairs
green once their goal is reached, in Garmin's own "done" green (#6EC64F
on AMOLED, #00AA00 on MIP, as in the fenix system icons). The footprints and the floors factor stay
as they are.

Runs on MIP (fenix 8 Solar, fenix 9 Pro Solar, Enduro 3/4) and AMOLED
(fenix 8 / 8 Pro / 9 / 9 Pro). MIP draws the glyph larger and the digits a
little smaller, so the outer digits stay readable. On AMOLED, always-on keeps
the big split time in the thinnest weight and grey (about 4 % of pixels lit),
drops the date and battery days, and moves a few pixels every minute.

## Screenshots

Simulator captures of the demo scenes (`tools/demo_build.sh <device> <scene>`).

| | Everyday | Low battery | Goals crushed | Green goals style | Always-on |
|---|---|---|---|---|---|
| **AMOLED** (fenix 8 43mm) | ![](docs/screenshots/amoled-everyday.jpg) | ![](docs/screenshots/amoled-low-battery.jpg) | ![](docs/screenshots/amoled-goals.jpg) | ![](docs/screenshots/amoled-green-goals.jpg) | ![](docs/screenshots/amoled-always-on.jpg) |
| **MIP** (fenix 8 Solar 47mm) | ![](docs/screenshots/mip-everyday.jpg) | ![](docs/screenshots/mip-low-battery.jpg) | ![](docs/screenshots/mip-goals.jpg) | ![](docs/screenshots/mip-green-goals.jpg) | – |

- Everyday: 68 % battery (6 days), 74 % of the step goal, floors goal 2.3×.
- Low battery: 14 % (1 day), 38 % steps, 60 % of the floors goal.
- Goals crushed: 91 % (9 days), step goal reached, floors goal 3.2×.
- Green goals style: the same scene with the *Green goals* style
  (`tools/demo_build.sh <device> 2 <out.prg> goals`).

## Layout

| Path | What |
|---|---|
| `source/` | The watch face: `FaceView.mc` draws everything, `FaceDelegate.mc` handles press-and-hold and the editor, `FaceApp.mc` wires them up |
| `resources/`, `resources-deu/` | Strings (English, German) and the styles for the watch face editor |
| `generated/` | Bitmap fonts and launcher icons per screen size, made by `tools/make_assets.py`; don't edit by hand |
| `tools/` | Build scripts, font and icon generators, source fonts with licences |
| `docs/screenshots/` | Simulator captures for this README |
| `bin/` | Build output, not in git |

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
figure height: tall and narrow by design, not stretched. The date is
Inter (OFL), the closest open match to Apple's SF Pro, with its open 6 and
9 as defaults (`tools/open_digits.py`, needs fonttools) and a touch lighter
on MIP, so 9 never reads as 8 on the coarse pixels. The battery days use
Garmin's Roboto Condensed system font, as on Hairline. The big
numerals are one bitmap per digit, not a font: Connect IQ imports custom
fonts as 1-bit, which left them with stepped edges. The bitmaps keep a
smooth edge, blended onto the black background in advance (every grey on
AMOLED, the two greys of the MIP palette there). The date is drawn the same way, one bitmap per letter, a
little heavier than the font it replaces. The floors factor (`2×`)
is Garmin's Roboto Condensed Bold on AMOLED and a hand-drawn 5 × 7 pixel
font on MIP, where any outline font that small turns blotchy. Digits,
bitmap fonts and launcher icons per resolution are generated into
`generated/round-<W>x<W>/`:

```bash
python tools/make_assets.py   # needs Pillow
```

Axis values and sizes are at the top of that script.
