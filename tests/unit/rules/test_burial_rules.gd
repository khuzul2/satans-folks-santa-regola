extends TestCase
## LOOK-5: which deaths bring a burial, when it is, who stands where, how many crosses stand and how far a head turns.

const SEEDS: int = 60


func after_each() -> void:
	BurialRules.forced = -1


func _deaths(day: int, kind: BurialRules.Kind) -> Dictionary[StringName, int]:
	var d: Dictionary[StringName, int] = {}
	BurialRules.record(d, day, kind)
	return d


func test_only_people_count() -> void:
	assert_eq(BurialRules.kind_of(&"en_villager#4"), BurialRules.Kind.VILLAGER)
	for id: StringName in [&"en_watchman#1", &"en_brigand", &"en_elite_brigand#2", &"en_zealot#9"]:
		assert_eq(BurialRules.kind_of(id), BurialRules.Kind.OTHER, String(id))
	for id: StringName in [&"en_wolf_timber#1", &"en_revived#1", &"en_struck#2", &"en_demon#1", &"en_shade#3", &"en_straw_man#1", &"en_dummy#1"]:
		assert_eq(BurialRules.kind_of(id), BurialRules.Kind.NONE, String(id))


func test_the_game_books_only_the_players_kills_and_saves_them() -> void:
	Game.new_game(3)
	Game.kill_npc(&"en_watchman#91", &"en_wolf_timber#1", 0)
	Game.kill_npc(&"en_wolf_timber#92", &"player", 0)
	assert_true(Game.state.valley.burial_days.is_empty(), "a wolf's kill and a dead wolf bring no burial")
	Game.kill_npc(&"en_brigand#93", &"player", 0)
	Game.kill_npc(&"en_villager#94", &"player", 0)
	Game.kill_npc(&"en_zealot#95", &"player", 0)
	assert_eq(BurialRules.kind_for(Game.state.valley.burial_days, Clock.day() + 1), BurialRules.Kind.VILLAGER, "a villager among the dead")
	var back: ValleyState = ValleyState.from_dict(Game.state.valley.to_dict())
	assert_eq(back.burial_days, Game.state.valley.burial_days)


func test_the_morning_after_and_only_then() -> void:
	var d: Dictionary[StringName, int] = _deaths(2, BurialRules.Kind.OTHER)
	assert_false(BurialRules.is_time(d, 2, 8.0), "not the same day")
	assert_false(BurialRules.is_time(d, 3, 6.4))
	assert_true(BurialRules.is_time(d, 3, 6.5))
	assert_true(BurialRules.is_time(d, 3, 9.4))
	assert_false(BurialRules.is_time(d, 3, 9.5))
	assert_false(BurialRules.is_time(d, 4, 8.0))


func test_one_cross_for_each_morning_up_to_six() -> void:
	var d: Dictionary[StringName, int] = _deaths(1, BurialRules.Kind.OTHER)
	BurialRules.record(d, 1, BurialRules.Kind.VILLAGER)
	assert_eq(BurialRules.crosses(d, 2, 8.0), 0, "while they stand at the grave")
	assert_eq(BurialRules.crosses(d, 2, 9.5), 1)
	assert_eq(BurialRules.crosses(d, 3, 2.0), 1, "the night of the next day")
	assert_eq(BurialRules.crosses(d, 2, 1.0), 1, "after midnight of that day")
	assert_eq(BurialRules.crosses(d, 9, 8.0), 1, "it stays")
	for day: int in range(2, 12):
		BurialRules.record(d, day, BurialRules.Kind.OTHER)
	assert_eq(BurialRules.crosses(d, 30, 8.0), BurialRules.MAX_CROSSES)


func test_the_same_morning_looks_the_same() -> void:
	var a: Array[BurialRules.Mourner] = BurialRules.plan(5, 3, BurialRules.Kind.VILLAGER)
	var b: Array[BurialRules.Mourner] = BurialRules.plan(5, 3, BurialRules.Kind.VILLAGER)
	var c: Array[BurialRules.Mourner] = BurialRules.plan(5, 4, BurialRules.Kind.VILLAGER)
	assert_eq(_text(a), _text(b))
	assert_ne(_text(a), _text(c))


func _text(plan: Array[BurialRules.Mourner]) -> String:
	var out: String = ""
	for m: BurialRules.Mourner in plan:
		out += "%d %s %s %d;" % [m.body, m.spot, m.pose, m.turn_order]
	return out


func test_counts_ring_clothes_and_poses() -> void:
	for seed_value: int in range(SEEDS):
		for kind: BurialRules.Kind in [BurialRules.Kind.VILLAGER, BurialRules.Kind.OTHER]:
			var plan: Array[BurialRules.Mourner] = BurialRules.plan(seed_value, 2, kind)
			var n: int = plan.size()
			if kind == BurialRules.Kind.VILLAGER:
				assert_true(n >= 7 and n <= 9, "villager: %d" % n)
			else:
				assert_true(n >= 4 and n <= 5, "other: %d" % n)
			var pale: int = 0
			var gaps: Array[float] = []
			var orders: Array[int] = []
			for i: int in range(n):
				var m: BurialRules.Mourner = plan[i]
				pale += 1 if BurialRules.PALE_BODIES.has(m.body) else 0
				orders.append(m.turn_order)
				var gap: float = BurialRules.edge_distance(m.spot)
				gaps.append(gap)
				assert_true(gap >= 1.29 and gap <= 2.21, "seed %d gap %.2f" % [seed_value, gap])
				assert_false(BurialRules.on_heap(m.spot), "seed %d stands on the heap" % seed_value)
				var angle: float = absf(rad_to_deg((m.spot - BurialRules.GRAVE_CENTRE).angle()))
				assert_true(angle > BurialRules.OPEN_HALF_DEG - 2.0, "seed %d stands on the path side: %.0f" % [seed_value, angle])
				if m.pose == BurialRules.POSE_MEN:
					assert_true(BurialRules.MEN.has(m.body), "hands joined only on a man")
				for j: int in range(i):
					assert_true(m.spot.distance_to(plan[j].spot) >= BurialRules.MIN_APART_M - 0.001, "seed %d too close" % seed_value)
			assert_true(pale >= 1, "seed %d: somebody wears pale linen" % seed_value)
			gaps.sort()
			assert_true(gaps[n - 1] - gaps[0] > 0.3, "seed %d: not all at the same distance" % seed_value)
			orders.sort()
			assert_eq(orders, range(n), "each turns in its own turn")


func test_heads_turn_no_further_than_sixty_and_not_from_behind() -> void:
	assert_almost(BurialRules.head_yaw_deg(20.0), 20.0)
	assert_almost(BurialRules.head_yaw_deg(95.0), 60.0)
	assert_almost(BurialRules.head_yaw_deg(-95.0), -60.0)
	assert_false(BurialRules.turns_at_all(150.0))
	assert_almost(BurialRules.head_yaw_deg(-150.0), 0.0)
	assert_almost(BurialRules.turn_delay_s(0, 8), 0.0)
	assert_almost(BurialRules.turn_delay_s(7, 8) + BurialRules.TURN_ONE_S, BurialRules.TURN_SPREAD_S)
