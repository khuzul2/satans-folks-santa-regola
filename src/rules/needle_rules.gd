class_name NeedleRules
extends RefCounted
## Where the needle of a temptation check is (game-design.md 4). Pure: the random part is one number drawn from the seeded
## stream when the check begins (`draw`), so one seed gives one drift.


## The side it pulls to (-1 or 1) in x, the phase of its wobble and of its sweep in y.
static func shape(draw: int) -> Vector2:
	var side: float = 1.0 if (draw & 1) == 1 else -1.0
	return Vector2(side, float(posmod(draw >> 1, 1024)) / 1024.0 * TAU)


## One step of the held needle. `push` is the player's hand (-1 to 1), `turn` the mouse (track units, right is positive).
static func held(x: float, elapsed: float, delta: float, shape_of: Vector2, push: float, turn: float, t: NeedleTuning) -> float:
	var drift: float = shape_of.x * t.lean_speed + t.wobble_speed * sin(TAU * t.wobble_hz * elapsed + shape_of.y) \
			+ t.off_centre_gain * x
	return clampf(x + (drift + clampf(push, -1.0, 1.0) * t.push_speed) * delta + turn, -1.0, 1.0)


## The needle of the single timed press.
static func swung(elapsed: float, shape_of: Vector2, t: NeedleTuning) -> float:
	return t.sweep_reach * sin(TAU * elapsed / maxf(t.sweep_period_s, 0.01) + shape_of.y)


static func inside(x: float, band_width: float) -> bool:
	return absf(x) <= band_width
