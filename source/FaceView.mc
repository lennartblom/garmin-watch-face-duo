import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Big, tall digital time with a small date above it and a compact status
// glyph below, in the style of the iPhone battery / signal indicator:
//   arc (open at the bottom)  steps towards the daily goal
//   four dots in the gap      battery, one dot per 25 %
//   stairs in the middle      floors climbed, one tread per 20 % of the goal,
//                             with "2×", "3×" once the goal is reached twice
//
// All geometry is in units of a 280 px sketch and scaled to the screen,
// so one code path serves MIP (260/280 px) and AMOLED (416/454/466 px).
class FaceView extends WatchUi.WatchFace {

    const REF = 280.0;

    // Layout on the 280 px sketch.
    const DATE_BASE = 80.0;
    const TIME_BASE = 196.0;
    const GLYPH_Y = 238.0;
    const GLYPH_R = 22.0;       // AMOLED: small detail, plenty of pixels
    const GLYPH_R_MIP = 27.0;   // MIP: fewer, bigger pixels, so a bit larger

    // Glyph angles in clock degrees (0 = 12 o'clock, clockwise). The arc
    // runs from about 8 over 12 to 4 o'clock; the dots continue the circle
    // through the bottom gap at the same spacing.
    const ARC_START = 238.0;
    const ARC_END = 482.0;
    const DOT_FIRST = 214.8;
    const DOT_STEP = 23.2;
    const LOW_GAP = 34.0;     // half-width of the top gap for a number
    const LOW_LEVEL = 20;     // percent

    // Colours. AMOLED gets the Apple dark-mode values, MIP the nearest
    // entries of its 64-colour palette so nothing dithers.
    private var _fg as Number = 0xFFFFFF;
    private var _date as Number = 0xFFFFFF;
    private var _track as Number = 0x555555;
    private var _red as Number = 0xFF5555;
    private var _green as Number = 0x55FF55;

    // Debug builds (without -r) show fixed demo values for screenshots.
    (:debug) const DEMO = true;
    (:release) const DEMO = false;

    private var _oled as Boolean = false;
    private var _glyphR as Float = GLYPH_R_MIP;
    private var _sleeping as Boolean = false;

    private var _fTime as FontResource?;
    private var _fTimeAod as FontResource?;
    private var _fDate as FontResource?;
    private var _fNum as FontResource?;
    // Side labels: Garmin's Roboto Condensed, same size, grey and tracking
    // as the battery days on Hairline.
    private var _fSide as FontType?;
    private var _side as Number = 0xAAAAAA;
    private var _dateFmt as String = "$1$, $3$ $2$";

    function initialize() {
        WatchFace.initialize();
        var ds = System.getDeviceSettings();
        _oled = (ds has :requiresBurnInProtection) && ds.requiresBurnInProtection;
        if (_oled) {
            _glyphR = GLYPH_R;
            _fg = 0xF2F2F7;
            _date = 0xEBEBF0;
            _track = 0x3A3A3C;
            _red = 0xFF453A;
            _green = 0x30D158;
            _side = 0x98989D;
        }
    }

    function onLayout(dc as Dc) as Void {
        _fTime = WatchUi.loadResource(Rez.Fonts.Time) as FontResource;
        _fTimeAod = WatchUi.loadResource(Rez.Fonts.Timeaod) as FontResource;
        _fDate = WatchUi.loadResource(Rez.Fonts.Date) as FontResource;
        _fNum = WatchUi.loadResource(Rez.Fonts.Num) as FontResource;
        _dateFmt = WatchUi.loadResource(Rez.Strings.DateFmt) as String;

        _fSide = _fNum;
        if (Graphics has :getVectorFont) {
            var hk = dc.getWidth() / 2.0 / 130.0;
            var f = Graphics.getVectorFont({ :face => ["RobotoCondensedRegular"], :size => (12 * hk).toNumber() });
            if (f != null) {
                _fSide = f;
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
        drawDate(dc, cx, DATE_BASE * k, _date);
        drawTime(dc, cx, TIME_BASE * k, _fTime, _fg);
        drawGlyph(dc, cx, GLYPH_Y * k, _glyphR * k);
        drawSideLabels(dc, cx, GLYPH_Y * k, _glyphR * k, k);
    }

    // ---- AMOLED always-on ------------------------------------------------
    // Burn-in rules: few lit pixels, nothing static. Thin grey time, the
    // glyph as hairlines, the whole face wandering over a 3 x 3 grid once
    // a minute. No date.
    private function drawAlwaysOn(dc as Dc, cx as Float, k as Float) as Void {
        var m = System.getClockTime().min;
        var dx = ((m % 3) - 1) * 5 * k;
        var dy = (((m / 3) % 3) - 1) * 5 * k;
        cx += dx;
        drawTime(dc, cx, TIME_BASE * k + dy, _fTimeAod, 0x8E8E93);

        var gy = GLYPH_Y * k + dy;
        var r = GLYPH_R * k;
        var pen = (1.5 * k).toNumber();
        pen = pen < 1 ? 1 : pen;

        dc.setPenWidth(pen);
        dc.setColor(0x2C2C2E, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, gy, r, Graphics.ARC_CLOCKWISE, norm(90 - ARC_START), norm(90 - ARC_END));
        var span = (ARC_END - ARC_START) * stepProgress();
        if (span > 0.5) {
            dc.setColor(0x6E6E73, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, gy, r, Graphics.ARC_CLOCKWISE, norm(90 - ARC_START), norm(90 - ARC_START - span));
        }
        var batt = battery();
        var cells = batteryCells(batt);
        for (var i = 0; i < 4; i++) {
            var pt = polar(cx, gy, r, DOT_FIRST - i * DOT_STEP);
            var on = i < cells;
            dc.setColor(on ? (batt < LOW_LEVEL ? 0xA0302A : 0x6E6E73) : 0x2C2C2E, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(pt[0], pt[1], 1.6 * k);
        }
        drawStairs(dc, cx, gy, r, 0x6E6E73, 0x2C2C2E);
    }

    // ---- elements ----------------------------------------------------------

    // "WED, DEC 9" / "MI, 9. DEZ": small caps-height line just above the time.
    private function drawDate(dc as Dc, cx as Float, baseline as Float, color as Number) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var dow = stripDot(info.day_of_week as String).toUpper();
        var mon = stripDot(info.month as String).toUpper();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, cx, baseline, _fDate, Lang.format(_dateFmt, [dow, info.day, mon]));
    }

    private function drawTime(dc as Dc, cx as Float, baseline as Float, font as FontResource?, color as Number) as Void {
        var t = System.getClockTime();
        var h = t.hour;
        var hh;
        if (System.getDeviceSettings().is24Hour) {
            hh = h.format("%02d");
        } else {
            h = h % 12;
            hh = (h == 0 ? 12 : h).toString();
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, cx, baseline, font, hh + ":" + t.min.format("%02d"));
    }

    // Battery days left of the glyph, step goal percentage right of it.
    private function drawSideLabels(dc as Dc, cx as Float, cy as Float, r as Float, k as Float) as Void {
        var gap = r + 12 * k;
        var days = batteryDays();
        if (days != null) {
            drawSpaced(dc, cx - gap, cy, days.toString() + "d", 1, false);
        }
        drawSpaced(dc, cx + gap, cy, stepPercent().toString() + "%", 1, true);
    }

    // r is the arc's centre line.
    private function drawGlyph(dc as Dc, cx as Float, cy as Float, r as Float) as Void {
        var sw = r * 0.14;
        var batt = battery();
        var low = batt < LOW_LEVEL;
        var stats = System.getSystemStats();
        var charging = (stats has :charging) && stats.charging;

        // The top of the arc opens for one number: the battery percentage
        // (red) when low, otherwise the floors factor ("2×") once the goal
        // is reached twice.
        var factor = floorProgress().toNumber();
        var label = low ? batt.toString() : (factor >= 2 ? factor.toString() + "×" : null);
        var segs = label != null
            ? [[ARC_START, 360 - LOW_GAP], [360 + LOW_GAP, ARC_END]]
            : [[ARC_START, ARC_END]];
        var total = 0.0;
        for (var i = 0; i < segs.size(); i++) {
            total += segs[i][1] - segs[i][0];
            arc(dc, cx, cy, r, sw, segs[i][0], segs[i][1], _track);
        }
        var rest = total * stepProgress();
        for (var i = 0; i < segs.size() && rest > 0.3; i++) {
            var a0 = segs[i][0];
            var a1 = a0 + rest < segs[i][1] ? a0 + rest : segs[i][1];
            rest -= a1 - a0;
            arc(dc, cx, cy, r, sw, a0, a1, _fg);
        }
        if (label != null) {
            dc.setColor(low ? _red : _fg, Graphics.COLOR_TRANSPARENT);
            drawCentered(dc, cx, cy - r, _fNum, label);
        }

        // Battery dots, a little heavier than the stroke.
        var cells = batteryCells(batt);
        var on = charging ? _green : (low ? _red : _fg);
        for (var i = 0; i < 4; i++) {
            var pt = polar(cx, cy, r, DOT_FIRST - i * DOT_STEP);
            dc.setColor(i < cells ? on : _track, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(pt[0], pt[1], sw * 0.68);
        }

        drawStairs(dc, cx, cy, r, _fg, _track);
    }

    // A solid stair silhouette: five blocks rising to the right on a flat
    // floor, with no gaps, so it reads as stairs and not as signal bars.
    // Lit blocks show floors towards the goal (all lit from 1x on).
    private function drawStairs(dc as Dc, cx as Float, cy as Float, r as Float,
                                onColor as Number, offColor as Number) as Void {
        var w = r * 0.92;
        var h = r * 0.74;
        var x0 = cx - w / 2;
        var floorY = Math.round(cy + h / 2 + r * 0.04).toNumber();

        var floors = floorProgress();
        var lit = floors >= 1 ? 5 : (floors * 5 + 0.0001).toNumber();
        for (var i = 0; i < 5; i++) {
            // Whole pixels so neighbouring blocks meet without seams.
            var xa = Math.round(x0 + w * i / 5).toNumber();
            var xb = Math.round(x0 + w * (i + 1) / 5).toNumber();
            var top = Math.round(floorY - h * (i + 1) / 5).toNumber();
            dc.setColor(i < lit ? onColor : offColor, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(xa, top, xb - xa, floorY - top);
        }
    }

    // ---- data ----------------------------------------------------------------

    private function battery() as Number {
        if (DEMO) {
            return 68;
        }
        var b = System.getSystemStats().battery.toNumber();
        return b < 0 ? 0 : (b > 100 ? 100 : b);
    }

    // Dots lit: 0..4, at least one while there is any charge left.
    private function batteryCells(b as Number) as Number {
        var c = Math.round(b / 25.0).toNumber();
        return (c == 0 && b > 0) ? 1 : c;
    }

    private function batteryDays() as Number? {
        if (DEMO) {
            return 5;
        }
        var stats = System.getSystemStats();
        if (!(stats has :batteryInDays) || stats.batteryInDays == null) {
            return null;
        }
        return stats.batteryInDays.toNumber();
    }

    // Percent of the daily step goal, not capped (can exceed 100).
    private function stepPercent() as Number {
        if (DEMO) {
            return 74;
        }
        var info = ActivityMonitor.getInfo();
        var goal = info.stepGoal;
        if (info.steps == null || goal == null || goal <= 0) {
            return 0;
        }
        return (info.steps * 100 / goal).toNumber();
    }

    // 0..1
    private function stepProgress() as Float {
        if (DEMO) {
            return 0.74;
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
            return 2.3;
        }
        var info = ActivityMonitor.getInfo();
        if (!(info has :floorsClimbed) || info.floorsClimbed == null
            || info.floorsClimbedGoal == null || info.floorsClimbedGoal <= 0) {
            return 0.0;
        }
        return info.floorsClimbed.toFloat() / info.floorsClimbedGoal;
    }

    // ---- drawing helpers -----------------------------------------------------

    // Round-capped arc between two clock angles (a0 < a1, may exceed 360).
    private function arc(dc as Dc, cx as Float, cy as Float, r as Float, w as Float,
                         a0 as Float, a1 as Float, color as Number) as Void {
        if (a1 - a0 < 0.3) {
            return;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var pen = Math.round(w).toNumber();
        dc.setPenWidth(pen < 1 ? 1 : pen);
        dc.drawArc(cx, cy, r, Graphics.ARC_CLOCKWISE, norm(90 - a0), norm(90 - a1));
        var p0 = polar(cx, cy, r, a0);
        var p1 = polar(cx, cy, r, a1);
        dc.fillCircle(p0[0], p0[1], w / 2);
        dc.fillCircle(p1[0], p1[1], w / 2);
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

    // Text with extra tracking, vertically centred on y. leftAligned starts
    // at x; otherwise the text ends at x.
    private function drawSpaced(dc as Dc, x as Float, y as Float, text as String,
                                track as Number, leftAligned as Boolean) as Void {
        var font = _fSide;
        if (font == null) {
            return;
        }
        var chars = text.toCharArray();
        var total = 0;
        for (var i = 0; i < chars.size(); i++) {
            total += dc.getTextWidthInPixels(chars[i].toString(), font);
        }
        total += track * (chars.size() - 1);
        var left = leftAligned ? x : x - total;
        dc.setColor(_side, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < chars.size(); i++) {
            var c = chars[i].toString();
            dc.drawText(left, y, font, c, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            left += dc.getTextWidthInPixels(c, font) + track;
        }
    }

    // drawText with the baseline at y.
    private function drawBaseline(dc as Dc, x as Float, y as Float, font as FontResource?, txt as String) as Void {
        if (font == null) {
            return;
        }
        dc.drawText(x, y - Graphics.getFontAscent(font), font, txt, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Digits centred on (x, y): the figures' visual middle, not the line box.
    private function drawCentered(dc as Dc, x as Float, y as Float, font as FontResource?, txt as String) as Void {
        if (font == null) {
            return;
        }
        // Figures are about 0.72 of the ascent tall and sit on the baseline.
        var asc = Graphics.getFontAscent(font);
        drawBaseline(dc, x, y + asc * 0.36, font, txt);
    }
}
