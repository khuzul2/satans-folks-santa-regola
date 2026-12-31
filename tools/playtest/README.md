# tools/playtest

Scripted playtests of the real game (`scenes/main.tscn`), windowed on the real GPU. The player is driven only
through `Player.feed(PlayerCommand)`: turning at a human turn rate, walking, sprinting, crouching, jumping,
aiming and pressing interact. Full description in the header of each script.

| Script | What it plays |
|---|---|
| `duel_bot.tscn` | M2-07 duel bot: a scripted player fights seeded duels in the combat arena (`--archetype=dummy, villager, watchman, wolf or all --count=20 --seed=1 --enemies=1 --weapon=5 --sidestep=0.5 --out=<abs json>`); `[DUEL]` lines and a summary per archetype. The same `DuelBot` class runs in `tests/sim/test_duel_bot.gd` |
| `duel_bot.tscn -- --wave` | M2-18 night-ambush bot: fights seeded `WaveDirector` waves in the yard (`--weapons=1,2,3,4,5 --count=10 --seed=1 --shove=0.5 --block=0.4 --kite=0 --speed=4 --trace=<s> --out=<abs json>`); one `[WAVE]` line per wave (outcome, wounds, blows landed, peak fodder and elite attackers, kills, errors) and a summary per weapon. `--speed` raises the physics rate with the time scale, so the sim stays at 1/60 s steps. Sim test: `tests/sim/test_wave_bot.gd` |
| `evening_bot.tscn` | The potions and the first rite as one evening in the real game, headless, by input events alone (`--case=evening, rite, thief, bench, order, gust, onegust, turn, letgo, opening` or `crossroads --count=20`, `--pad`, `--calm`, `--save-dir=<empty dir>`): seconds per beat, what a save and load changes, who hears, how often the rite is attacked |
| `village_day.tscn` | M3-09 probe: a part of the village day in the real world, headless (`--from=H --to=H --out=<abs json>`); `village_day.sh <out>` runs the whole day, two processes at a time, `village_day_sum.py <out>` sums it |
| `village_eyes.tscn` | plan-66 part C probe, headless: murder, blood, a found body, a break-in, massacres and the worst save with the 66 people (`--cases=a_day,a_dusk,a_night,b,c,d,e5,e10,e20,save --seeds=1,2,3 --out=<abs json>`), one `[EYES]` line per case and seed |
| `village_pictures.tscn` | M3-09 pictures of the village day from eye height (`--out=<abs dir> --shots=a,b`), rendered; `--film` writes the four film shots as frames for ffmpeg (`--seconds`, `--frames` to test) |
| `pm1_walk.tscn` | PM1 "First Night Walk" end to end: road at 18:30, inn, bed, the Dream, wake at 05:00, village loop, the rest of the cycle (bells, night, storm, rain, lantern), the `dream` console command |

```powershell
# about 20 minutes; holds the capture lock; log to a file of your choice
python tools/gd.py lock capture --wait 900 -- python tools/gd.py play --background res://tools/playtest/pm1_walk.tscn --out=<abs dir> > <abs dir>/run.log 2>&1
# only the Dream onward (debug shortcut: triggers the bed directly), no 60 s idle test
python tools/gd.py lock capture --wait 900 -- python tools/gd.py play --background res://tools/playtest/pm1_walk.tscn --out=<abs dir> --start=dream --skip-idle
# every Door: placed outside it, through and back, close behind, held-leaf test (stand in the swing, close)
python tools/gd.py lock capture --wait 900 -- python tools/gd.py play --background res://tools/playtest/pm1_walk.tscn --out=<abs dir> --start=doors
# the `dream` console command alone, yaw/pitch logged every 5 frames
python tools/gd.py lock capture --wait 900 -- python tools/gd.py play --background res://tools/playtest/pm1_walk.tscn --out=<abs dir> --start=dreamcmd
# one contact sheet per beat group
python tools/capture/contact_sheet.py <abs dir>/1_opening --cols 4 --thumb 400
```

Every harness line starts with `[PT]`: `PASS`/`FAIL` checks, `STUCK`/`GAVE_UP`/`FALL` watchdogs, `PERF` every 5 s,
`BELL`/`PHASE`/`WEATHER`/`DAY`/`STAGE`/`FOCUS` events, `SPIKE` (every frame > 33 ms, with the line before it),
`LOOK` (no view snap after each scripted view), `WORLD` (overworld/sun/moon/weather/ambience around the Dream), `HELD`, `PERF_SUMMARY` per group and `done` at the end.
`play` has no frame limit; the harness quits itself (watchdog 40 min). Captures go under `captures/` (git-ignored).
