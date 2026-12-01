# Run Coach (Garmin Connect IQ data field)

A heart-rate and stride coach for easy-run training on the Garmin Instinct 3 AMOLED. Built to keep knee load low while building toward a 70.3.

| Alert | Rule (defaults) | You feel / see |
|---|---|---|
| Too hard | Heart rate above 128 (top of Zone 2) for 20 s, repeats every minute | buzz-buzz + low tone, **EASY** |
| Overstriding | Cadence under 163 spm for 15 s while running, repeats every minute | one short tap, **SHORT STEPS** |
| Getting tired | After a 5-10 min baseline: heart rate per unit of speed drifts 8%, or cadence fades 5% (2-min average) | three buzzes, **WALK 1 MIN** |
| Run/walk | 4 min run / 1 min walk | **RUN** (two quick buzzes, rising tone) / **WALK** (long buzz, falling tone) |
| Knee-safe distance | 2.8 mi, growing 10% a week from your first run, up to 13.1 | long buzz + success tone, **DONE** |

Between alerts the field shows the phase, time left and heart rate, e.g. `RUN 2:55 121`. Alerts flash in yellow.

**Background picture:** in a 1-field layout the text sits on a beach picture (turn it off with the *Beach background* setting). Before building, run `python tools/make_beach.py` for the built-in drawn beach, or `python tools/make_beach.py --photo C:/path/your.jpg` to use your own photo. The repo includes the vacation beach photo (`resources/drawables/beach.png`, already dimmed), so it builds as is. Re-run the script only to change the picture. On a bike it shows `HR 121/128` and only the heart-rate alert is active.

Walking (cadence under 130) never triggers SHORT STEPS. A short spike up a hill (under 20 s) never triggers EASY.

## How to use

1. Copy `bin/RunCoach-instinct3amoled45mm.prg` (or the 50mm build) to the watch's `GARMIN\Apps` folder and unplug.
2. **GPS → Run → hold MENU → Run Settings → Data Screens** → pick a screen → select a field → **Connect IQ → Run Coach**.
3. Optional: add it to **Bike** the same way for the heart-rate ceiling.
4. Start the run. Alerts play even when another data screen is showing.

## Settings (Garmin Connect app → device → Activities & Apps → Run Coach → Settings)

| Setting | Default |
|---|---|
| Run: max heart rate | 128 |
| Bike: max heart rate | 128 |
| Run: min cadence | 163 (raise toward 165-170 over a few weeks) |
| Run/walk intervals | on, 4 min run / 1 min walk |
| Fatigue check | on |
| Knee-safe distance at start | 2.8 mi (0 = off) |
| Weekly distance increase | 10% |

The distance plan starts on your first run with the field and grows each full week after that.

## Build and test

```
monkeyc -f monkey.jungle -d instinct3amoled45mm -o bin/RunCoach-instinct3amoled45mm.prg -y developer_key.der -r
monkeyc -f monkey.jungle -d instinct3amoled45mm -o bin/test.prg -y developer_key.der -t
monkeydo bin/test.prg instinct3amoled45mm /t
```

The coaching rules live in `source/CoachEngine.mc` with no sensor or sound code, so `source/CoachTests.mc` can feed it scripted runs: a quiet easy run, a hill spike, low cadence, walking, 4:1 run/walk over 20 minutes, the distance cap, heart-rate drift with and without fatigue, and a bike ride. 11 tests.

Not medical advice. Check the heart-rate ceiling and cadence target with a coach or physical therapist.

## License

MIT
