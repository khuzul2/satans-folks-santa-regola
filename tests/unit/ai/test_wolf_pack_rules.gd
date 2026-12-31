extends TestCase
## NIGHT-W: the rules of the valley's wolf packs (WolfPackRules, content/rules/wolf_packs.tres).


func _t() -> WolfPackTuning:
	return load(WolfPackTuning.PATH) as WolfPackTuning


func test_hours_and_shadow() -> void:
	var t: WolfPackTuning = _t()
	for hour: float in [20.0, 23.5, 0.0, 4.9]:
		assert_true(WolfPackRules.may_be_out(hour, 1, true, t), "out at %.1f" % hour)
	for hour: float in [5.0, 12.0, 19.9]:
		assert_false(WolfPackRules.may_be_out(hour, 1, true, t), "not at %.1f" % hour)
	assert_false(WolfPackRules.may_be_out(23.0, 0, true, t), "not below Shadow 1")
	assert_false(WolfPackRules.may_be_out(23.0, 1, false, t), "not before the opening is over")


func test_two_packs_of_three_or_four_seeded_per_valley() -> void:
	var t: WolfPackTuning = _t()
	var sizes: Dictionary[int, int] = {}
	for s: int in range(200):
		var a: Array[Dictionary] = []
		var b: Array[Dictionary] = []
		WolfPackRules.ensure(a, s, 1, t)
		WolfPackRules.ensure(b, s, 1, t)
		assert_eq(a, b, "seed %d gives the same packs" % s)
		assert_eq(a.size(), 2)
		for e: Dictionary in a:
			sizes[WolfPackRules.wolves(e)] = 1
	assert_eq(sizes.size(), 2)
	assert_true(sizes.has(3) and sizes.has(4), "%s" % sizes)


func test_a_saved_state_is_kept_and_another_run_starts_anew() -> void:
	var t: WolfPackTuning = _t()
	var state: Array[Dictionary] = []
	WolfPackRules.ensure(state, 7, 1, t)
	WolfPackRules.kill_one(state[0], 2, t)
	var text: String = JSON.stringify(state)
	var loaded: Array[Dictionary] = []
	for e: Variant in JSON.parse_string(text):
		loaded.append(e)
	var left: int = WolfPackRules.wolves(loaded[0])
	WolfPackRules.ensure(loaded, 7, 1, t)
	assert_eq(WolfPackRules.wolves(loaded[0]), left, "the dead stay dead over a save and load")
	WolfPackRules.ensure(loaded, 7, 2, t)
	assert_eq(JsonUtil.to_int(loaded[0]["refill"]), -1, "a new run")


func test_full_again_after_three_nights() -> void:
	var t: WolfPackTuning = _t()
	var e: Dictionary = {"wolves": 4, "refill": -1}
	WolfPackRules.kill_one(e, 5, t)
	WolfPackRules.kill_one(e, 5, t)
	for day: int in [5, 6, 7]:
		WolfPackRules.refill(e, day, 4)
		assert_eq(WolfPackRules.wolves(e), 2, "night of day %d" % day)
	WolfPackRules.refill(e, 8, 4)
	assert_eq(WolfPackRules.wolves(e), 4)


func test_the_ways_keep_clear_of_the_village_and_wander_round() -> void:
	var t: WolfPackTuning = _t()
	for loop: PackedVector2Array in t.territories:
		for i: int in range(loop.size()):
			var a: Vector2 = loop[i]
			var b: Vector2 = loop[(i + 1) % loop.size()]
			assert_true(WolfPackRules.on_ground(a, t), "%s on the built ground" % a)
			assert_true(Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length() >= t.roam_keepout_m, "%s %s" % [a, b])
	var state: Array[Dictionary] = []
	var again: Array[Dictionary] = []
	WolfPackRules.ensure(state, 3, 1, t)
	WolfPackRules.ensure(again, 3, 1, t)
	var rng: RandomNumberGenerator = WolfPackRules.seeded([1])
	var other: RandomNumberGenerator = WolfPackRules.seeded([1])
	var reached: int = 0
	for i: int in range(3000):
		if WolfPackRules.wander(state[1], t.territories[1], 1.0, rng):
			reached += 1
		WolfPackRules.wander(again[1], t.territories[1], 1.0, other)
		assert_true(WolfPackRules.place_of(state[1]).length() >= t.roam_keepout_m - 0.1)
	assert_true(reached > 20, "%d way points" % reached)
	assert_eq(state[1], again[1], "seeded alike twice")


func test_ways_off_lead_away_and_not_through_the_village() -> void:
	var t: WolfPackTuning = _t()
	for i: int in range(72):
		var from: Vector2 = Vector2.from_angle(TAU * i / 72.0) * 145.0
		var player: Vector2 = from * 1.15
		if not WolfPackRules.on_ground(from, t):
			continue
		for p: Vector2 in WolfPackRules.ways_off(from, player, t):
			assert_true(p.length() >= t.roam_keepout_m and p.distance_to(player) > from.distance_to(player))
			assert_true(Geometry2D.get_closest_point_to_segment(Vector2.ZERO, from, p).length() >= t.roam_keepout_m - 0.2, "%s to %s" % [from, p])
