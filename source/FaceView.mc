import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Digital face with a compact status glyph in the style of the iPhone
// battery / signal indicator: an arc open at the bottom (battery), four dots
// closing the gap on the same circle (goal progress) and an icon inside.
//
// All geometry is a fraction of the screen width, tuned on a 280 px sketch,
// so the same code serves MIP (260/280 px) and AMOLED (416/454/466 px).
class FaceView extends WatchUi.WatchFace {

    // Sketch reference width; every coordinate below is in these units.
    const REF = 280.0;

    // Glyph geometry in clock degrees (0 = 12 o'clock, clockwise).
    // The arc runs from about 8 o'clock over the top to 4 o'clock; the dots
    // continue the circle through the bottom gap at the same spacing.
    const ARC_START = 238.0;
    const ARC_END = 482.0;
    const DOT_STEP = 23.2;
    const LOW_GAP = 30.0;     // half-width of the top gap at low battery
    const LOW_LEVEL = 20;     // percent

    const CENTER_PHONE = 0;
    const CENTER_HR = 1;
    const CENTER_NONE = 2;

    const GOAL_STEPS = 0;
    const GOAL_FLOORS = 1;
    const GOAL_INTENSITY = 2;

    // Colours. AMOLED gets the Apple dark-mode values, MIP the nearest
    // entries of its 64-colour palette so nothing dithers.
    private var _fg as Number = 0xFFFFFF;
    private var _sub as Number = 0xAAAAAA;
    private var _track as Number = 0x555555;
    private var _red as Number = 0xFF5555;
    private var _green as Number = 0x55FF55;

    private var _oled as Boolean = false;
    private var _sleeping as Boolean = false;

    private var _centerMode as Number = CENTER_PHONE;
    private var _goalType as Number = GOAL_STEPS;

    private var _fTime as FontResource?;
    private var _fTimeAod as FontResource?;
    private var _fDate as FontResource?;
    private var _fNum as FontResource?;
    private var _dateFmt as String = "$1$ $2$ $3$";

    function initialize() {
        WatchFace.initialize();
        var ds = System.getDeviceSettings();
        _oled = (ds has :requiresBurnInProtection) && ds.requiresBurnInProtection;
        if (_oled) {
            _sub = 0x8E8E93;
            _track = 0x3A3A3C;
            _red = 0xFF453A;
            _green = 0x30D158;
        }
        loadSettings();
    }

    function loadSettings() as Void {
        _centerMode = readNumber("CenterMode", CENTER_PHONE);
        _goalType = readNumber("GoalType", GOAL_STEPS);
    }

    private function readNumber(key as String, fallback as Number) as Number {
        var v = Application.Properties.getValue(key);
        return (v instanceof Number) ? v : fallback;
    }

    function onLayout(dc as Dc) as Void {
        _fTime = WatchUi.loadResource(Rez.Fonts.Time) as FontResource;
        _fTimeAod = WatchUi.loadResource(Rez.Fonts.Timeaod) as FontResource;
        _fDate = WatchUi.loadResource(Rez.Fonts.Date) as FontResource;
        _fNum = WatchUi.loadResource(Rez.Fonts.Num) as FontResource;
        _dateFmt = WatchUi.loadResource(Rez.Strings.DateFmt) as String;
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
        if (_oled && _sleeping) {
            drawAlwaysOn(dc, k);
            return;
        }

        var cx = dc.getWidth() / 2.0;
        drawDate(dc, cx, 50 * k);
        drawTime(dc, cx, 118 * k, _fTime, _fg);
        drawGlyph(dc, cx, 193 * k, 44 * k);
    }

    // ---- AMOLED always-on ------------------------------------------------
    // Burn-in rules: few lit pixels, nothing static. Only a thinner, grey
    // time and the bare battery arc and reached dots, the whole block
    // wandering over a 3 x 3 grid once a minute.
    private function drawAlwaysOn(dc as Dc, k as Float) as Void {
        var m = System.getClockTime().min;
        var dx = ((m % 3) - 1) * 6 * k;
        var dy = (((m / 3) % 3) - 1) * 6 * k;
        var cx = dc.getWidth() / 2.0 + dx;

        drawTime(dc, cx, 122 * k + dy, _fTimeAod, 0x8E8E93);

        var gy = 193 * k + dy;
        var r = 44 * k;
        var batt = battery();
        var low = batt < LOW_LEVEL;
        var pen = (2 * k).toNumber();
        dc.setPenWidth(pen < 1 ? 1 : pen);
        // A very dark hairline keeps the shape readable at almost no light.
        dc.setColor(0x2C2C2E, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, gy, r, Graphics.ARC_CLOCKWISE, norm(90 - ARC_START), norm(90 - ARC_END));
        dc.setColor(low ? 0xA0302A : 0x6E6E73, Graphics.COLOR_TRANSPARENT);
        var span = (ARC_END - ARC_START) * batt / 100.0;
        if (span > 0.5) {
            dc.drawArc(cx, gy, r, Graphics.ARC_CLOCKWISE, norm(90 - ARC_START), norm(90 - ARC_START - span));
        }
        var p = goalProgress();
        for (var i = 0; i < 4; i++) {
            var pt = polar(cx, gy, r, 214.8 - i * DOT_STEP);
            dc.setColor(p >= (i + 1) * 0.25 ? 0x6E6E73 : 0x2C2C2E, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(pt[0], pt[1], 2.2 * k);
        }
    }

    // ---- elements ----------------------------------------------------------

    private function drawDate(dc as Dc, cx as Float, baseline as Float) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var txt = Lang.format(_dateFmt, [info.day_of_week, info.day, info.month]);
        dc.setColor(_sub, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, cx, baseline, _fDate, txt);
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

    // The glyph: battery arc, goal dots, centre icon. r is the arc's centre line.
    private function drawGlyph(dc as Dc, cx as Float, cy as Float, r as Float) as Void {
        var sw = r * 0.15;
        var batt = battery();
        var low = batt < LOW_LEVEL;
        var stats = System.getSystemStats();
        var charging = (stats has :charging) && stats.charging;
        var fill = charging ? _green : (low ? _red : _fg);

        // Track and fill share the same segments; at low battery the top
        // opens up for the percentage.
        var segs = low
            ? [[ARC_START, 360 - LOW_GAP], [360 + LOW_GAP, ARC_END]]
            : [[ARC_START, ARC_END]];
        var total = 0.0;
        for (var i = 0; i < segs.size(); i++) {
            total += segs[i][1] - segs[i][0];
            arc(dc, cx, cy, r, sw, segs[i][0], segs[i][1], _track);
        }
        var rest = total * batt / 100.0;
        for (var i = 0; i < segs.size() && rest > 0.3; i++) {
            var a0 = segs[i][0];
            var a1 = a0 + rest < segs[i][1] ? a0 + rest : segs[i][1];
            rest -= a1 - a0;
            arc(dc, cx, cy, r, sw, a0, a1, fill);
        }
        if (low) {
            var fs = r * 0.52;
            dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
            drawBaseline(dc, cx, cy - r + fs * 0.36, _fNum, batt.toString());
        }

        // Dots: slightly heavier than the stroke, evenly through the gap.
        var p = goalProgress();
        for (var i = 0; i < 4; i++) {
            var pt = polar(cx, cy, r, 214.8 - i * DOT_STEP);
            dc.setColor(p >= (i + 1) * 0.25 ? _fg : _track, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(pt[0], pt[1], sw * 0.66);
        }

        var s = r / 46.0;
        if (_centerMode == CENTER_PHONE) {
            drawSignal(dc, cx, cy + 12 * s, s, System.getDeviceSettings().phoneConnected ? _fg : _track);
        } else if (_centerMode == CENTER_HR) {
            var hr = heartRate();
            dc.setColor(_fg, Graphics.COLOR_TRANSPARENT);
            drawBaseline(dc, cx, cy + 9 * s, _fNum, hr == null ? "--" : hr.toString());
        }
    }

    // Three nested arcs and a dot, like the Wi-Fi symbol: the phone link.
    private function drawSignal(dc as Dc, cx as Float, by as Float, s as Float, color as Number) as Void {
        var w = 4.2 * s;
        arc(dc, cx, by, 24 * s, w, 312.0, 408.0, color);
        arc(dc, cx, by, 15 * s, w, 308.0, 412.0, color);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, by - 3.2 * s, 3.2 * s);
    }

    // ---- data ----------------------------------------------------------------

    private function battery() as Number {
        var b = System.getSystemStats().battery.toNumber();
        return b < 0 ? 0 : (b > 100 ? 100 : b);
    }

    private function goalProgress() as Float {
        var info = ActivityMonitor.getInfo();
        var value = null;
        var goal = null;
        if (_goalType == GOAL_FLOORS) {
            if (info has :floorsClimbed) {
                value = info.floorsClimbed;
                goal = info.floorsClimbedGoal;
            }
        } else if (_goalType == GOAL_INTENSITY) {
            if (info has :activeMinutesWeek && info.activeMinutesWeek != null) {
                value = info.activeMinutesWeek.total;
                goal = info.activeMinutesWeekGoal;
            }
        } else {
            value = info.steps;
            goal = info.stepGoal;
        }
        if (value == null || goal == null || goal <= 0) {
            return 0.0;
        }
        return value.toFloat() / goal;
    }

    private function heartRate() as Number? {
        var a = Activity.getActivityInfo();
        if (a != null && a.currentHeartRate != null) {
            return a.currentHeartRate;
        }
        if (ActivityMonitor has :getHeartRateHistory) {
            var it = ActivityMonitor.getHeartRateHistory(1, true);
            var s = it.next();
            if (s != null && s.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                return s.heartRate;
            }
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

    // drawText with the baseline at y, like the SVG sketch.
    private function drawBaseline(dc as Dc, x as Float, y as Float, font as FontResource?, txt as String) as Void {
        if (font == null) {
            return;
        }
        dc.drawText(x, y - Graphics.getFontAscent(font), font, txt, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
