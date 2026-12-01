import Toybox.Activity;
import Toybox.Lang;
import Toybox.Test;

// Scripted runs through CoachEngine. Build with -t, run with monkeydo /t.

(:debug)
function newEngine() as CoachEngine {
    var e = new CoachEngine();
    e.isRun = true;
    e.hrCeiling = 128;
    e.cadenceFloor = 163;
    e.runWalk = false;
    e.runSecs = 240;
    e.walkSecs = 60;
    e.fatigueOn = false;
    e.capMiles = 0.0;
    return e;
}

// Runs `secs` seconds of steady samples starting at t0 and counts alerts.
(:debug)
function runSteady(e as CoachEngine, t0 as Number, secs as Number, hr as Number, cad as Number,
        speed as Float, counts as Array<Number>) as Number {
    for (var t = t0; t < t0 + secs; t++) {
        var a = e.tick(t, hr, cad, speed, t * speed / 1609.344);
        counts[a] += 1;
    }
    return t0 + secs;
}

(:debug)
function newCounts() as Array<Number> {
    return [0, 0, 0, 0, 0, 0, 0];
}

(:debug)
function log(logger as Logger, c as Array<Number>) as Void {
    logger.debug("easy=" + c[ALERT_EASY] + " steps=" + c[ALERT_STEPS] + " tired=" + c[ALERT_TIRED]
        + " run=" + c[ALERT_RUN] + " walk=" + c[ALERT_WALK] + " done=" + c[ALERT_DONE]);
}

// Easy 10-min run inside every limit: no alerts at all.
(:test)
function quietEasyRun(logger as Logger) as Boolean {
    var e = newEngine();
    var c = newCounts();
    runSteady(e, 0, 600, 122, 166, 2.4, c);
    log(logger, c);
    return c[ALERT_EASY] + c[ALERT_STEPS] + c[ALERT_TIRED] + c[ALERT_DONE] == 0;
}

// HR 135 for 2 minutes: first EASY after 20 s, then once a minute -> 2.
(:test)
function easyAfterGraceThenEveryMinute(logger as Logger) as Boolean {
    var e = newEngine();
    var c = newCounts();
    runSteady(e, 0, 120, 135, 166, 2.4, c);
    log(logger, c);
    return c[ALERT_EASY] == 2;
}

// A 10-second HR spike (a hill) never triggers EASY.
(:test)
function shortSpikeIgnored(logger as Logger) as Boolean {
    var e = newEngine();
    var c = newCounts();
    var t = runSteady(e, 0, 60, 122, 166, 2.4, c);
    t = runSteady(e, t, 10, 140, 166, 2.4, c);
    runSteady(e, t, 60, 122, 166, 2.4, c);
    log(logger, c);
    return c[ALERT_EASY] == 0;
}

// Cadence 155 for 90 s: SHORT STEPS at 15 s, again a minute later -> 2.
(:test)
function lowCadence(logger as Logger) as Boolean {
    var e = newEngine();
    var c = newCounts();
    runSteady(e, 0, 90, 122, 155, 2.4, c);
    log(logger, c);
    return c[ALERT_STEPS] == 2;
}

// Walking (cadence 110) never triggers SHORT STEPS.
(:test)
function walkingNoCadenceNag(logger as Logger) as Boolean {
    var e = newEngine();
    var c = newCounts();
    runSteady(e, 0, 120, 110, 110, 1.4, c);
    log(logger, c);
    return c[ALERT_STEPS] == 0;
}

// Run/walk 4:1 for 20 min: 4 WALK cues and 3 RUN cues (first run has none).
(:test)
function runWalkCues(logger as Logger) as Boolean {
    var e = newEngine();
    e.runWalk = true;
    var c = newCounts();
    for (var t = 0; t < 1200; t++) {
        var cad = 166;
        var hr = 122;
        var a = e.tick(t, hr, cad, 2.4, 0.0);
        c[a] += 1;
    }
    log(logger, c);
    return c[ALERT_WALK] == 4 && c[ALERT_RUN] == 3;
}

// Knee-safe distance 1.0 mi: DONE exactly once.
(:test)
function doneOnce(logger as Logger) as Boolean {
    var e = newEngine();
    e.capMiles = 1.0;
    var c = newCounts();
    runSteady(e, 0, 1200, 122, 166, 2.4, c);   // 2.4 m/s x 1200 s = 1.79 mi
    log(logger, c);
    return c[ALERT_DONE] == 1;
}

// Fatigue: steady 12 min to set the baseline, then HR drifts 10% at the
// same pace -> WALK 1 MIN.
(:test)
function fatigueOnDrift(logger as Logger) as Boolean {
    var e = newEngine();
    e.fatigueOn = true;
    e.hrCeiling = 200;   // isolate the fatigue rule
    var c = newCounts();
    var t = runSteady(e, 0, 720, 120, 166, 2.4, c);
    runSteady(e, t, 240, 133, 166, 2.4, c);
    log(logger, c);
    return e.baselineReady && c[ALERT_TIRED] >= 1;
}

// Same run without drift: no WALK 1 MIN.
(:test)
function fatigueQuietWhenSteady(logger as Logger) as Boolean {
    var e = newEngine();
    e.fatigueOn = true;
    var c = newCounts();
    runSteady(e, 0, 1200, 120, 166, 2.4, c);
    log(logger, c);
    return e.baselineReady && c[ALERT_TIRED] == 0;
}

// Whole data field with default settings: screen text during a run.
(:test)
function fieldScreenText(logger as Logger) as Boolean {
    var f = new RunCoachField();
    f.engine().isRun = true;
    f.engine().runWalk = true;
    f.onTimerStart();
    var info = new Activity.Info();
    info.timerTime = 65000;          // 1:05 into the run
    info.elapsedDistance = 250.0;
    info.currentHeartRate = 121;
    info.currentCadence = 166;
    info.currentSpeed = 2.4;
    f.compute(info);
    var text = f.screenText();
    logger.debug("screen='" + text + "' cap=" + f.engine().capMiles.format("%.2f"));
    return text.equals("RUN 2:55 121") && f.engine().capMiles > 2.7;
}

// Bike: only the heart-rate ceiling applies.
(:test)
function bikeHrOnly(logger as Logger) as Boolean {
    var e = newEngine();
    e.isRun = false;
    e.runWalk = true;
    e.fatigueOn = true;
    e.capMiles = 0.5;
    var c = newCounts();
    runSteady(e, 0, 120, 135, 80, 7.0, c);
    log(logger, c);
    return c[ALERT_EASY] == 2 && c[ALERT_STEPS] + c[ALERT_RUN] + c[ALERT_WALK] + c[ALERT_DONE] == 0;
}
