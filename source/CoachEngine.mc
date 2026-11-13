import Toybox.Lang;

// Alert codes returned by CoachEngine.tick(). At most one per tick.
const ALERT_NONE = 0;
const ALERT_EASY = 1;    // heart rate over the ceiling
const ALERT_STEPS = 2;   // cadence under the floor (overstriding)
const ALERT_TIRED = 3;   // heart-rate drift or cadence fade -> walk break
const ALERT_RUN = 4;     // run/walk: start running
const ALERT_WALK = 5;    // run/walk: start walking
const ALERT_DONE = 6;    // reached today's knee-safe distance

// Pure coaching logic: no sensors, no sounds. The data field feeds it one
// sample per second; the unit tests feed it scripted runs.
class CoachEngine {

    // Tunables
    const HR_GRACE = 20;          // s above ceiling before EASY
    const HR_REPEAT = 60;         // s between EASY alerts
    const CAD_GRACE = 15;         // s under floor before SHORT STEPS
    const CAD_REPEAT = 60;        // s between SHORT STEPS alerts
    const RUNNING_CADENCE = 130;  // below this you're walking: no cadence nags
    const BASE_START = 300;       // baseline window (s of running), after warm-up
    const BASE_END = 600;
    const WINDOW = 120;           // rolling window for fatigue (s)
    const DRIFT = 0.92;           // efficiency (speed/HR) below 92% of baseline
    const CAD_FADE = 0.95;        // cadence below 95% of baseline
    const TIRED_REPEAT = 300;     // s between WALK 1 MIN alerts

    // Settings
    var isRun as Boolean = true;
    var hrCeiling as Number = 128;
    var cadenceFloor as Number = 163;
    var runWalk as Boolean = true;
    var runSecs as Number = 240;
    var walkSecs as Number = 60;
    var fatigueOn as Boolean = true;
    var capMiles as Float = 0.0;   // 0 = no distance cap

    // State
    var inRunPhase as Boolean = true;
    private var _phaseKey as Number = -1;
    private var _hrOver as Number = 0;
    private var _lastEasy as Number = -100000;
    private var _cadLow as Number = 0;
    private var _lastSteps as Number = -100000;
    private var _lastTired as Number = -100000;
    private var _doneFired as Boolean = false;
    private var _runSeconds as Number = 0;

    // Baseline (minutes 5-10 of running)
    private var _baseHr as Float = 0.0;
    private var _baseSpd as Float = 0.0;
    private var _baseCad as Float = 0.0;
    private var _baseN as Number = 0;
    var baselineReady as Boolean = false;

    // Rolling window
    private var _wHr as Array<Float>;
    private var _wSpd as Array<Float>;
    private var _wCad as Array<Float>;
    private var _wIdx as Number = 0;
    private var _wN as Number = 0;

    function initialize() {
        _wHr = new Array<Float>[WINDOW];
        _wSpd = new Array<Float>[WINDOW];
        _wCad = new Array<Float>[WINDOW];
    }

    function reset() as Void {
        inRunPhase = true;
        _phaseKey = -1;
        _hrOver = 0;
        _lastEasy = -100000;
        _cadLow = 0;
        _lastSteps = -100000;
        _lastTired = -100000;
        _doneFired = false;
        _runSeconds = 0;
        _baseHr = 0.0;
        _baseSpd = 0.0;
        _baseCad = 0.0;
        _baseN = 0;
        baselineReady = false;
        _wIdx = 0;
        _wN = 0;
    }

    // Seconds left in the current run or walk phase (run/walk mode only).
    function phaseSecondsLeft(t as Number) as Number {
        var cycle = runSecs + walkSecs;
        var pos = t % cycle;
        return inRunPhase ? runSecs - pos : cycle - pos;
    }

    // One sample per second. t = timer seconds, hr in bpm, cadence in spm,
    // speed in m/s, dist in miles. Missing sensor values may be null.
    function tick(t as Number, hr as Number?, cadence as Number?, speed as Float?, dist as Float) as Number {
        var alert = ALERT_NONE;

        // 1. Distance cap (run only)
        if (isRun && !_doneFired && capMiles > 0.0 && dist >= capMiles) {
            _doneFired = true;
            alert = ALERT_DONE;
        }

        // 2. Run/walk phase changes (run only)
        if (isRun && runWalk && runSecs > 0 && walkSecs > 0) {
            var cycle = runSecs + walkSecs;
            var pos = t % cycle;
            inRunPhase = pos < runSecs;
            var key = (t / cycle) * 2 + (inRunPhase ? 0 : 1);
            if (_phaseKey >= 0 && key != _phaseKey && alert == ALERT_NONE) {
                alert = inRunPhase ? ALERT_RUN : ALERT_WALK;
            }
            _phaseKey = key;
        } else {
            inRunPhase = true;
        }

        // 3. Heart-rate ceiling (run and bike)
        if (hr != null && hr > hrCeiling) {
            _hrOver += 1;
        } else {
            _hrOver = 0;
        }
        if (alert == ALERT_NONE && _hrOver >= HR_GRACE && t - _lastEasy >= HR_REPEAT) {
            _lastEasy = t;
            alert = ALERT_EASY;
        }

        if (!isRun) {
            return alert;
        }

        var running = inRunPhase && cadence != null && cadence >= RUNNING_CADENCE;

        // 4. Fatigue: baseline from minutes 5-10 of running, then a 2-min window
        if (running && hr != null && hr > 0 && speed != null && speed > 0.5) {
            _runSeconds += 1;
            if (_runSeconds > BASE_START && _runSeconds <= BASE_END) {
                _baseHr += hr.toFloat();
                _baseSpd += speed;
                _baseCad += (cadence as Number).toFloat();
                _baseN += 1;
                if (_runSeconds == BASE_END && _baseN > 0) {
                    baselineReady = true;
                }
            }
            _wHr[_wIdx] = hr.toFloat();
            _wSpd[_wIdx] = speed;
            _wCad[_wIdx] = (cadence as Number).toFloat();
            _wIdx = (_wIdx + 1) % WINDOW;
            if (_wN < WINDOW) {
                _wN += 1;
            }
        }
        if (alert == ALERT_NONE && fatigueOn && baselineReady && _wN == WINDOW
                && _runSeconds > BASE_END + WINDOW && t - _lastTired >= TIRED_REPEAT) {
            var sHr = 0.0;
            var sSpd = 0.0;
            var sCad = 0.0;
            for (var i = 0; i < WINDOW; i++) {
                sHr += _wHr[i];
                sSpd += _wSpd[i];
                sCad += _wCad[i];
            }
            var baseEff = _baseSpd / _baseHr;    // speed per heartbeat
            var nowEff = sSpd / sHr;
            var baseCad = _baseCad / _baseN;
            var nowCad = sCad / WINDOW;
            if (nowEff < baseEff * DRIFT || nowCad < baseCad * CAD_FADE) {
                _lastTired = t;
                alert = ALERT_TIRED;
            }
        }

        // 5. Cadence floor (only while actually running)
        if (running && (cadence as Number) < cadenceFloor) {
            _cadLow += 1;
        } else {
            _cadLow = 0;
        }
        if (alert == ALERT_NONE && _cadLow >= CAD_GRACE && t - _lastSteps >= CAD_REPEAT) {
            _lastSteps = t;
            alert = ALERT_STEPS;
        }

        return alert;
    }
}
