import Toybox.Activity;
import Toybox.Application;
import Toybox.Attention;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Smart Run Coach data field.
//
// Run: heart-rate ceiling (EASY), cadence floor (SHORT STEPS), fatigue
// check (WALK 1 MIN), run/walk cues (RUN / WALK) and a knee-safe distance
// that grows each week (DONE). Bike: heart-rate ceiling only.
class RunCoachField extends WatchUi.DataField {

    private const METERS_PER_MILE = 1609.344;
    private const SHOW_ALERT_SECS = 8;
    private const SECS_PER_WEEK = 604800;
    private const MAX_CAP = 13.1;

    private var _engine as CoachEngine;
    private var _alertText as String = "";
    private var _alertUntil as Number = 0;
    private var _capReady as Boolean = false;
    private var _text as String = "";
    private var _alerting as Boolean = false;
    private var _beachOn as Boolean = true;
    private var _beach as WatchUi.BitmapResource? = null;

    function initialize() {
        DataField.initialize();
        _engine = new CoachEngine();
        loadSettings();
    }

    function engine() as CoachEngine {
        return _engine;
    }

    function screenText() as String {
        return _text;
    }

    // ---- settings ---------------------------------------------------------

    function loadSettings() as Void {
        var run = detectRun();
        _engine.isRun = run;
        _engine.hrCeiling = readNum(run ? "hrCeilingRun" : "hrCeilingBike", 128).toNumber();
        _engine.cadenceFloor = readNum("cadenceFloor", 163).toNumber();
        _engine.runWalk = readBool("runWalk", true);
        _engine.runSecs = (readNum("runMinutes", 4.0) * 60).toNumber();
        _engine.walkSecs = (readNum("walkMinutes", 1.0) * 60).toNumber();
        _engine.fatigueOn = readBool("fatigueOn", true);
        _beachOn = readBool("beachOn", true);
        _capReady = false;   // recomputed when the activity starts
    }

    private function detectRun() as Boolean {
        if (Activity has :getProfileInfo) {
            var profile = Activity.getProfileInfo();
            if (profile != null && profile.sport != null) {
                return profile.sport == Activity.SPORT_RUNNING;
            }
        }
        return true;
    }

    private function readNum(key as String, fallback as Numeric) as Float {
        try {
            var v = Application.Properties.getValue(key);
            if (v instanceof Number || v instanceof Float || v instanceof Double) {
                return v.toFloat();
            }
        } catch (e) {
        }
        return fallback.toFloat();
    }

    private function readBool(key as String, fallback as Boolean) as Boolean {
        try {
            var v = Application.Properties.getValue(key);
            if (v instanceof Boolean) {
                return v;
            }
        } catch (e) {
        }
        return fallback;
    }

    // Knee-safe distance = base x (1 + growth%)^weeks since the first run,
    // capped at a half-marathon. 0 base turns the cap off.
    private function computeCap() as Float {
        var base = readNum("kneeBase", 2.8);
        if (base <= 0.0) {
            return 0.0;
        }
        var growth = readNum("weeklyGrowth", 10.0);
        var now = Time.now().value();
        var start = readNum("capStart", 0).toNumber();
        if (start <= 0) {
            start = now;
            try {
                Application.Properties.setValue("capStart", now);
            } catch (e) {
            }
        }
        var weeks = (now - start) / SECS_PER_WEEK;
        var cap = base * Math.pow(1.0 + growth / 100.0, weeks).toFloat();
        return (cap > MAX_CAP) ? MAX_CAP : cap;
    }

    // ---- activity lifecycle --------------------------------------------

    function onTimerStart() as Void {
        if (!_capReady) {
            _engine.capMiles = _engine.isRun ? computeCap() : 0.0;
            _capReady = true;
        }
    }

    function onTimerReset() as Void {
        _engine.reset();
        _alertText = "";
        _alertUntil = 0;
        loadSettings();
    }

    // ---- main loop ------------------------------------------------------

    function compute(info as Activity.Info) as Void {
        var t = (info.timerTime == null) ? 0 : (info.timerTime as Number) / 1000;
        var meters = info.elapsedDistance;
        var dist = (meters == null) ? 0.0 : meters.toFloat() / METERS_PER_MILE;
        var speed = (info.currentSpeed == null) ? null : (info.currentSpeed as Float).toFloat();
        var hr = info.currentHeartRate;

        var alert = _engine.tick(t, hr, info.currentCadence, speed, dist);
        if (alert != ALERT_NONE) {
            play(alert);
            _alertText = alertText(alert);
            _alertUntil = t + SHOW_ALERT_SECS;
        }
        _alerting = t < _alertUntil;
        _text = _alerting ? _alertText : status(t, hr);
    }

    // ---- screen ---------------------------------------------------------

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var full = w >= 200 && h >= 200;   // a 1-field layout gets the picture
        dc.setColor(Graphics.COLOR_TRANSPARENT, Graphics.COLOR_BLACK);
        dc.clear();
        if (full && _beachOn) {
            if (_beach == null) {
                try {
                    _beach = WatchUi.loadResource(Rez.Drawables.Beach) as WatchUi.BitmapResource;
                } catch (e) {
                    _beachOn = false;   // not enough memory: plain screen
                }
            }
            if (_beach != null) {
                var b = _beach as WatchUi.BitmapResource;
                dc.drawBitmap((w - b.getWidth()) / 2, (h - b.getHeight()) / 2, b);
            }
        }
        var color = _alerting ? Graphics.COLOR_YELLOW : Graphics.COLOR_WHITE;
        var font = fit(dc, _text, w * 9 / 10);
        if (full) {
            outlined(dc, w / 2, h / 2 - dc.getFontHeight(font) / 2 - dc.getFontHeight(Graphics.FONT_XTINY) / 2 - 4,
                Graphics.FONT_XTINY, "COACH", Graphics.COLOR_WHITE);
        }
        outlined(dc, w / 2, h / 2, font, _text, color);
    }

    // Largest font that fits the width.
    private function fit(dc as Graphics.Dc, text as String, maxW as Number) as Graphics.FontType {
        var fonts = [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY];
        for (var i = 0; i < fonts.size(); i++) {
            if (dc.getTextWidthInPixels(text, fonts[i]) <= maxW) {
                return fonts[i];
            }
        }
        return Graphics.FONT_XTINY;
    }

    // Text with a black outline so it reads on top of the photo.
    private function outlined(dc as Graphics.Dc, x as Number, y as Number, font as Graphics.FontType,
            text as String, color as Graphics.ColorType) as Void {
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        for (var dx = -2; dx <= 2; dx += 2) {
            for (var dy = -2; dy <= 2; dy += 2) {
                if (dx != 0 || dy != 0) {
                    dc.drawText(x + dx, y + dy, font, text, just);
                }
            }
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, just);
    }

    private function status(t as Number, hr as Number?) as String {
        var hrText = (hr == null) ? "--" : hr.toString();
        if (_engine.isRun && _engine.runWalk) {
            var left = _engine.phaseSecondsLeft(t);
            var phase = _engine.inRunPhase ? "RUN " : "WALK ";
            return phase + (left / 60) + ":" + (left % 60).format("%02d") + " " + hrText;
        }
        return "HR " + hrText + "/" + _engine.hrCeiling;
    }

    private function alertText(alert as Number) as String {
        switch (alert) {
            case ALERT_EASY:  return "EASY";
            case ALERT_STEPS: return "SHORT STEPS";
            case ALERT_TIRED: return "WALK 1 MIN";
            case ALERT_RUN:   return "RUN";
            case ALERT_WALK:  return "WALK";
            case ALERT_DONE:  return "DONE";
        }
        return "";
    }

    // ---- sounds and vibrations ---------------------------------------------

    private function play(alert as Number) as Void {
        switch (alert) {
            case ALERT_EASY:   // buzz-buzz
                buzz([100, 300, 0, 200, 100, 300]);
                tone(Attention.TONE_ALERT_LO);
                break;
            case ALERT_STEPS:  // one short tap
                buzz([60, 200]);
                break;
            case ALERT_TIRED:  // three buzzes
                buzz([100, 300, 0, 200, 100, 300, 0, 200, 100, 300]);
                tone(Attention.TONE_ALERT_LO);
                break;
            case ALERT_RUN:    // two quick buzzes + rising tone
                buzz([100, 150, 0, 100, 100, 150]);
                tone(Attention.TONE_START);
                break;
            case ALERT_WALK:   // one long buzz + falling tone
                buzz([100, 800]);
                tone(Attention.TONE_STOP);
                break;
            case ALERT_DONE:   // long buzz + success tone
                buzz([100, 1200]);
                tone(Attention.TONE_SUCCESS);
                break;
        }
    }

    // pattern = [duty, ms, duty, ms, ...]
    private function buzz(pattern as Array<Number>) as Void {
        if (!(Attention has :vibrate) || !System.getDeviceSettings().vibrateOn) {
            return;
        }
        var profile = [] as Array<Attention.VibeProfile>;
        for (var i = 0; i + 1 < pattern.size(); i += 2) {
            profile.add(new Attention.VibeProfile(pattern[i], pattern[i + 1]));
        }
        Attention.vibrate(profile);
    }

    private function tone(t as Attention.Tone) as Void {
        if (Attention has :playTone && System.getDeviceSettings().tonesOn) {
            Attention.playTone(t);
        }
    }
}
