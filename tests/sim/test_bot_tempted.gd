extends TestCase
## M3-03 `bot_tempted`: a seeded run of provocations through the real Soul and Clock. The bot plays the needle
## with a seeded random hand, and the run must obey GD 4 at every step: one check per 240 s, three per cycle,
## every failure is exactly +1 sin with its effect, no counter above 6, and one seed gives one story.

const SEED: int = 4242
const CYCLES: int = 6
const TICK: float = 0.125

var _surrendered: bool = false


func _on_run_ended(cause: Enums.RunEnd) -> void:
	if cause == Enums.RunEnd.SURRENDER:
		_surrendered = true


func _run_bot(seed_value: int) -> Dictionary:
	Game.new_game(seed_value)
	Clock.hold(&"test", false)
	Clock.set_dialogue(false)
	Clock.set_hour(6.0)
	_surrendered = false
	Soul.debug_set_shadow(3)
	for sin_id: int in range(4):
		Soul.debug_set_sin(sin_id as Enums.Sin, 2)
	var sins_before: int = Soul.total_sin()
	var hand: RandomNumberGenerator = Rng.stream(&"bot_tempted")
	var started: int = 0
	var failed: int = 0
	var passed: int = 0
	var last_start_s: float = -1000.0
	var starts_per_day: Dictionary[int, int] = {}
	var min_gap_s: float = 1000.0
	var guard: int = 0
	while Clock.day() < CYCLES and guard < 400000 and not _surrendered:
		guard += 1
		if guard % 40 == 0 and not Soul.temptation_active():       # a provocation every 5 s of world time
			var sin_id: Enums.Sin = hand.randi_range(0, 3) as Enums.Sin
			var ctx: CedeContext = CedeContext.new()
			ctx.situation = Enums.CedeSituation.COMBAT
			if Soul.begin_temptation(sin_id, ctx):
				started += 1
				var now_s: float = Soul.world_seconds()
				min_gap_s = minf(min_gap_s, now_s - last_start_s)
				last_start_s = now_s
				var d: int = Clock.day()
				starts_per_day[d] = (starts_per_day[d] if starts_per_day.has(d) else 0) + 1
		if Soul.temptation_active():
			var before: int = Soul.total_sin()
			var inside: bool = hand.randf() < 0.85
			if not Soul.temptation_tick(TICK, inside):
				if Soul.total_sin() > before or _surrendered:
					failed += 1
				else:
					passed += 1
		Clock.advance(TICK)
		Soul.update_effects()
	var most_per_day: int = 0
	for d: int in starts_per_day:
		most_per_day = maxi(most_per_day, starts_per_day[d])
	return {"started": started, "failed": failed, "passed": passed, "gap": min_gap_s, "per_day": most_per_day,
			"gained": Soul.total_sin() - sins_before, "surrendered": _surrendered,
			"sins": Game.state.run.sins.duplicate(), "points": Game.state.run.shadow_points,
			"days": Clock.day()}


func test_bot_tempted_counters_and_timers() -> void:
	Bus.run_ended.connect(_on_run_ended)
	var r: Dictionary = _run_bot(SEED)
	Bus.run_ended.disconnect(_on_run_ended)
	Log.info(&"bot_tempted", &"result", {"started": r["started"], "failed": r["failed"], "passed": r["passed"],
			"gained": r["gained"], "surrendered": r["surrendered"], "days": r["days"]})
	var started: int = r["started"]
	var per_day: int = r["per_day"]
	var gap: float = r["gap"]
	var failed: int = r["failed"]
	var passed: int = r["passed"]
	var gained: int = r["gained"]
	var surrendered: bool = r["surrendered"]
	assert_true(started >= 6, "the bot was tempted often enough (%d)" % started)
	assert_true(per_day <= 3, "at most three checks per cycle (%d)" % per_day)
	assert_true(gap >= 239.9, "at least 240 s between checks (%f)" % gap)
	assert_true(failed > 0 and passed > 0, "both outcomes happened (%d failed, %d passed)" % [failed, passed])
	assert_true(failed + passed >= started - 1, "every check ended")
	var sins: Array = r["sins"]
	for v: int in sins:
		assert_true(v >= 2 and v <= 6, "counters stay in 2..6 (%d)" % v)
	assert_eq(gained, failed - (1 if surrendered else 0), "each failure is exactly one point of sin (a Surrender adds none)")


func test_bot_tempted_is_deterministic_for_a_seed() -> void:
	var a: Dictionary = _run_bot(SEED)
	var b: Dictionary = _run_bot(SEED)
	assert_eq(a["sins"], b["sins"])
	assert_eq(a["started"], b["started"])
	assert_eq(a["failed"], b["failed"])
	assert_eq(a["days"], b["days"])
