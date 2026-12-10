import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Hours and minutes as large as the round screen allows, bleeding off its
// edge, with no colon: a compact status glyph sits in the gap between them,
// in the style of the iPhone battery / signal indicator. A small rounded
// date runs along the top.
//   arc (open at the bottom)  steps towards the daily goal, labelled by a
//                             small footprints icon in a gap at the top
//   four dots in the gap      battery in eight steps: each dot is off, grey
//                             (half) or white (full), so 12.5 % per step
//   stairs in the middle      floors climbed, one block per 20 % of the goal,
//                             with a black "2×", "3×" inside once the goal is
//                             reached twice
//   "6d" under the dots       battery days
//
// All geometry is in units of a 280 px sketch and scaled to the screen,
// so one code path serves MIP (260/280 px) and AMOLED (416/454/466 px).
class FaceView extends WatchUi.WatchFace {

    const REF = 280.0;

    // Layout on the 280 px sketch.
    const DATE_Y = 27.0;        // vertical centre of the date line
    const TIME_BASE = 265.0;
    const TIME_BASE_MIP = 258.0; // MIP digits are a little smaller
    const GLYPH_Y = 144.0;      // glyph centre; the battery days hang below
    const GAP_PAD = 2.5;        // air between the glyph and the digits
    const GLYPH_R = 22.0;       // AMOLED: small detail, plenty of pixels
    const GLYPH_R_MIP = 27.0;   // MIP: fewer, bigger pixels, so a bit larger

    // Glyph angles in clock degrees (0 = 12 o'clock, clockwise). The arc
    // runs from about 8 over 12 to 4 o'clock; the dots continue the circle
    // through the bottom gap at the same spacing.
    const ARC_START = 238.0;
    const ARC_END = 482.0;
    const ICON_GAP = 31.0;      // half-width of the top gap for the steps icon
    const MIP_DISC = 1.5;       // MIP arc: radius of the stamped discs
    const DOT_FIRST = 214.8;
    const DOT_STEP = 23.2;
    const LOW_LEVEL = 20;       // percent

    // Colours. AMOLED gets the Apple dark-mode values, MIP the nearest
    // entries of its 64-colour palette so nothing dithers.
    private var _fg as Number = 0xFFFFFF;
    private var _half as Number = 0xAAAAAA;
    private var _date as Number = 0xFFFFFF;
    private var _track as Number = 0x555555;
    // Garmin's own warning red: #FF0000 on the MIP fenix, #E23F3F on AMOLED
    // (the destructive and reject icons in the device files).
    private var _red as Number = 0xFF0000;
    private var _redHalf as Number = 0xAA0000;
    // Garmin's own "done" green: #00AA00 on the MIP fenix, #6EC64F on AMOLED
    // (the completion and positive icons in the device files).
    private var _green as Number = 0x00AA00;
    private var _greenHalf as Number = 0x005500;
    private var _greenDim as Number = 0x005500;   // always-on
    // Second and further laps of the floors stairs past the goal.
    private var _lap as Number = 0xAAAAAA;
    private var _lapOnGreen as Number = 0xFFFFFF;
    private var _side as Number = 0xAAAAAA;

    // Debug builds (without -r) show fixed demo values for screenshots.
    // DEMO_SCENE picks the set: 0 everyday, 1 low battery, 2 goals crushed.
    // tools/screenshots.sh rewrites it per capture.
    (:debug) const DEMO = true;
    (:release) const DEMO = false;
    const DEMO_SCENE = 0;
    const DEMO_GOALS = false;   // demo builds: force the green goals setting on
    //                       battery, days, steps, floors
    // [battery %, battery days, steps, floors, intensity minutes x goal,
    //  recovery hours, notifications, phone connected, training status (TS_*)]
    const DEMO_VALUES = [[68, 6, 0.74, 2.3, 0.57, 18, 3, 1, 2], [14, 1, 0.38, 0.6, 0.13, 52, 0, 0, 8],
                         [91, 9, 1.0, 3.2, 1.4, 0, 12, 1, 1]];
    // Demo builds: what the two data fields show (Complications types:
    // 5 intensity minutes, 21 recovery time, 17 notifications, 26 training status).
    const DEMO_SLOTS = [5, 21];
    const INTENSITY_GOAL_DEMO = 150;

    // Small rings in the column between hours and minutes (280 px sketch):
    // intensity minutes above the glyph, recovery time below it.
    const MINI_UP_Y = 77.0;
    const MINI_DOWN_Y = 212.0;
    const BT_Y = 268.0;         // the small Bluetooth sign
    const MINI_R = 0.54;        // fraction of the glyph radius
    const RECOVERY_MAX = 96.0;  // hours: Garmin's longest recovery time

    // Training status, read from the device's own (localised) word.
    enum { TS_NONE, TS_PEAKING, TS_PRODUCTIVE, TS_MAINTAINING, TS_RECOVERY,
           TS_UNPRODUCTIVE, TS_DETRAINING, TS_OVERREACHING, TS_STRAINED }
    // Words to look for, English and German, in this order (the "un-"
    // ones before the plain ones).
    const TS_WORDS = [["unprodu", TS_UNPRODUCTIVE], ["peak", TS_PEAKING], ["höchst", TS_PEAKING],
                      ["produ", TS_PRODUCTIVE], ["maint", TS_MAINTAINING], ["erhalt", TS_MAINTAINING],
                      ["recover", TS_RECOVERY], ["erhol", TS_RECOVERY], ["detrain", TS_DETRAINING],
                      ["abbau", TS_DETRAINING], ["overreach", TS_OVERREACHING], ["überl", TS_OVERREACHING],
                      ["überb", TS_OVERREACHING], ["strain", TS_STRAINED], ["belast", TS_STRAINED],
                      ["anstreng", TS_STRAINED]];

    private var _oled as Boolean = false;
    private var _glyphR as Float = GLYPH_R_MIP;
    private var _sleeping as Boolean = false;
    // Style "Green goals" (watch face editor on the watch): steps arc and
    // stairs turn green once their goal is reached.
    private var _goalColors as Boolean = false;
    // Styles "... · centre only": no data fields, just the glyph.
    private var _centreOnly as Boolean = false;
    // The two data fields of the watch face editor: 1 above the glyph,
    // 2 below it. Each shows intensity minutes, recovery time or
    // notifications.
    private var _slotUp as Number = Complications.COMPLICATION_TYPE_INTENSITY_MINUTES;
    private var _slotDown as Number = Complications.COMPLICATION_TYPE_RECOVERY_TIME;
    private var _icons as Dictionary = {};
    private var _width as Number = 280;

    // The big time digits are bitmaps (see tools/make_assets.py): T for the
    // active face, A for always-on. Per set: image top above the baseline,
    // left padding and the advance of each digit.
    private var _digitMetrics as Dictionary?;
    // Only the bitmaps of the digits on screen stay loaded.
    private var _digitCache as Dictionary = {};
    // The date, also one bitmap per character (source/DateGlyphs.mc).
    private var _dateMetrics as Dictionary?;
    private var _dateCache as Dictionary = {};
    private var _fDate as FontResource?;
    // Floors factor: a hand-drawn pixel font on MIP, Garmin's smoothed
    // Roboto Condensed Bold on AMOLED (the bitmap font as fallback).
    private var _fNum as FontType?;
    // Battery days: Garmin's Roboto Condensed, same size, grey and tracking
    // as the battery days on Hairline.
    private var _fSide as FontType?;
    private var _dateFmt as String = "$1$, $3$ $2$";

    function initialize() {
        WatchFace.initialize();
        var ds = System.getDeviceSettings();
        _oled = (ds has :requiresBurnInProtection) && ds.requiresBurnInProtection;
        if (_oled) {
            _glyphR = GLYPH_R;
            _fg = 0xF2F2F7;
            _half = 0x8E8E93;
            _date = 0xEBEBF0;
            _track = 0x3A3A3C;
            _red = 0xE23F3F;
            _redHalf = 0x7A2222;
            _green = 0x6EC64F;
            _greenHalf = 0x3A6A2A;
            _greenDim = 0x3C6C2B;
            _lap = 0x8E8E93;
            _lapOnGreen = 0xE5E5EA;
            _side = 0x98989D;
        }
        loadSettings(null);
    }

    // Reads the style of the given configuration, or of the active one.
    function loadSettings(id as WatchFaceConfig.Id?) as Void {
        var style = null;
        if (Application has :WatchFaceConfig) {
            var settings = WatchFaceConfig.getSettings(id);
            if (settings != null) {
                style = settings.styleId;
                var refs = settings.complicationSettings;
                if (refs != null) {
                    for (var i = 0; i < refs.size(); i++) {
                        var cid = refs[i].complicationId;
                        var type = cid != null ? cid.getType() : null;
                        if (type == null) {
                            continue;
                        }
                        if (refs[i].uniqueIdentifier == 1) {
                            _slotUp = type as Number;
                        } else if (refs[i].uniqueIdentifier == 2) {
                            _slotDown = type as Number;
                        }
                    }
                }
            }
        }
        // Styles: 0 Clean, 1 Green goals, 2 and 3 the same with the centre only.
        _goalColors = (style == 1) || (style == 3) || (DEMO && DEMO_GOALS);
        _centreOnly = (style == 2) || (style == 3);
        if (DEMO) {
            _slotUp = DEMO_SLOTS[0];
            _slotDown = DEMO_SLOTS[1];
        }
    }

    // The colour of a lit part: green once its goal is reached, if the
    // setting asks for it.
    private function litColor(reached as Boolean, normal as Number, green as Number) as Number {
        return (_goalColors && reached) ? green : normal;
    }

    function onLayout(dc as Dc) as Void {
        _width = dc.getWidth();
        _digitMetrics = WatchUi.loadResource(Rez.JsonData.DigitTops) as Dictionary;
        _dateMetrics = WatchUi.loadResource(Rez.JsonData.DateGlyphs) as Dictionary;
        _fDate = WatchUi.loadResource(Rez.Fonts.Date) as FontResource;
        _fNum = WatchUi.loadResource(Rez.Fonts.Num) as FontResource;
        _dateFmt = WatchUi.loadResource(Rez.Strings.DateFmt) as String;

        _fSide = _fDate;
        if (Graphics has :getVectorFont) {
            var hk = dc.getWidth() / 2.0 / 130.0;
            var f = Graphics.getVectorFont({ :face => ["RobotoCondensedRegular"], :size => (12 * hk).toNumber() });
            if (f != null) {
                _fSide = f;
            }
            if (_oled) {
                var n = Graphics.getVectorFont({ :face => ["RobotoCondensedBold"], :size => (11 * hk).toNumber() });
                if (n != null) {
                    _fNum = n;
                }
            }
        }
    }

    function onEnterSleep() as Void {
        _sleeping = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _sleeping = false;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var k = dc.getWidth() / REF;
        var cx = dc.getWidth() / 2.0;
        if (_oled && _sleeping) {
            drawAlwaysOn(dc, cx, k);
            return;
        }
        var gy = GLYPH_Y * k;
        var r = _glyphR * k;
        drawDate(dc, cx, DATE_Y * k, _date);
        drawTime(dc, cx, (_oled ? TIME_BASE : TIME_BASE_MIP) * k, halfGap(r, k), "T");
        drawGlyph(dc, cx, gy, r);
        drawBatteryDays(dc, cx, gy + r + 13 * k);

        if (!_centreOnly) {
            drawSlot(dc, cx, MINI_UP_Y * k, r * MINI_R, k, _slotUp, true);
            drawSlot(dc, cx, MINI_DOWN_Y * k, r * MINI_R, k, _slotDown, false);
        }
        // Bluetooth, small at the bottom (not in the Clean styles): white with
        // the phone connected, a barely visible grey while it is away, nothing
        // when Bluetooth is off.
        var bt = _goalColors ? btState() : System.CONNECTION_STATE_NOT_INITIALIZED;
        if (bt != System.CONNECTION_STATE_NOT_INITIALIZED) {
            drawIcon(dc, cx, BT_Y * k,
                     bt == System.CONNECTION_STATE_CONNECTED ? Rez.Drawables.IconBt : Rez.Drawables.IconBtdim);
        }
    }

    // A data field: a small ring with the value inside and its icon above
    // (upper field) or below (lower field).
    // One data field: a ring for fields with a goal (intensity minutes,
    // recovery time counting down, training status in its colour),
    // otherwise just the value; the icon on the outer side.
    private function drawSlot(dc as Dc, cx as Float, cy as Float, rr as Float, k as Float,
                              type as Number, up as Boolean) as Void {
        var icon = null;
        var txt = null;
        var sign = null;
        var half = 0.0;     // half the height of what sits at (cx, cy)
        if (type == Complications.COMPLICATION_TYPE_INTENSITY_MINUTES) {
            // This week's minutes, the ring towards the weekly goal.
            var frac = intensityProgress();
            drawMiniRing(dc, cx, cy, rr, frac, litColor(frac >= 1.0, _fg, _green),
                         intensityMinutes().toString());
            icon = Rez.Drawables.IconBolt;
            half = rr * 1.12;
        } else if (type == Complications.COMPLICATION_TYPE_RECOVERY_TIME) {
            // The goal backwards: the ring is the time still to wait (of
            // Garmin's longest, 96 h) and empties; recovered, it closes green
            // with the green goals.
            var rec = recoveryHours();
            var frac = rec / RECOVERY_MAX;
            var color = _fg;
            if (rec <= 0 && _goalColors) {
                frac = 1.0;
                color = _green;
            }
            drawMiniRing(dc, cx, cy, rr, frac, color, rec.toString() + "h");
            icon = Rez.Drawables.IconRecovery;
            half = rr * 1.12;
        } else if (type == Complications.COMPLICATION_TYPE_NOTIFICATION_COUNT) {
            txt = notificationCount().toString();
            icon = Rez.Drawables.IconMessage;
        } else if (type == Complications.COMPLICATION_TYPE_TRAINING_STATUS) {
            // A closed ring in Garmin's status colour, a sign inside.
            var ts = trainingStatus();
            sign = statusSign(ts);
            drawMiniRing(dc, cx, cy, rr, ts != TS_NONE ? 1.0 : 0.0, statusColor(ts), "");
            icon = Rez.Drawables.IconTrainst;
            half = rr * 1.12;
        } else {
            return;
        }
        if (txt != null && _fNum != null) {
            dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy, _fNum as FontType, txt,
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            half = Graphics.getFontAscent(_fNum as FontType) / 2.0;
        } else if (type == Complications.COMPLICATION_TYPE_TRAINING_STATUS) {
            if (sign != null) {
                drawIcon(dc, cx, cy, sign);
            } else {
                // No status yet: a short grey dash.
                var w = Math.round(6 * k).toNumber();
                var h = Math.round(2 * k).toNumber();
                dc.setColor(_half, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(Math.round(cx - w / 2.0).toNumber(), Math.round(cy - h / 2.0).toNumber(), w, h);
            }
        }
        var bmp = iconBitmap(icon);
        var off = half + 4 * k + bmp.getHeight() / 2.0;
        drawIcon(dc, cx, up ? cy - off : cy + off, icon);
    }

    private function iconBitmap(id as ResourceId) as BitmapResource {
        var bmp = _icons[id];
        if (bmp == null) {
            bmp = WatchUi.loadResource(id);
            _icons[id] = bmp;
        }
        return bmp as BitmapResource;
    }

    // Centred on (cx, cy), on whole pixels.
    private function drawIcon(dc as Dc, cx as Float, cy as Float, id as ResourceId) as Void {
        var bmp = iconBitmap(id);
        dc.drawBitmap(Math.round(cx - bmp.getWidth() / 2.0).toNumber(),
                      Math.round(cy - bmp.getHeight() / 2.0).toNumber(), bmp);
    }

    // A small ring: track, progress clockwise from 12 o'clock, value inside.
    private function drawMiniRing(dc as Dc, cx as Float, cy as Float, rr as Float, frac as Float,
                                  color as Number, txt as String) as Void {
        var sw = rr * 0.24;
        arc(dc, cx, cy, rr, sw, 0.0, 360.0, _track);
        var f = frac > 1 ? 1.0 : (frac < 0 ? 0.0 : frac);
        if (f > 0) {
            arc(dc, cx, cy, rr, sw, 0.0, 360.0 * f, color);
        }
        if (_fNum != null) {
            dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy, _fNum as FontType, txt,
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // ---- touch ---------------------------------------------------------------

    // What a press at (x, y) points at: the stairs open floors, the upper
    // half of the ring steps, the lower half (dots and battery days) the
    // battery. The zones are a little larger than the drawing, as wide as
    // the gap between hours and minutes, so a fingertip can hit them.
    function complicationAt(x as Number, y as Number) as Complications.Type? {
        var k = _width / REF;
        var r = _glyphR * k;
        var dx = x - _width / 2.0;
        var dy = y - GLYPH_Y * k;
        if (!_centreOnly && dx.abs() <= halfGap(r, k)) {
            var reach = r * MINI_R + 8 * k;
            if ((y - MINI_UP_Y * k).abs() < reach) {
                return _slotUp as Complications.Type;
            }
            if ((y - MINI_DOWN_Y * k).abs() < reach) {
                return _slotDown as Complications.Type;
            }
        }
        if (dx.abs() > halfGap(r, k) || dy < -1.7 * r || dy > r + 22 * k) {
            return null;
        }
        if (Math.sqrt(dx * dx + dy * dy) < 0.75 * r) {
            return Complications.COMPLICATION_TYPE_FLOORS_CLIMBED;
        }
        return dy < 0 ? Complications.COMPLICATION_TYPE_STEPS : Complications.COMPLICATION_TYPE_BATTERY;
    }

    // ---- AMOLED always-on ------------------------------------------------
    // Burn-in rules: few lit pixels (about 4 % here), nothing static. The
    // same big split time in the thinnest weight and grey, the glyph as
    // hairlines, the whole face wandering over a 3 x 3 grid once a minute.
    // No date, no icon, no battery days.
    private function drawAlwaysOn(dc as Dc, cx as Float, k as Float) as Void {
        var m = System.getClockTime().min;
        var dx = ((m % 3) - 1) * 5 * k;
        var dy = (((m / 3) % 3) - 1) * 5 * k;
        cx += dx;
        var gy = GLYPH_Y * k + dy;
        var r = _glyphR * k;
        drawTime(dc, cx, TIME_BASE * k + dy, halfGap(r, k), "A");

        var pen = (1.5 * k).toNumber();
        dc.setPenWidth(pen < 1 ? 1 : pen);

        dc.setColor(0x2C2C2E, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, gy, r, Graphics.ARC_CLOCKWISE, norm(90 - ARC_START), norm(90 - ARC_END));
        var span = (ARC_END - ARC_START) * stepProgress();
        if (span > 0.5) {
            dc.setColor(litColor(stepProgress() >= 1.0, 0x6E6E73, _greenDim), Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, gy, r, Graphics.ARC_CLOCKWISE, norm(90 - ARC_START), norm(90 - ARC_START - span));
        }
        var low = battery() < LOW_LEVEL;
        drawBatteryDots(dc, cx, gy, r, 1.6 * k,
            low ? 0x9A2B2B : 0x6E6E73, low ? 0x561818 : 0x48484A, 0x2C2C2E);
        drawStairs(dc, cx, gy, r, litColor(floorProgress() >= 1.0, 0x6E6E73, _greenDim), 0x2C2C2E, false);
    }

    // ---- elements ----------------------------------------------------------

    // "WED, DEC 9" / "MI, 9. DEZ" in Inter (tracking is in the font),
    // centred on y above the time.
    private function drawDate(dc as Dc, cx as Float, y as Float, color as Number) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var dow = stripDot(info.day_of_week as String).toUpper();
        var mon = stripDot(info.month as String).toUpper();
        var text = Lang.format(_dateFmt, [dow, info.day, mon]);
        var m = _dateMetrics;
        if (m == null || !drawGlyphText(dc, cx, y, text, m)) {
            drawSpaced(dc, _fDate, cx, y, text, 0, color);
        }
    }

    // Centred on (cx, y) like TEXT_JUSTIFY_VCENTER. False if a character
    // has no bitmap (a month name outside A-Z, ÄÖÜ), so the caller can fall
    // back to the font.
    private function drawGlyphText(dc as Dc, cx as Float, y as Float, text as String,
                                   m as Dictionary) as Boolean {
        var adv = m["adv"] as Dictionary;
        var chars = text.toCharArray();
        var total = 0.0;
        for (var i = 0; i < chars.size(); i++) {
            var a = adv[chars[i].toNumber().toString()];
            if (a == null) {
                return false;
            }
            total += (a as Numeric).toFloat();
        }
        var x = cx - total / 2;
        var top = Math.round(y + (m["mid"] as Numeric) + (m["top"] as Number)).toNumber();
        var pad = m["pad"] as Number;
        var needed = {};
        for (var i = 0; i < chars.size(); i++) {
            var code = chars[i].toNumber();
            var id = dateGlyph(code);
            if (id != null) {
                var bmp = _dateCache[code];
                if (bmp == null) {
                    bmp = WatchUi.loadResource(id);
                }
                needed[code] = bmp;
                dc.drawBitmap(Math.round(x).toNumber() - pad, top, bmp as BitmapResource);
            }
            x += (adv[code.toString()] as Numeric).toFloat();
        }
        _dateCache = needed;
        return true;
    }

    // Half the gap between hours and minutes: the glyph's outer edge (arc
    // stroke and dots reach about 1.1 r) plus some air.
    private function halfGap(r as Float, k as Float) as Float {
        return r * 1.1 + GAP_PAD * k;
    }

    // Hours ending half a gap left of the centre, minutes starting half a
    // gap right of it; no colon.
    private function drawTime(dc as Dc, cx as Float, baseline as Float, halfGap as Float,
                              set as String) as Void {
        var metrics = _digitMetrics;
        if (metrics == null) {
            return;
        }
        var m = metrics[set] as Dictionary;
        var h = hours();
        var min = System.getClockTime().min.format("%02d");
        var needed = {};
        var y = baseline + (m["top"] as Number);
        drawDigits(dc, cx - halfGap - digitsWidth(m, h), y, h, set, m, needed);
        drawDigits(dc, cx + halfGap, y, min, set, m, needed);
        _digitCache = needed;
    }

    private function digitsWidth(m as Dictionary, text as String) as Number {
        var adv = m["adv"] as Array<Number>;
        var w = 0;
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            w += adv[chars[i].toNumber() - 48];
        }
        return w;
    }

    private function drawDigits(dc as Dc, x as Float, y as Float, text as String, set as String,
                                m as Dictionary, needed as Dictionary) as Void {
        var adv = m["adv"] as Array<Number>;
        var pad = m["pad"] as Number;
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var d = chars[i].toNumber() - 48;
            var key = set + d;
            var bmp = _digitCache[key];
            if (bmp == null) {
                bmp = WatchUi.loadResource(digitRez(set, d));
            }
            needed[key] = bmp;
            dc.drawBitmap(x - pad, y, bmp as BitmapResource);
            x += adv[d];
        }
    }

    private function digitRez(set as String, d as Number) as ResourceId {
        var ids = set.equals("A")
            ? [Rez.Drawables.A0, Rez.Drawables.A1, Rez.Drawables.A2, Rez.Drawables.A3, Rez.Drawables.A4,
               Rez.Drawables.A5, Rez.Drawables.A6, Rez.Drawables.A7, Rez.Drawables.A8, Rez.Drawables.A9]
            : [Rez.Drawables.T0, Rez.Drawables.T1, Rez.Drawables.T2, Rez.Drawables.T3, Rez.Drawables.T4,
               Rez.Drawables.T5, Rez.Drawables.T6, Rez.Drawables.T7, Rez.Drawables.T8, Rez.Drawables.T9];
        return ids[d] as ResourceId;
    }

    private function hours() as String {
        var h = System.getClockTime().hour;
        if (System.getDeviceSettings().is24Hour) {
            return h.format("%02d");
        }
        h = h % 12;
        return (h == 0 ? 12 : h).toString();
    }

    // "6d", centred under the battery dots; red when the battery is low.
    private function drawBatteryDays(dc as Dc, cx as Float, y as Float) as Void {
        var days = batteryDays();
        if (days == null) {
            return;
        }
        drawSpaced(dc, _fSide, cx, y, days.toString() + "d", 1, battery() < LOW_LEVEL ? _red : _side);
    }

    // r is the arc's centre line.
    // The first `amount` degrees of the steps arc, across the icon gap.
    private function drawLap(dc as Dc, cx as Float, cy as Float, r as Float, sw as Float,
                             segs as Array, amount as Float, color as Number) as Void {
        for (var i = 0; i < segs.size() && amount > 0.3; i++) {
            var a0 = segs[i][0] as Float;
            var end = segs[i][1] as Float;
            var a1 = a0 + amount < end ? a0 + amount : end;
            amount -= a1 - a0;
            arc(dc, cx, cy, r, sw, a0, a1, color);
        }
    }

    private function drawGlyph(dc as Dc, cx as Float, cy as Float, r as Float) as Void {
        var sw = r * 0.14;

        // Steps arc, with a gap at the top for the footprints icon.
        var segs = [[ARC_START, 360 - ICON_GAP], [360 + ICON_GAP, ARC_END]];
        var total = 0.0;
        for (var i = 0; i < segs.size(); i++) {
            total += segs[i][1] - segs[i][0];
            arc(dc, cx, cy, r, sw, segs[i][0], segs[i][1], _track);
        }
        drawLap(dc, cx, cy, r, sw, segs, total * stepProgress(),
                litColor(stepProgress() >= 1.0, _fg, _green));
        drawStepsIcon(dc, cx, cy - r, r * 0.054, _fg);

        // Battery dots, a little heavier than the stroke.
        var low = battery() < LOW_LEVEL;
        var stats = System.getSystemStats();
        var charging = (stats has :charging) && stats.charging;
        var full = charging ? _green : (low ? _red : _fg);
        var half = charging ? _greenHalf : (low ? _redHalf : _half);
        drawBatteryDots(dc, cx, cy, r, sw * 0.68, full, half, _track);

        drawStairs(dc, cx, cy, r, litColor(floorProgress() >= 1.0, _fg, _green), _track, true);
    }

    // MIP footprint, one row per string: a 5 x 7 sole that narrows to the
    // heel, a 1 px gap, a 3 x 2 heel. Pixel by pixel, since ellipses only
    // 2-3 px across come out as lumps on MIP.
    const FOOT_MIP = [".XXX.", "XXXXX", "XXXXX", "XXXXX", "XXXXX", ".XXX.", ".XXX.", ".....", ".XXX.", ".XXX."];

    // Two footprints, centred on (cx, cy); s is the scale (1 unit = s px).
    private function drawStepsIcon(dc as Dc, cx as Float, cy as Float, s as Float, color as Number) as Void {
        if (!_oled) {
            // Left foot 3 px lower, right foot 6 px further right: 11 x 13.
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            var x0 = Math.round(cx - 5.5).toNumber();
            var y0 = Math.round(cy - 7.5).toNumber();
            drawPixels(dc, x0, y0 + 3, FOOT_MIP);
            drawPixels(dc, x0 + 6, y0, FOOT_MIP);
            return;
        }
        var x = cx - 4.9 * s;
        var y = cy + 0.2 * s;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillEllipse(x + 2.6 * s, y - 1.2 * s, 1.9 * s, 3.1 * s);
        dc.fillEllipse(x + 2.6 * s, y + 3.6 * s, 1.3 * s, 1.1 * s);
        dc.fillEllipse(x + 7.2 * s, y - 3.2 * s, 1.9 * s, 3.1 * s);
        dc.fillEllipse(x + 7.2 * s, y + 1.6 * s, 1.3 * s, 1.1 * s);
    }

    // Fills the "X" cells of a pixel pattern, one run per row segment.
    private function drawPixels(dc as Dc, x0 as Number, y0 as Number, rows as Array<String>) as Void {
        for (var y = 0; y < rows.size(); y++) {
            var chars = rows[y].toCharArray();
            var start = -1;
            for (var x = 0; x <= chars.size(); x++) {
                var on = x < chars.size() && chars[x] == 'X';
                if (on && start < 0) {
                    start = x;
                } else if (!on && start >= 0) {
                    dc.fillRectangle(x0 + start, y0 + y, x - start, 1);
                    start = -1;
                }
            }
        }
    }

    // Four dots, eight steps: a dot is grey for its first half, white when
    // full. At least one step shows while there is any charge left.
    private function drawBatteryDots(dc as Dc, cx as Float, cy as Float, r as Float, dotR as Float,
                                     full as Number, half as Number, off as Number) as Void {
        var b = battery();
        var steps = Math.round(b / 12.5).toNumber();
        if (steps == 0 && b > 0) {
            steps = 1;
        }
        for (var i = 0; i < 4; i++) {
            var pt = polar(cx, cy, r, DOT_FIRST - i * DOT_STEP);
            var c = steps >= 2 * i + 2 ? full : (steps == 2 * i + 1 ? half : off);
            dc.setColor(c, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(pt[0], pt[1], dotR);
        }
    }

    // A solid stair silhouette: five blocks rising to the right on a flat
    // floor, with no gaps, so it reads as stairs and not as signal bars.
    // Lit blocks show floors towards the goal (all lit from 1x on); from 2x
    // the factor is knocked out of the lit stairs in black.
    private function drawStairs(dc as Dc, cx as Float, cy as Float, r as Float,
                                onColor as Number, offColor as Number, showFactor as Boolean) as Void {
        var w = r * 1.16;
        var h = r * 0.90;
        var x0 = cx - w / 2;
        var floorY = Math.round(cy + h / 2 + r * 0.03).toNumber();

        // Below the goal one block lights per 20 %. Past it all blocks stay
        // lit and the next lap starts over from the left in a quieter colour
        // (grey on white, off-white on green), one block per 20 % again.
        var floors = floorProgress();
        var lit = floors >= 1 ? 5 : (floors * 5 + 0.0001).toNumber();
        var lap = (showFactor && floors >= 1)
            ? ((floors - Math.floor(floors)) * 5 + 0.0001).toNumber() : 0;
        var lapColor = litColor(true, _lap, _lapOnGreen);
        for (var i = 0; i < 5; i++) {
            // Whole pixels so neighbouring blocks meet without seams.
            var xa = Math.round(x0 + w * i / 5).toNumber();
            var xb = Math.round(x0 + w * (i + 1) / 5).toNumber();
            var top = Math.round(floorY - h * (i + 1) / 5).toNumber();
            dc.setColor(i < lap ? lapColor : (i < lit ? onColor : offColor), Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(xa, top, xb - xa, floorY - top);
        }

        var factor = floors.toNumber();
        if (showFactor && factor >= 2) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            drawBaseline(dc, x0 + w * 0.70, floorY - r * 0.09, _fNum, factor.toString() + "×");
        }
    }

    // ---- data ----------------------------------------------------------------

    private function battery() as Number {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][0];
        }
        var b = System.getSystemStats().battery.toNumber();
        return b < 0 ? 0 : (b > 100 ? 100 : b);
    }

    private function batteryDays() as Number? {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][1];
        }
        var stats = System.getSystemStats();
        if (!(stats has :batteryInDays) || stats.batteryInDays == null) {
            return null;
        }
        return stats.batteryInDays.toNumber();
    }

    // 0..1
    private function stepProgress() as Float {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][2];
        }
        var info = ActivityMonitor.getInfo();
        var goal = info.stepGoal;
        if (info.steps == null || goal == null || goal <= 0) {
            return 0.0;
        }
        var p = info.steps.toFloat() / goal;
        return p > 1 ? 1.0 : p;
    }

    // Multiple of the floors goal, unclamped (2.4 = goal reached 2.4 times).
    private function floorProgress() as Float {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][3];
        }
        var info = ActivityMonitor.getInfo();
        if (!(info has :floorsClimbed) || info.floorsClimbed == null
            || info.floorsClimbedGoal == null || info.floorsClimbedGoal <= 0) {
            return 0.0;
        }
        return info.floorsClimbed.toFloat() / info.floorsClimbedGoal;
    }

    // Weekly intensity minutes as a multiple of the weekly goal.
    private function intensityProgress() as Float {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][4];
        }
        var info = ActivityMonitor.getInfo();
        var goal = info.activeMinutesWeekGoal;
        if (info.activeMinutesWeek == null || goal == null || goal <= 0) {
            return 0.0;
        }
        return info.activeMinutesWeek.total.toFloat() / goal;
    }

    private function intensityMinutes() as Number {
        if (DEMO) {
            return Math.round(DEMO_VALUES[DEMO_SCENE][4] * INTENSITY_GOAL_DEMO).toNumber();
        }
        var info = ActivityMonitor.getInfo();
        return info.activeMinutesWeek == null ? 0 : info.activeMinutesWeek.total;
    }

    // Hours until recovered from the last activity, 0 when recovered.
    private function recoveryHours() as Number {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][5];
        }
        var info = ActivityMonitor.getInfo();
        if (!(info has :timeToRecovery) || info.timeToRecovery == null) {
            return 0;
        }
        return info.timeToRecovery;
    }

    private function notificationCount() as Number {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][6];
        }
        var n = System.getDeviceSettings().notificationCount;
        return n == null ? 0 : n;
    }

    private function trainingStatus() as Number {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][8];
        }
        try {
            var c = Complications.getComplication(
                new Complications.Id(Complications.COMPLICATION_TYPE_TRAINING_STATUS));
            var v = c.value;
            if (v instanceof String) {
                var word = v.toLower();
                for (var i = 0; i < TS_WORDS.size(); i++) {
                    if (word.find(TS_WORDS[i][0] as String) != null) {
                        return TS_WORDS[i][1] as Number;
                    }
                }
            }
        } catch (e) {
        }
        return TS_NONE;
    }

    // Garmin's training status colours, the nearest MIP colours there.
    private function statusColor(ts as Number) as Number {
        switch (ts) {
            case TS_PEAKING:      return _oled ? 0xA66BE0 : 0xAA55FF;
            case TS_PRODUCTIVE:   return _green;
            case TS_MAINTAINING:  return _oled ? 0xF2C94C : 0xFFAA00;
            case TS_RECOVERY:     return _oled ? 0x3FA7E2 : 0x00AAFF;
            case TS_UNPRODUCTIVE: return _oled ? 0xF0892E : 0xFF5500;
            case TS_DETRAINING:   return _half;
            case TS_OVERREACHING:
            case TS_STRAINED:     return _red;
        }
        return _track;
    }

    // The white sign inside the training status ring; null for none.
    private function statusSign(ts as Number) as ResourceId? {
        switch (ts) {
            case TS_PEAKING:
            case TS_PRODUCTIVE:   return Rez.Drawables.IconTsup;
            case TS_MAINTAINING:  return Rez.Drawables.IconTsflat;
            case TS_RECOVERY:     return Rez.Drawables.IconTsrest;
            case TS_UNPRODUCTIVE:
            case TS_DETRAINING:   return Rez.Drawables.IconTsdown;
            case TS_OVERREACHING:
            case TS_STRAINED:     return Rez.Drawables.IconTswarn;
        }
        return null;
    }

    // System.CONNECTION_STATE_*: not initialised (Bluetooth off), not
    // connected, connected.
    private function btState() as Number {
        if (DEMO) {
            return DEMO_VALUES[DEMO_SCENE][7] == 1
                ? System.CONNECTION_STATE_CONNECTED : System.CONNECTION_STATE_NOT_CONNECTED;
        }
        var ds = System.getDeviceSettings();
        if (ds has :connectionInfo) {
            var info = ds.connectionInfo[:bluetooth];
            if (info != null) {
                return info.state as Number;
            }
        }
        return ds.phoneConnected ? System.CONNECTION_STATE_CONNECTED : System.CONNECTION_STATE_NOT_CONNECTED;
    }

    // Which data field (1 upper, 2 lower) is at (x, y), for the watch
    // face editor; null if none.
    function slotAt(x as Number, y as Number) as Number? {
        var k = _width / REF;
        var r = _glyphR * k;
        if (_centreOnly || (x - _width / 2.0).abs() > halfGap(r, k)) {
            return null;
        }
        var reach = r * MINI_R + 16 * k;
        if ((y - MINI_UP_Y * k).abs() < reach) {
            return 1;
        }
        if ((y - MINI_DOWN_Y * k).abs() < reach) {
            return 2;
        }
        return null;
    }

    // ---- drawing helpers -----------------------------------------------------

    // Round-capped arc between two clock angles (a0 < a1, may exceed 360).
    private function arc(dc as Dc, cx as Float, cy as Float, r as Float, w as Float,
                         a0 as Float, a1 as Float, color as Number) as Void {
        if (a1 - a0 < 0.3) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (_oled) {
            stampArc(dc, cx, cy, r, w / 2, a0, a1, 2, false);
        } else {
            stampArc(dc, cx, cy, r, MIP_DISC, a0, a1, 1, true);
        }
    }

    // The arc is a run of identical discs along its path, so body and ends
    // are one shape: even width and round caps with no seam. (drawArc plus
    // separate round caps never matched: a bump or a knob at the ends,
    // depending on how the display anti-aliases.) MIP has no anti-aliasing,
    // so its discs sit on whole pixels; AMOLED places them at sub-pixel
    // positions, perPx per pixel of path.
    private function stampArc(dc as Dc, cx as Float, cy as Float, r as Float, rad as Float,
                              a0 as Float, a1 as Float, perPx as Number, snap as Boolean) as Void {
        var n = Math.ceil(Math.toRadians(a1 - a0) * r * perPx).toNumber();
        n = n < 1 ? 1 : n;
        for (var i = 0; i <= n; i++) {
            var p = polar(cx, cy, r, a0 + (a1 - a0) * i / n);
            if (snap) {
                dc.fillCircle(Math.round(p[0]), Math.round(p[1]), rad);
            } else {
                dc.fillCircle(p[0], p[1], rad);
            }
        }
    }

    private function polar(cx as Float, cy as Float, r as Float, clockDeg as Float) as Array<Float> {
        var t = Math.toRadians(clockDeg - 90);
        return [cx + r * Math.cos(t), cy + r * Math.sin(t)];
    }

    private function norm(deg as Float) as Float {
        while (deg < 0) {
            deg += 360;
        }
        while (deg >= 360) {
            deg -= 360;
        }
        return deg;
    }

    private function stripDot(s as String) as String {
        var n = s.length();
        return (n > 0 && s.substring(n - 1, n).equals(".")) ? s.substring(0, n - 1) as String : s;
    }

    // Text with extra tracking, centred on (x, y).
    private function drawSpaced(dc as Dc, font as FontType?, x as Float, y as Float, text as String,
                                track as Number, color as Number) as Void {
        if (font == null) {
            return;
        }
        var chars = text.toCharArray();
        var total = 0;
        for (var i = 0; i < chars.size(); i++) {
            total += dc.getTextWidthInPixels(chars[i].toString(), font);
        }
        total += track * (chars.size() - 1);
        var left = x - total / 2;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < chars.size(); i++) {
            var c = chars[i].toString();
            dc.drawText(left, y, font, c, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            left += dc.getTextWidthInPixels(c, font) + track;
        }
    }

    // drawText with the baseline at y.
    private function drawBaseline(dc as Dc, x as Float, y as Float, font as FontType?, txt as String) as Void {
        if (font == null) {
            return;
        }
        dc.drawText(x, y - Graphics.getFontAscent(font), font, txt, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
