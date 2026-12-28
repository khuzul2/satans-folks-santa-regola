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
	assert_false(BurialRules.is_time(d, 3, 4.9), "the night before")
	assert_true(BurialRules.is_time(d, 3, 5.0), "the dead laid out, the diggers set out")
	assert_true(BurialRules.is_time(d, 3, 11.4))
	assert_false(BurialRules.is_time(d, 3, 11.5), "all over before Sext")
	assert_false(BurialRules.is_time(d, 4, 8.0))


func test_one_cross_for_each_morning_and_sixteen_graves() -> void:
	var d: Dictionary[StringName, int] = _deaths(1, BurialRules.Kind.OTHER)
	BurialRules.record(d, 1, BurialRules.Kind.VILLAGER)
	assert_eq(BurialRules.crosses(d, 2, 8.0), 0, "while they stand at the grave")
	assert_eq(BurialRules.crosses(d, 2, 10.6), 1, "filled")
	assert_eq(BurialRules.crosses(d, 3, 2.0), 1, "the night of the next day")
	assert_eq(BurialRules.crosses(d, 2, 1.0), 1, "after midnight of that day")
	assert_eq(BurialRules.crosses(d, 9, 8.0), 1, "it stays")
	for day: int in range(2, 30):
		BurialRules.record(d, day, BurialRules.Kind.OTHER)
	assert_eq(BurialRules.crosses(d, 60, 8.0), 16)
	assert_true(BurialRules.is_time(d, 30, 8.0), "with every plot filled the common grave still takes them")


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
		west += 1
		var yaw: float = deg_to_rad(JsonUtil.get_float(g, "yaw"))
		for along: float in [0.0, 1.15, 2.1]:
			var p: Vector2 = foot + Vector2(sin(yaw), cos(yaw)) * along
			assert_true(props.any(func(r: Rect2) -> bool: return r.has_point(p)), "the grave at %s is kept free at %s" % [foot, p])
	assert_true(west >= 25, "all the old graves of the yard (%d)" % west)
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


func _counts(deaths: Dictionary[StringName, int], counts: Dictionary[StringName, int], day: int, n: int) -> void:
	for i: int in range(n):
		BurialRules.count_death(deaths, counts, day, BurialRules.Kind.VILLAGER)
		BurialRules.record(deaths, day, BurialRules.Kind.VILLAGER)


func test_the_game_counts_the_dead_of_each_day_and_an_old_save_reads_one() -> void:
	Game.new_game(4)
	for i: int in range(3):
		Game.kill_npc(StringName("en_villager#%d" % (600 + i)), &"player", 0)
	Game.kill_npc(&"en_wolf_timber#1", &"player", 0)
	var day: int = Clock.day()
	assert_eq(BurialRules.count_on(Game.state.valley.burial_days, Game.state.valley.burial_counts, day), 3)
	var back: ValleyState = ValleyState.from_dict(Game.state.valley.to_dict())
	assert_eq(back.burial_counts, Game.state.valley.burial_counts)
	var old: Dictionary = Game.state.valley.to_dict()
	old.erase("burial_counts")
	back = ValleyState.from_dict(old)
	assert_eq(BurialRules.count_on(back.burial_days, back.burial_counts, day), 1, "one a day")
	assert_eq(BurialRules.count_on(back.burial_days, back.burial_counts, day + 1), 0)
	Game.state.valley.burial_counts.clear()
	Game.kill_npc(&"en_villager#610", &"player", 0)
	assert_eq(BurialRules.count_on(Game.state.valley.burial_days, Game.state.valley.burial_counts, day), 2, "old save, then one more")


func test_one_has_a_grave_and_the_rest_go_to_the_common_grave() -> void:
	var d: Dictionary[StringName, int] = {}
	var c: Dictionary[StringName, int] = {}
	_counts(d, c, 1, 1)
	_counts(d, c, 2, 3)
	_counts(d, c, 3, 8)
	var f: BurialRules.Facts = BurialRules.facts(d, c, 2)
	assert_eq([f.grave, f.extras, f.common_before, f.common_existed], [0, 0, 0, false])
	f = BurialRules.facts(d, c, 3)
	assert_eq([f.grave, f.extras, f.common_before], [1, 2, 0], "the second day, within the first three graves too")
	f = BurialRules.facts(d, c, 4)
	assert_eq([f.grave, f.extras, f.common_before, f.common_existed], [2, 7, 2, true])
	for day: int in range(4, 20):
		_counts(d, c, day, 1)
	f = BurialRules.facts(d, c, 16 + 1)
	assert_eq(f.grave, 15, "the sixteenth grave")
	f = BurialRules.facts(d, c, 16 + 2)
	assert_eq([f.grave, f.extras], [-1, 1], "all sixteen are taken: into the common grave")


func test_digging_burial_and_filling_go_by_the_hour() -> void:
	var t: BurialTuning = BurialRules.tuning()
	for g: int in range(3):
		assert_eq(BurialRules.pit_depth(g, 6.0), 1.0, "the three of old are open in the morning")
	assert_eq(BurialRules.pit_depth(3, t.dig_start_hour), 0.0)
	var last: float = 0.0
	for k: int in range(1, 27):
		var depth: float = BurialRules.pit_depth(3, 6.4 + 0.1 * float(k))
		assert_true(depth >= last, "only deeper")
		last = depth
	assert_eq(last, 1.0, "done at nine")
	assert_almost(BurialRules.pit_depth(3, lerpf(t.dig_start_hour, t.dig_end_hour, 0.5)), 0.35, 0.001, "knee deep half way")
	assert_eq(BurialRules.pit_fill(t.mourners_leave_hour), 0.0)
	assert_eq(BurialRules.pit_fill(t.filled_hour), 1.0)
	assert_false(BurialRules.lowered(9.8))
	assert_true(BurialRules.lowered(10.0))


func test_the_common_grave_fills_one_after_another_and_never_closes() -> void:
	var d: Dictionary[StringName, int] = {}
	var c: Dictionary[StringName, int] = {}
	_counts(d, c, 1, 9)
	var f: BurialRules.Facts = BurialRules.facts(d, c, 2)      # its first morning: dug at once, before Mass
	assert_eq(BurialRules.common_depth(f, 6.0), 0.0)
	assert_eq(BurialRules.common_depth(f, 9.0), 1.0)
	assert_eq(BurialRules.common_dead(f, 10.6), 0)
	var seen: Array[int] = []
	for k: int in range(91):
		var n: int = BurialRules.common_dead(f, 10.6 + 0.01 * float(k))
		if seen.is_empty() or seen[seen.size() - 1] != n:
			seen.append(n)
	assert_eq(seen, [0, 1, 2, 3, 4, 8], "four with somebody looking, the rest at the end")
	assert_true(BurialRules.second_pair(f), "eight for the common grave: two more come for it")
	assert_eq(BurialRules.common_earth(f, 11.0), 0.0)
	assert_eq(BurialRules.common_earth(f, 11.5), 1.0)
	_counts(d, c, 2, 2)
	f = BurialRules.facts(d, c, 3)
	assert_eq(BurialRules.common_depth(f, 6.0), 1.0, "open for good")
	assert_eq(BurialRules.common_dead(f, 10.6), 8)
	assert_eq(BurialRules.common_dead(f, 11.5), 9)


func _cand(id: StringName, male: bool, house: StringName = &"h") -> BurialRules.Candidate:
	var out: BurialRules.Candidate = BurialRules.Candidate.new()
	out.id = id
	out.male = male
	out.house = house
	return out


func test_who_digs() -> void:
	var all: Array[BurialRules.Candidate] = [_cand(&"a", true, &"mourning"), _cand(&"b", true), _cand(&"c", true), _cand(&"w", false)]
	for bad: StringName in [&"named", &"child", &"mother", &"watch"]:
		var x: BurialRules.Candidate = _cand(bad, true)
		x.named = bad == &"named"
		x.grown = bad != &"child"
		x.mother = bad == &"mother"
		x.watch = bad == &"watch"
		all.append(x)
	var dead: Array[StringName] = [&"mourning"]
	for seed_value: int in range(30):
		var order: Array[StringName] = BurialRules.choose_diggers(all, dead, seed_value, 3)
		assert_eq(order.size(), 3, "men only, and no named, child, mother or watchman")
		assert_false(order.has(&"w"))
		assert_eq(order[2], &"a", "the mourning house last")
		assert_eq(order, BurialRules.choose_diggers(all, dead, seed_value, 3), "the same for the same save and day")
	var women: Array[BurialRules.Candidate] = [_cand(&"w", false), _cand(&"v", false)]
	assert_eq(BurialRules.choose_diggers(women, dead, 1, 1).size(), 2, "women where there is no man")
	assert_eq(BurialRules.choose_diggers([_cand(&"b", true), _cand(&"w", false)] as Array[BurialRules.Candidate], dead, 1, 1), [&"b"] as Array[StringName], "one digger")
	assert_eq(BurialRules.choose_diggers([] as Array[BurialRules.Candidate], dead, 1, 1).size(), 0)


func test_the_sixteen_graves_lie_apart_and_inside_the_yard() -> void:
	var t: BurialTuning = BurialRules.tuning()
	assert_eq(t.later_sites.size(), 13)
	var pits: Array[Rect2] = []
	for k: int in range(t.plots):
		var s: BurialRules.Site = BurialRules.site(k)
		var pit: Rect2 = BurialRules.old_ground(s)
		for other: Rect2 in pits:
			assert_false(other.grow(-0.02).intersects(Rect2(s.at - Vector2(0.45, 0.9), Vector2(0.9, 1.8))), "grave %d on an older one" % k)
		if not s.old:
			assert_true(t.yard.has_point(s.at), "grave %d inside the yard" % k)
			assert_false(t.nave.grow(0.3).has_point(s.at), "grave %d in the church" % k)
		pits.append(pit)
	var c: BurialRules.Site = BurialRules.common_site()
	var common: Rect2 = Rect2(c.at - Vector2(2.3, 1.2), Vector2(4.6, 2.4))
	assert_true(t.yard.encloses(common), "the common grave inside the yard")
	for k: int in range(t.plots):
		assert_false(common.intersects(pits[k]), "grave %d and the common grave" % k)


func test_every_grave_has_room_for_its_mourners() -> void:
	var props: Array[Rect2] = BurialDirector.props()
	var olds: Array[Rect2] = BurialDirector.old_graves()
	for k: int in range(-1, BurialRules.tuning().plots):
		for seed_value: int in range(10):
			var plan: Array[BurialRules.Mourner] = BurialRules.plan(seed_value, 2, BurialRules.Kind.VILLAGER, k, props)
			assert_true(plan.size() >= (7 if k >= 3 else 5), "grave %d seed %d: %d" % [k, seed_value, plan.size()])
			for m: BurialRules.Mourner in plan:
				assert_false(olds.any(func(r: Rect2) -> bool: return r.has_point(m.spot)), "grave %d: a mourner on an old grave at %s" % [k, m.spot])


## ...and nobody who digs stands in an old cross or mound, at graves 4 to 12 (the last four fill a full yard: there one may).
func test_the_diggers_stand_clear_of_the_old_graves() -> void:
	var olds: Array[Rect2] = BurialDirector.old_graves()
	for k: int in range(3, 12):
		var s: BurialRules.Site = BurialRules.site(k)
		var spots: Array[Vector2] = [BurialCrew.REST_A, BurialCrew.REST_B, Vector2(-1.15, -0.6), Vector2(-1.15, 0.6)]
		for stand: Vector3 in GravePit.STANDS.values():
			spots.append(Vector2(stand.x, stand.y))
		for spot: Vector2 in spots:
			var at: Vector2 = s.to_yard(spot)
			assert_false(olds.any(func(r: Rect2) -> bool: return r.has_point(at)), "grave %d: a digger in an old grave at %s" % [k + 1, spot])


func test_a_walk_goes_round_an_open_pit() -> void:
	var rect: Rect2 = Rect2(-1.0, -1.0, 2.0, 2.0)
	var way: PackedVector2Array = BurialRules.around(PackedVector2Array([Vector2(-4.0, 0.2), Vector2(4.0, 0.2)]), [rect] as Array[Rect2])
	assert_true(way.size() > 2)
	for i: int in range(way.size() - 1):
		assert_false(BurialRules.crosses_rect(way[i], way[i + 1], rect), "leg %d through the pit" % i)
	var clear: PackedVector2Array = PackedVector2Array([Vector2(-4.0, 3.0), Vector2(4.0, 3.0)])
	assert_eq(BurialRules.around(clear, [rect] as Array[Rect2]), clear)
