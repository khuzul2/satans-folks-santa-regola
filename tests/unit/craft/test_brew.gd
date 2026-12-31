extends TestCase
## The pure progress of one brew (Brew, studio/craft/plan.md): perfect, missed and abandoned brews, hold-or-toggle and the single
## timed press, and the whole of it inside 20 to 40 s.

const DT: float = 1.0 / 60.0
const STEPS: Array[StringName] = [&"grind", &"heat", &"pour"]

var tuning: CraftTuning


func before_each() -> void:
	tuning = load(CraftTuning.PATH) as CraftTuning


## Plays `brew` to the end with `player`: (brew) -> [stir, press, held]. Returns every event in order.
func _run(brew: Brew, player: Callable) -> Array[StringName]:
	var events: Array[StringName] = []
	for i: int in range(60 * 60):
		if brew.is_done():
			return events
		var input: Array = player.call(brew)
		var stir: float = input[0]
		var press: bool = input[1]
		var held: bool = input[2]
		events.append_array(brew.tick(DT, stir, press, held))
	fail("the brew never ends")
	return events


## Circles the pestle, blows to hold the simmer, lets go at the line.
func _good(brew: Brew) -> Array:
	if brew.stage != Brew.Stage.WORK:
		return [0.0, false, false]
	match brew.step_id():
		Brew.GRIND:
			return [9.0 * DT, false, false]
		Brew.HEAT:
			return [0.0, false, brew.heat < 0.66]
		_:
			return [0.0, false, brew.fill < tuning.pour_line - 0.001]


func _idle(_brew: Brew) -> Array:
	return [0.0, false, false]


func _assert_time(brew: Brew, what: String) -> void:
	assert_true(brew.total >= 20.0 and brew.total <= 40.0, "%s: %.1f s" % [what, brew.total])


func test_a_perfect_brew_misses_nothing() -> void:
	var brew: Brew = Brew.new(tuning, STEPS)
	var events: Array[StringName] = _run(brew, _good)
	assert_eq(brew.missed, 0)
	assert_true(brew.ground)
	assert_eq(events.count(Brew.E_GROUND), 1)
	assert_eq(events.count(Brew.E_END), 1)
	assert_eq(events.count(Brew.E_STEP), 2, "the first step is announced by the start")
	_assert_time(brew, "perfect")


func test_a_press_in_the_beat_grinds_too() -> void:
	var brew: Brew = Brew.new(tuning, STEPS)
	var events: Array[StringName] = []
	while brew.step_id() == Brew.GRIND:
		var press: bool = false
		if brew.stage == Brew.Stage.WORK:
			var next: float = brew.stroke_clock + DT
			press = floori(next / tuning.grind_beat_s) != floori(brew.stroke_clock / tuning.grind_beat_s)
		events.append_array(brew.tick(DT, 0.0, press, press))
	assert_eq(brew.missed, 0)
	assert_eq(brew.fine, 1.0)
	assert_true(events.has(Brew.E_BEAT))


func test_presses_off_the_beat_and_spamming_grind_no_faster() -> void:
	var brew: Brew = Brew.new(tuning, STEPS)
	while brew.stage != Brew.Stage.WORK:
		brew.tick(DT, 0.0, false, false)
	for i: int in range(300):
		brew.tick(DT, 0.0, i % 3 == 0, false)           # 20 presses a second for 5 s
	assert_true(brew.fine <= 0.6 + 0.001, "one press a stroke: %.2f" % brew.fine)


func test_doing_nothing_misses_every_step_and_still_ends() -> void:
	var brew: Brew = Brew.new(tuning, STEPS)
	var events: Array[StringName] = _run(brew, _idle)
	assert_eq(brew.missed, 3)
	assert_eq(events.count(Brew.E_MISSED), 3)
	assert_true(brew.ground, "not fine after the limit: missed, and the mortar is emptied into the pan all the same")
	_assert_time(brew, "idle")


func test_blowing_without_end_boils_over() -> void:
	var brew: Brew = Brew.new(tuning, [Brew.HEAT] as Array[StringName])
	var events: Array[StringName] = _run(brew, func(_b: Brew) -> Array: return [0.0, false, true])
	assert_false(events.has(Brew.E_BOIL), "held from before the work began: a fresh hold is asked")
	assert_eq(brew.missed, 1, "so the pan goes cold")
	brew = Brew.new(tuning, [Brew.HEAT] as Array[StringName])
	events = _run(brew, func(b: Brew) -> Array: return [0.0, false, b.stage == Brew.Stage.WORK and b.clock > 0.05])
	assert_eq(brew.missed, 1)
	assert_true(events.has(Brew.E_BOIL))


func test_letting_go_early_or_late_misses_the_pour() -> void:
	for stop: float in [0.3, 0.9]:
		var brew: Brew = Brew.new(tuning, [Brew.POUR] as Array[StringName])
		_run(brew, func(b: Brew) -> Array: return [0.0, false, b.stage == Brew.Stage.WORK and b.clock > 0.05 and b.fill < stop])
		assert_eq(brew.missed, 1, "let go at %.1f" % stop)
	var spilled: Brew = Brew.new(tuning, [Brew.POUR] as Array[StringName])
	var events: Array[StringName] = _run(spilled, func(b: Brew) -> Array: return [0.0, false, b.stage == Brew.Stage.WORK and b.clock > 0.05])
	assert_true(events.has(Brew.E_SPILL))
	assert_eq(spilled.missed, 1)


func test_the_shortest_and_longest_brew_are_inside_twenty_to_forty_seconds() -> void:
	var fast: Brew = Brew.new(tuning, STEPS)
	_run(fast, func(b: Brew) -> Array:
		var work: bool = b.stage == Brew.Stage.WORK
		match b.step_id():
			Brew.GRIND:
				return [100.0, false, false]
			Brew.HEAT:
				return [0.0, false, false]
		return [0.0, false, work and b.clock < 0.2 and b.clock > 0.05])
	_assert_time(fast, "fastest")
	var slow: Brew = Brew.new(tuning, STEPS)
	_run(slow, _idle)
	_assert_time(slow, "slowest")


func test_toggle_starts_and_stops_with_presses() -> void:
	var brew: Brew = Brew.new(tuning, STEPS, false, true)
	var on: Array[bool] = [false]
	_run(brew, func(b: Brew) -> Array:
		if b.stage != Brew.Stage.WORK:
			on[0] = false
			return [0.0, false, false]
		if b.step_id() == Brew.GRIND:
			return [9.0 * DT, false, false]
		var want: bool = b.heat < 0.66 if b.step_id() == Brew.HEAT else b.fill < tuning.pour_line - 0.001
		var press: bool = want != on[0]
		if press:
			on[0] = want
		return [0.0, press, false])
	assert_eq(brew.missed, 0)
	_assert_time(brew, "toggle")


func _single(press_grind: bool, press_heat: bool, press_pour: bool) -> Brew:
	var brew: Brew = Brew.new(tuning, STEPS, true)
	var done: Dictionary[StringName, bool] = {}
	_run(brew, func(b: Brew) -> Array:
		if b.stage != Brew.Stage.WORK or done.has(b.step_id()):
			return [0.0, false, false]
		var now: bool = false
		match b.step_id():
			Brew.GRIND:
				now = press_grind and b.fine >= 1.0
			Brew.HEAT:
				now = press_heat and b.heat >= 0.62
			Brew.POUR:
				now = press_pour and b.fill >= tuning.pour_line - 0.001
		if now:
			done[b.step_id()] = true
		return [0.0, now, now])
	return brew


func test_single_press_one_timed_press_a_step() -> void:
	var good: Brew = _single(true, true, true)
	assert_eq(good.missed, 0)
	_assert_time(good, "single")
	assert_eq(_single(false, true, true).missed, 1, "no press while grinding")
	assert_eq(_single(true, false, true).missed, 1, "never taken off the coals")
	assert_eq(_single(true, true, false).missed, 1, "spilled")
	var none: Brew = _single(false, false, false)
	assert_eq(none.missed, 3)
	_assert_time(none, "single, never pressed")


func test_single_press_too_early_is_missed_and_takes_no_shorter() -> void:
	var brew: Brew = Brew.new(tuning, STEPS, true)
	_run(brew, func(b: Brew) -> Array: return [0.0, b.stage == Brew.Stage.WORK and b.clock < 0.1, false])
	assert_eq(brew.missed, 3)
	_assert_time(brew, "single, early")


func test_nothing_is_ground_until_the_grinding_is_done() -> void:
	var brew: Brew = Brew.new(tuning, STEPS)
	while brew.stage != Brew.Stage.WORK:
		brew.tick(DT, 0.0, false, false)
	for i: int in range(240):
		brew.tick(DT, 9.0 * DT, false, false)
	assert_false(brew.ground, "left now, nothing is lost")
	while brew.step_id() == Brew.GRIND:
		brew.tick(DT, 9.0 * DT, false, false)
	assert_true(brew.ground, "left from here on, all is lost")
