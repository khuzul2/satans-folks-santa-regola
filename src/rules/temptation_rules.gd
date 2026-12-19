class_name TemptationRules
extends RefCounted
## The 3 s needle check (game-design.md 4), as a pure timer. The UI moves the needle and reports
## whether it is inside the band each frame; this class counts. SinRules holds the band width.

enum Outcome { RUNNING, PASSED, FAILED }


## Elapsed and outside-band seconds after `delta` more seconds. Returns Vector2(elapsed, outside).
static func advance(elapsed: float, outside: float, delta: float, inside_band: bool) -> Vector2:
	return Vector2(elapsed + delta, outside if inside_band else outside + delta)


static func outcome(elapsed: float, outside: float, rules: SinTuning) -> Outcome:
	if SinRules.temptation_failed(outside, rules):
		return Outcome.FAILED
	if elapsed >= rules.temptation_duration_s:
		return Outcome.PASSED
	return Outcome.RUNNING
