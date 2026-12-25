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


func test_one_cross_for_each_morning_and_after_three_no_more_burials() -> void:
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
	var full: Dictionary[StringName, int] = {}
	for day: int in range(1, 4):
		BurialRules.record(full, day, BurialRules.Kind.VILLAGER)
	assert_true(BurialRules.is_time(full, 4, 8.0), "the third")
	BurialRules.record(full, 4, BurialRules.Kind.VILLAGER)
	assert_false(BurialRules.is_time(full, 5, 8.0), "every plot is filled: no fourth")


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


func test_counts_places_clothes_and_poses_on_every_plot() -> void:
	for seed_value: int in range(SEEDS):
		for kind: BurialRules.Kind in [BurialRules.Kind.VILLAGER, BurialRules.Kind.OTHER]:
			var index: int = seed_value % BurialRules.PLOTS.size()
			var plot: Vector2 = BurialRules.PLOTS[index]
			var plan: Array[BurialRules.Mourner] = BurialRules.plan(seed_value, 2, kind, index)
			var n: int = plan.size()
			var at: String = "seed %d plot %d" % [seed_value, index]
			if kind == BurialRules.Kind.VILLAGER:
				assert_true(n >= 7 and n <= 9, "%s villager: %d" % [at, n])
			else:
				assert_true(n >= 4 and n <= 5, "%s other: %d" % [at, n])
			var pale: int = 0
			var gaps: Array[float] = []
			var orders: Array[int] = []
			var outside: int = 0                 # a crowded plot lets a few stand further out
			for i: int in range(n):
				var m: BurialRules.Mourner = plan[i]
				pale += 1 if BurialRules.PALE_BODIES.has(m.body) else 0
				orders.append(m.turn_order)
				var gap: float = BurialRules.edge_distance(m.spot, plot)
				gaps.append(gap)
				var off: Vector2 = m.spot - plot
				var behind_heap: bool = off.x >= BurialRules.BEHIND_HEAP_X.x
				assert_true(gap >= 0.59 and gap <= 3.5, "%s gap %.2f at %s" % [at, gap, off])
				outside += 1 if gap > BurialRules.RING_MAX_M + 0.01 and not behind_heap else 0
				assert_false(BurialRules.RIM.grow(BurialRules.FEET_M - 0.001).has_point(off), "%s stands on the rim at %s" % [at, off])
				assert_false(BurialRules.on_heap(m.spot, plot), "%s stands on the heap" % at)
				assert_false(off.x > 0.0 and absf(off.y) < BurialRules.PATH_HALF_M, "%s stands in the gap to the path" % at)
				for older: int in range(index):
					var grave: Rect2 = Rect2(BurialRules.PLOTS[older] + BurialRules.OLD_GRAVE.position, BurialRules.OLD_GRAVE.size)
					assert_false(grave.has_point(m.spot), "%s stands on an older grave" % at)
				if m.pose == BurialRules.POSE_MEN:
					assert_true(BurialRules.MEN.has(m.body), "hands joined only on a man")
				for j: int in range(i):
					var d: float = m.spot.distance_to(plan[j].spot)
					assert_true(d >= BurialRules.CROWDED_APART_M - 0.001, "%s too close" % at)
					if d < BurialRules.SIDE_BY_SIDE_M:
						assert_ne(m.body, plan[j].body, "%s twins side by side" % at)
			assert_true(outside <= 3, "%s: %d outside the ring" % [at, outside])
			assert_true(pale >= 1, "%s: somebody wears pale linen" % at)
			gaps.sort()
			assert_true(gaps[n - 1] - gaps[0] > 0.08, "%s: not all at the same distance %s" % [at, gaps])
			orders.sort()
			assert_eq(orders, range(n), "each turns in its own turn")


func test_nobody_stands_on_a_prop_of_the_churchyard() -> void:
	var props: Array[Rect2] = BurialDirector.props()
	assert_true(props.size() > 1, "the dressing's mounds and solid props are read")
	for seed_value: int in range(SEEDS):
		var index: int = seed_value % BurialRules.PLOTS.size()
		var mourners: Array[BurialRules.Mourner] = BurialRules.plan(seed_value, 2, BurialRules.Kind.VILLAGER, index, props)
		assert_true(mourners.size() >= 7, "seed %d plot %d: room for %d mourners only" % [seed_value, index, mourners.size()])
		for m: BurialRules.Mourner in mourners:
			for r: Rect2 in props:
				assert_false(r.has_point(m.spot), "seed %d plot %d stands on a prop at %s" % [seed_value, index, m.spot])


## The graves the builder lays (graves.json) are among the props: the foot of each cross and the middle and end of its mound.
func test_the_old_graves_are_read_from_the_builders_list() -> void:
	var props: Array[Rect2] = BurialDirector.props()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/graves.json"))
	var west: int = 0
	for entry: Variant in JsonUtil.get_array(data, "graves"):
		var g: Dictionary = entry
		var foot: Vector2 = Vector2(JsonUtil.get_float(g, "x"), JsonUtil.get_float(g, "z"))
		if foot.x >= 0.0:
			continue
		west += 1
		var yaw: float = deg_to_rad(JsonUtil.get_float(g, "yaw"))
		for along: float in [0.0, 1.15, 2.1]:
			var p: Vector2 = foot + Vector2(sin(yaw), cos(yaw)) * along
			assert_true(props.any(func(r: Rect2) -> bool: return r.has_point(p)), "the grave at %s is kept free at %s" % [foot, p])
	assert_true(west >= 5, "old graves on the burials' side (%d)" % west)
	assert_eq(BurialDirector.old_graves().size(), west)
	assert_false(props.any(func(r: Rect2) -> bool: return r.has_point(BurialRules.PLOTS[0])), "the first plot itself is free")


func test_the_plots_never_change_and_the_heap_spares_the_older_graves() -> void:
	var d: Dictionary[StringName, int] = _deaths(1, BurialRules.Kind.OTHER)
	BurialRules.record(d, 2, BurialRules.Kind.OTHER)
	assert_eq(BurialRules.burials_before(d, 2), 0)
	assert_eq(BurialRules.burials_before(d, 3), 1)
	assert_eq(BurialRules.burials_before(d, 9), 2)
	for i: int in range(BurialRules.PLOTS.size()):
		var heap: Rect2 = Rect2(BurialRules.PLOTS[i] + BurialRules.HEAP.position, BurialRules.HEAP.size)
		for older: int in range(i):
			var grave: Rect2 = Rect2(BurialRules.PLOTS[older] + BurialRules.OLD_GRAVE.position, BurialRules.OLD_GRAVE.size)
			assert_false(heap.intersects(grave), "plot %d's heap on grave %d" % [i + 1, older + 1])
		assert_false(heap.intersects(BurialDirector.COLUMN), "plot %d: the stone column is in the way" % (i + 1))


func test_heads_turn_a_little_and_the_shoulders_come_along() -> void:
	assert_almost(BurialRules.head_yaw_deg(20.0), 20.0)
	assert_almost(BurialRules.spine_yaw_deg(20.0), 0.0)
	assert_almost(BurialRules.head_yaw_deg(95.0), 35.0)
	assert_almost(BurialRules.spine_yaw_deg(95.0), 15.0)
	assert_almost(BurialRules.head_yaw_deg(-95.0, 3), -25.0)
	assert_almost(BurialRules.spine_yaw_deg(-95.0, 3), -15.0)
	assert_false(BurialRules.turns_at_all(150.0))
	assert_almost(BurialRules.head_yaw_deg(-150.0), 0.0)
	assert_almost(BurialRules.turn_delay_s(0, 8), 0.0)
	assert_almost(BurialRules.turn_delay_s(7, 8) + BurialRules.TURN_ONE_S, BurialRules.TURN_SPREAD_S)
