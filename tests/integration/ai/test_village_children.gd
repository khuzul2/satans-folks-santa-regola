class_name TestVillageChildren
extends TestCase
## plan-children, "Families" and "Their days", in the real village. The switch is on here (but for the test that proves it off);
## the whole day is tools/playtest/village_day -- --children=1.

const SPOT: Vector2 = Vector2(5.0, 9.0)
const AWAY: Vector3 = Vector3(600.0, 0.0, 9.0)
const BUILD_TICKS: int = 200
const WATCH_TICKS: int = 900
const NEVER: Array[String] = ["through_wall", "through_shut_door", "inside_solid", "under_ground", "fall_or_float", "two_in_one",
		"stall", "slow_door", "appeared_in_view", "gone_in_view", "door_open_at_night", "door_unlocked_at_night", "child_out_late",
		"little_alone"]
const HEIGHT_M: float = 1.8

var _tree: SceneTree
var _slice: VillageSlice
var _cam: Camera3D
var _tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning
var _children_was: bool = false


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_children_was = _tuning.children_present
	_tuning.children_present = true
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	if _slice != null:
		_slice.queue_free()
		_slice = null
	await _ticks(5)
	_tuning.children_present = _children_was
	Game.new_game(1)


func _ticks(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _village(hour: float) -> VillageDirector:
	_slice = VillageSlice.build(_tree.root, hour, SPOT)
	await _slice.settle()
	_cam = Camera3D.new()
	_slice.add_child(_cam)
	_cam.global_position = AWAY
	_cam.make_current()
	await _ticks(BUILD_TICKS)
	return _slice.director


## Without a world: the director over the content's places.
func _director() -> VillageDirector:
	var d: VillageDirector = VillageDirector.new()
	_tree.root.add_child(d)
	return d


func _state(d: VillageDirector) -> Dictionary[StringName, String]:
	var out: Dictionary[StringName, String] = {}
	for p: VillageDirector.Person in d._people:
		if p.child:
			continue
		var legs: PackedStringArray = []
		for leg: ScheduleRules.Leg in p.day:
			legs.append("%s>%s@%.2f+%.2f" % [leg.from_place, leg.to_place, leg.depart_s, leg.travel_s])
		out[p.id] = "%s %d %.4f %s" % [p.home, d.look_of(p.id), p.speed, ",".join(legs)]
	return out


## Off is the village of 66; on adds fifteen who walk and three in arms and leaves every grown person's day, body and pace.
func test_the_switch() -> void:
	for world_seed: int in [1, 7]:
		_tuning.children_present = false
		Game.new_game(world_seed)
		var off: VillageDirector = _director()
		assert_eq(off.people().size(), 66)
		assert_true(off.infants().is_empty())
		assert_eq(off._people.size(), 66)
		var was: Dictionary[StringName, String] = _state(off)
		off.free()
		_tuning.children_present = true
		var on: VillageDirector = _director()
		assert_eq(on.people().size(), 81)
		assert_eq(on.infants().size(), 3)
		assert_eq(_state(on), was, "seed %d" % world_seed)
		on.free()


## The parent is a living grown person of the house; then another; then the kin household's; then nobody.
func test_parents_in_every_seed_and_after_deaths() -> void:
	for world_seed: int in range(1, 9):
		Game.new_game(world_seed)
		var d: VillageDirector = _director()
		for id: StringName in d.people() + d.infants():
			var p: VillageDirector.Person = d._person(id)
			if p != null and not p.child:
				assert_eq(d.parent_of(id), &"", String(id))
				continue
			var home: StringName = p.own_home if p != null else d.infant_home(id).id
			var grown: VillageDirector.Person = d._person(d.parent_of(id))
			assert_not_null(grown, "%s has a parent" % id)
			assert_false(grown.child, String(id))
			assert_false(grown.watch, String(id))
			assert_eq(VillageChildren.house_of(grown.home), VillageChildren.house_of(home), String(id))
		d.free()
	Game.new_game(1)
	var d: VillageDirector = _director()
	var little: StringName = &"amb_59"                       # five, of house_3
	var tried: Array[StringName] = []
	var houses: Array[String] = []
	while d.parent_of(little) != &"":
		var parent: StringName = d.parent_of(little)
		assert_false(tried.has(parent), "another one")
		tried.append(parent)
		var house: String = VillageChildren.house_of(d._person(parent).home)
		if not houses.has(house):
			houses.append(house)
		Game.kill_npc(parent, &"", 0)
		d._on_actor_died(parent, &"", 0)
		var now: StringName = d.parent_of(little)
		if now != &"":
			assert_eq(VillageChildren.house_of(d._person(little).home), VillageChildren.house_of(d._person(now).home), "taken in")
	assert_eq(houses, ["house_3", "house_2"] as Array[String], "the own house first, then the kin")
	assert_eq(VillageChildren.house_of(d._person(little).home), "house_3", "nobody left: their own roof")
	d.free()


## Every way of a child's day is baked, begins where the one before ends, and by the pure rule nobody under 13 is out from
## Vespers, no child from 20:00, in any of eight valleys; also with the parents dead and the child taken in.
func test_their_days_by_the_rule() -> void:
	var clock: ClockTuning = Clock.tuning
	var routes: VillageRoutes = load(VillageRoutes.PATH) as VillageRoutes
	for world_seed: int in range(1, 9):
		Game.new_game(world_seed)
		var d: VillageDirector = _director()
		if world_seed > 6:                                   # every child's parent gone, once or twice over
			for round_n: int in range(world_seed - 6):
				for p: VillageDirector.Person in d.children.kids:
					var parent: StringName = d.parent_of(p.id)
					if parent != &"" and Game.npc(parent).alive:
						Game.kill_npc(parent, &"", 0)
						d._on_actor_died(parent, &"", 0)
		var bad: Array[String] = []
		for p: VillageDirector.Person in d.children.kids:
			for i: int in range(p.day.size()):
				var leg: ScheduleRules.Leg = p.day[i]
				if leg.from_place != leg.to_place and routes.points(leg.from_place, leg.to_place).size() < 2:
					bad.append("%s: no route %s>%s" % [p.id, leg.from_place, leg.to_place])
				if leg.from_place != p.day[(i - 1 + p.day.size()) % p.day.size()].to_place:
					bad.append("%s: %s does not follow" % [p.id, leg.from_place])
			var h: float = 18.0
			while h < 24.0 + 5.0:                           # from 05:00 the early walk to Mass may set out
				var late: bool = h >= 20.0 or (p.age < 13 and h >= 18.0)
				var slot: PlaceSlot = ScheduleRules.slot_at(p.day, ClockRules.seconds_of_hour(fposmod(h, 24.0), clock), clock.cycle_real_s)
				if late and not (slot.from_place == slot.to_place and slot.to_place == p.home):
					bad.append("%s age %d out at %.2f: %s>%s" % [p.id, p.age, fposmod(h, 24.0), slot.from_place, slot.to_place])
					break
				h += 0.05
		assert_true(bad.is_empty(), "seed %d: %s" % [world_seed, str(bad.slice(0, 12))])
		d.free()


## Their bodies in the real village: small, with capsule and pace to match, their parent's side or their door, nothing of
## a grown person's work; and no crossing, no two in one, no stall.
func test_the_children_about_the_village() -> void:
	var d: VillageDirector = await _village(8.0)
	var probe: VillageProbe = VillageProbe.new(_slice)
	var sizes: Dictionary[StringName, int] = {}
	for hour: float in [8.0, 10.5, 15.6, 17.0]:
		_cam.global_position = AWAY
		Clock.set_hour(hour)
		await _ticks(BUILD_TICKS)
		probe.tracks.clear()
		Engine.time_scale = 2.0
		for i: int in range(WATCH_TICKS):
			await _tree.physics_frame
			probe.sample(2.0 / 60.0)
			if i % 60 == 0:
				for p: VillageDirector.Person in d.children.kids:
					if not is_instance_valid(p.body) or p.body.animator == null:
						continue
					var k: float = d.children.scale_of(p.age)
					sizes[p.wear.body] = sizes.get(p.wear.body, 0) + 1
					assert_true(p.body.is_child(), String(p.id))
					var capsule: CapsuleShape3D = (p.body.get_node("Body") as CollisionShape3D).shape as CapsuleShape3D
					var tall: float = HEIGHT_M * VillageLooks.size_of(p.wear.body).y / VillageLooks.HEAD_REF_M * k
					assert_almost(capsule.height, tall, 0.001)
					assert_almost(p.body.model_root.scale.y, k, 0.001)
					assert_almost((p.body.get_node("Body") as CollisionShape3D).position.y, tall * 0.5, 0.001)
		Engine.time_scale = 1.0
	# only what a child is part of: the grown alone are test_village_day_real's and the whole day's
	var ids: Array[String] = []
	for p: VillageDirector.Person in d.children.kids:
		ids.append(String(p.id))
	for kind: String in NEVER:
		var lines: Array = probe.log_lines.get(kind, [])
		var theirs: Array = lines.filter(func(line: String) -> bool:
			return kind.begins_with("door_") or ids.any(func(id: String) -> bool: return line.contains(id)))
		assert_true(theirs.is_empty(), "%s: %s" % [kind, str(theirs)])
	assert_true(sizes.size() >= 4, str(sizes))
	assert_true(probe.beside_n > 0 and probe.beside_max < VillageProbe.REACH_M, "beside %d max %.2f" % [probe.beside_n, probe.beside_max])


## From Shadow 3 nobody under 13 is out without a grown person.
func test_an_evil_time_keeps_them_in() -> void:
	var d: VillageDirector = await _village(10.5)
	Game.state.run.shadow_start = 3
	await _ticks(20)
	for p: VillageDirector.Person in d.children.kids:
		var out: bool = p.slot.from_place != p.slot.to_place or p.slot.to_place != p.home
		assert_true(p.age >= 13 or not out or p.with_parent, "%s age %d %s>%s" % [p.id, p.age, p.slot.from_place, p.slot.to_place])


## A dead child stays dead over a save; a child's body comes back small; a save that never knew children loads with all alive.
func test_saves_with_and_without_children() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/golden/saves/village_24_people.json"))
	var old: GameState = GameState.from_dict(golden)
	Game.state = old
	var d: VillageDirector = _director()
	for p: VillageDirector.Person in d.children.kids:
		assert_false(p.dead, String(p.id))
	assert_eq(d.infants().size(), 3)
	d.free()
	Game.new_game(1)
	Settings.children_can_be_harmed = true            # else nobody can kill them
	Game.kill_npc(&"amb_57", &"player", 0)
	Settings.children_can_be_harmed = false
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	Game.new_game(5)
	Game.state = GameState.from_dict(saved)
	d = _director()
	assert_false(d.people().has(&"amb_57"))
	assert_eq(d.people().size(), 80)
	var body: CombatActor = d.remake_body(&"amb_57", Vector3.ZERO)
	assert_not_null(body)
	assert_almost(body.model_root.scale.y, d.children.scale_of(8), 0.001)
	assert_eq(body.model_root.scene_file_path.get_file(), "en_child_g2.glb")
	d.free()


## Somebody with a body who is walking a long way and has most of it before them.
func _walker(d: VillageDirector) -> VillageDirector.Person:
	for p: VillageDirector.Person in d._people:
		if is_instance_valid(p.body) and p.slot.from_place != p.slot.to_place and p.phase == VillageDirector.Phase.OUT \
				and p.in_m - p.walked_m > 40.0:
			return p
	return null


## Out alone when the evil time comes, or kept in by a flag: they walk home from where they stand, through their door.
func test_children_sent_home_get_there() -> void:
	var d: VillageDirector = await _village(15.6)
	var sent: Array[VillageDirector.Person] = []
	for p: VillageDirector.Person in d.children.kids:
		var alone: bool = not p.with_parent and is_instance_valid(p.body)
		if alone and p.age < 13:
			sent.append(p)
		elif alone:                                     # the older ones by the flag
			Game.set_flag(ScheduleRules.stay_home_flag(p.id))
			sent.append(p)
	assert_true(sent.size() >= 4, "out: %d" % sent.size())
	Game.state.run.shadow_start = 3
	Engine.time_scale = 4.0
	var left: Array[String] = []
	for i: int in range(120):
		await _ticks(30)
		left.clear()
		for p: VillageDirector.Person in sent:
			if not d.is_indoors(p.id):
				left.append("%s %.0f m" % [p.id, d._flat(d.position_of(p.id), d.home_of(p.id).outside)])
		if left.is_empty():
			break
	Engine.time_scale = 1.0
	assert_true(left.is_empty(), "not home: %s" % str(left))


## A death changes nothing for a child whose own parent and home it leaves as they were.
func test_a_death_elsewhere_leaves_a_childs_way_alone() -> void:
	var d: VillageDirector = _director()
	var child: VillageDirector.Person = d._person(&"amb_59")
	var other: VillageDirector.Person = null
	for p: VillageDirector.Person in d._people:
		if not p.child and VillageChildren.house_of(p.home) != VillageChildren.house_of(child.home):
			other = p
			break
	child.from_id = &"a"
	child.to_id = &"b"
	child.with_parent = true
	Game.kill_npc(other.id, &"", 0)
	d._on_actor_died(other.id, &"", 0)
	assert_eq(child.from_id, &"a")
	assert_eq(child.to_id, &"b")
	assert_true(child.with_parent)
	var parent: StringName = d.parent_of(child.id)
	Game.kill_npc(parent, &"", 0)
	d._on_actor_died(parent, &"", 0)
	assert_false(child.with_parent, "their own parent: they are with them no more")
	d.free()


## After a flight, and after being kept at home and let out again, the way is taken up where the body is.
func test_after_a_flight_nobody_walks_back() -> void:
	var d: VillageDirector = await _village(16.15)
	var p: VillageDirector.Person = _walker(d)
	assert_not_null(p)
	if p == null:
		return
	var way: PackedVector3Array = p.way
	for kept: bool in [false, true]:
		var at: float = p.walked_m + 15.0
		var there: Vector3 = ScheduleRules.point_along(way, at) + Vector3.UP * 0.05
		_slice.put_player(Vector2(there.x + 2.0, there.z), 0.0)     # near: a full body
		await _ticks(30)
		if kept:
			Game.set_flag(ScheduleRules.stay_home_flag(p.id))
		else:
			p.brain.routine_paused = true
		await _ticks(8)                                             # (a light one's day is read every sixth tick)
		p.body.global_position = there                              # they ran on
		if kept:
			Game.set_flag(ScheduleRules.stay_home_flag(p.id), false)
		else:
			p.brain.routine_paused = false
		await _ticks(10)
		assert_true(p.walked_m > at - 2.0, "kept %s: at %.1f m of the way, not %.1f m" % [kept, p.walked_m, at])


func test_a_childs_parent_is_the_directors() -> void:
	var d: VillageDirector = _director()
	assert_ne(d.parent_of(&"amb_59"), &"")
	assert_eq(VillageKin.nearest_parent(&"amb_59", Vector3.ZERO), d.parent_of(&"amb_59"))
	d.free()


## The roster is in name order, whatever order the content holds the names in.
func test_the_roster_does_not_follow_the_load_order() -> void:
	var d: VillageDirector = _director()
	var grown: Array[String] = []
	var kids: Array[String] = []
	for p: VillageDirector.Person in d._people:
		(kids if p.child else grown).append(String(p.id))
	d.free()
	for list: Array[String] in [grown, kids]:
		var sorted: Array[String] = list.duplicate()
		sorted.sort()
		assert_eq(list, sorted)
