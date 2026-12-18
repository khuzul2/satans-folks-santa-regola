class_name ClockRules
extends RefCounted
## In-game hours <-> real seconds (game-design.md 2). Pure: all values in, values out.
## "Absolute seconds" count world seconds since 05:00 of day 0; one cycle is cycle_real_s.


static func _starts(rules: ClockTuning) -> Array[float]:
	return [rules.dawn_start_hour, rules.day_phase_start_hour, rules.dusk_start_hour, rules.night_start_hour]


static func _reals(rules: ClockTuning) -> Array[float]:
	return [rules.dawn_real_s, rules.day_real_s, rules.dusk_real_s, rules.night_real_s]


## Hour on the day axis that starts at day_start_hour (05:00 .. 29:00).
static func _norm(hour: float, rules: ClockTuning) -> float:
	var x: float = fposmod(hour, 24.0)
	if x < rules.day_start_hour:
		x += 24.0
	return x


static func _phase_end(index: int, rules: ClockTuning) -> float:
	var starts: Array[float] = _starts(rules)
	if index < 3:
		return starts[index + 1]
	return starts[0] + 24.0


static func phase_for_hour(hour: float, rules: ClockTuning) -> Enums.Phase:
	var x: float = _norm(hour, rules)
	var starts: Array[float] = _starts(rules)
	for i: int in range(3, -1, -1):
		if x >= starts[i]:
			return i as Enums.Phase
	return Enums.Phase.NIGHT


static func is_night(hour: float, rules: ClockTuning) -> bool:
	return phase_for_hour(hour, rules) == Enums.Phase.NIGHT


static func phase_start_hour(phase: Enums.Phase, rules: ClockTuning) -> float:
	return _starts(rules)[phase]


## Real seconds that one in-game hour lasts in this phase.
static func hour_length_s(phase: Enums.Phase, rules: ClockTuning) -> float:
	var starts: Array[float] = _starts(rules)
	var span: float = _phase_end(phase, rules) - starts[phase]
	return _reals(rules)[phase] / span


## Seconds since 05:00 (0 .. cycle_real_s) at an in-game hour.
static func seconds_of_hour(hour: float, rules: ClockTuning) -> float:
	var x: float = _norm(hour, rules)
	var starts: Array[float] = _starts(rules)
	var reals: Array[float] = _reals(rules)
	var acc: float = 0.0
	for i: int in range(4):
		var e: float = _phase_end(i, rules)
		if x < e:
			return acc + (x - starts[i]) / (e - starts[i]) * reals[i]
		acc += reals[i]
	return acc


## In-game hour 0 .. 24 for seconds since 05:00 (wraps every cycle).
static func hour_of_seconds(seconds: float, rules: ClockTuning) -> float:
	var s: float = fposmod(seconds, rules.cycle_real_s)
	var starts: Array[float] = _starts(rules)
	var reals: Array[float] = _reals(rules)
	var acc: float = 0.0
	for i: int in range(4):
		if s < acc + reals[i]:
			var e: float = _phase_end(i, rules)
			return fposmod(starts[i] + (s - acc) / reals[i] * (e - starts[i]), 24.0)
		acc += reals[i]
	return rules.day_start_hour


static func absolute_seconds(day: int, hour: float, rules: ClockTuning) -> float:
	return float(day) * rules.cycle_real_s + seconds_of_hour(hour, rules)


static func day_of(abs_seconds: float, rules: ClockTuning) -> int:
	return floori(abs_seconds / rules.cycle_real_s)


static func hour_of(abs_seconds: float, rules: ClockTuning) -> float:
	return hour_of_seconds(abs_seconds, rules)


## Speed of in-game time: 1.0, or dialogue_time_scale while a dialogue is open.
static func time_scale(in_dialogue: bool, rules: ClockTuning) -> float:
	return rules.dialogue_time_scale if in_dialogue else 1.0


static func advance(abs_seconds: float, dt: float, in_dialogue: bool, rules: ClockTuning) -> float:
	return abs_seconds + dt * time_scale(in_dialogue, rules)


static func bell_hour(bell: Enums.Bell, rules: ClockTuning) -> float:
	return rules.bell_hours[bell]


## Bells whose moment lies in (from_abs, to_abs], in order. Values are Enums.Bell.
static func bells_crossed(from_abs: float, to_abs: float, rules: ClockTuning) -> Array[int]:
	var hits: Array[Vector2] = []
	if to_abs <= from_abs:
		return []
	for d: int in range(day_of(from_abs, rules), day_of(to_abs, rules) + 1):
		for b: int in range(rules.bell_hours.size()):
			var tb: float = float(d) * rules.cycle_real_s + seconds_of_hour(rules.bell_hours[b], rules)
			if tb > from_abs and tb <= to_abs:
				hits.append(Vector2(tb, float(b)))
	hits.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out: Array[int] = []
	for v: Vector2 in hits:
		out.append(roundi(v.y))
	return out


## True if a new day (05:00) begins inside (from_abs, to_abs].
static func day_rolled(from_abs: float, to_abs: float, rules: ClockTuning) -> bool:
	return day_of(to_abs, rules) > day_of(from_abs, rules)
