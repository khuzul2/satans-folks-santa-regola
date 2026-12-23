extends TestCase
## MOOD-14: when the grey wolf may be seen, where it may stand and why it goes (game-design.md 8.7).


func _t() -> MicletTuning:
	return load(MicletTuning.PATH) as MicletTuning


## A run whose opening is over.
func _state() -> MicletState:
	var s: MicletState = MicletState.new()
	s.opening_over = true
	return s


func test_never_during_the_opening() -> void:
	var t: MicletTuning = _t()
	var state: MicletState = MicletState.new()
	for day: int in range(10):
		assert_false(MicletRules.may_appear(state, 2, 7, 1, day, 3.9, t), "night %d" % day)
	state.opening_over = true
	assert_true(MicletRules.may_appear(state, 2, 7, 1, 1, 3.9, t), "the first night after it")
	assert_true(MicletState.from_dict(state.to_dict()).opening_over, "saved")


func test_only_shadow_1_and_2_see_the_wolf() -> void:
	for day: int in range(20):
		assert_eq(MicletRules.quota(0, 7, 1, day, _t()), 0)
		assert_eq(MicletRules.quota(1, 7, 1, day, _t()), 1)
		var two: int = MicletRules.quota(2, 7, 1, day, _t())
		assert_true(two >= 1 and two <= 2, "Shadow 2: one or two a night")
		for level: int in [3, 4, 5, 6]:
			assert_eq(MicletRules.quota(level, 7, 1, day, _t()), 0, "Shadow %d is not this haunting" % level)


func test_night_only_and_the_slots_open_in_order() -> void:
	var t: MicletTuning = _t()
	var state: MicletState = _state()
	for hour: float in [5.0, 9.0, 12.0, 17.0, 19.9]:
		assert_false(MicletRules.may_appear(state, 2, 7, 1, 0, hour, t), "%.1f is not night" % hour)
	assert_true(MicletRules.may_appear(state, 2, 7, 1, 0, 3.5, t), "late in the night the first slot is open")
	for seed_value: int in range(40):
		var first: float = MicletRules.open_hour(2, seed_value, 1, 3, 0, t)
		var second: float = MicletRules.open_hour(2, seed_value, 1, 3, 1, t)
		assert_true(first >= t.night_from_hour and first < second and second < 24.0 + t.night_to_hour, "seed %d" % seed_value)
		assert_almost(MicletRules.open_hour(2, seed_value, 1, 3, 0, t), first, 0.0001, "seeded")


func test_once_a_run_at_shadow_1_and_two_a_night_at_most_at_shadow_2() -> void:
	var t: MicletTuning = _t()
	var state: MicletState = _state()
	MicletRules.record(state, 1, 1, 0)
	for day: int in range(8):
		assert_false(MicletRules.may_appear(state, 1, 7, 1, day, 3.0, t), "once in the run")
	var later: int = 0
	while not MicletRules.s1_night(7, 2, later, t):
		later += 1
	assert_true(MicletRules.may_appear(state, 1, 7, 2, later, 3.0, t), "the next run has its own")
	for day: int in range(1, 30):
		var seen: int = 0
		while MicletRules.may_appear(state, 2, 7, 1, day, 3.9, t):
			MicletRules.record(state, 2, 1, day)
			seen += 1
		assert_eq(seen, MicletRules.quota(2, 7, 1, day, t), "night %d" % day)
	state.dead = true
	assert_false(MicletRules.may_appear(state, 2, 7, 1, 40, 3.9, t), "a dead Baron is not seen")


func test_the_shadow_1_night_varies_with_the_seed() -> void:
	var t: MicletTuning = _t()
	var firsts: Array[int] = []
	var on_the_first: int = 0
	for seed_value: int in range(200):
		var day: int = 0
		while day < 60 and not MicletRules.s1_night(seed_value, 1, day, t):
			day += 1
		assert_true(day < 60, "seed %d gets its night" % seed_value)
		assert_eq(MicletRules.may_appear(_state(), 1, seed_value, 1, 0, 3.0, t), day == 0)
		on_the_first += 1 if day == 0 else 0
		if not firsts.has(day):
			firsts.append(day)
	assert_true(on_the_first > 30 and on_the_first < 110, "%d of 200 on the first night" % on_the_first)
	assert_true(firsts.size() >= 6, "%s" % [firsts])


func test_places_are_seeded_and_keep_out_of_the_village() -> void:
	var t: MicletTuning = _t()
	var a: PackedVector2Array = MicletRules.spots(11, 1, 2, 0, t)
	assert_eq(a, MicletRules.spots(11, 1, 2, 0, t), "same seed, same places")
	assert_ne(a, MicletRules.spots(12, 1, 2, 0, t))
	assert_eq(a.size(), t.spot_count)
	for p: Vector2 in a:
		var inside: bool = false
		for r: Rect2 in t.haunts:
			inside = inside or r.has_point(p)
		assert_true(inside and p.length() >= t.village_keepout_m, "%s" % p)


func test_why_it_goes() -> void:
	var t: MicletTuning = _t()
	var why: Callable = func(d: float, closing: float, walked: float, lit: float, shot: bool, watched: float) -> StringName:
		return MicletRules.leave_reason(d, closing, walked, lit, shot, watched, 9.0, t)
	assert_eq(why.call(50.0, 0.0, 0.0, -1.0, false, 0.0), MicletRules.LEAVE_NONE)
	assert_eq(why.call(35.9, 0.0, 0.0, -1.0, false, 0.0), MicletRules.LEAVE_FLOOR)
	assert_eq(why.call(t.near_m - 0.5, 0.0, 0.0, -1.0, false, 0.0), MicletRules.LEAVE_NEAR)
	assert_eq(why.call(45.0, 5.4, 0.0, -1.0, false, 0.0), MicletRules.LEAVE_NEAR, "a sprint starts it sooner")
	assert_eq(why.call(45.0, 0.0, 0.0, -1.0, false, 0.0), MicletRules.LEAVE_NONE)
	assert_eq(why.call(50.0, 1.0, t.approach_m, -1.0, false, 0.0), MicletRules.LEAVE_APPROACH)
	assert_eq(why.call(50.0, 0.0, 0.0, 0.7, false, 0.0), MicletRules.LEAVE_LANTERN)
	assert_eq(why.call(50.0, 0.0, 0.0, -1.0, true, 0.0), MicletRules.LEAVE_SHOT)
	assert_eq(why.call(50.0, 0.0, 0.0, -1.0, false, 9.0), MicletRules.LEAVE_PATIENCE)
	assert_eq(why.call(81.0, 0.0, 0.0, -1.0, false, 0.0), MicletRules.LEAVE_FAR)


func test_the_count_is_saved_and_an_old_save_loads() -> void:
	var gs: GameState = GameState.new()
	MicletRules.record(gs.miclet, 1, 3, 4)
	var back: GameState = GameState.from_json(gs.to_json())
	assert_eq(back.miclet.first_seen_run, 3)
	assert_eq(MicletRules.seen_tonight(back.miclet, 3, 4), 1)
	assert_eq(MicletRules.seen_tonight(back.miclet, 3, 5), 0, "a new night")
	var old: MicletState = MicletState.from_dict({"present": true, "garlic_left": 2})
	assert_eq(old.first_seen_run, 0)
	assert_eq(old.night_key, -1)
	assert_eq(old.night_count, 0)
