class_name TestVillageDayReal
extends TestCase
## M3-06, M3-09: the village day in the real world (streamed slice, places, routes), at the hours that matter. The whole day is
## tools/playtest/village_day. The player stands by the square, a camera far off unless a test says otherwise.

const SPOT: Vector2 = Vector2(5.0, 9.0)
const AWAY: Vector3 = Vector3(600.0, 0.0, 9.0)
const BUILD_TICKS: int = 200
const LATE_TICKS: int = 1800            # the last one is home well before
const WATCH_TICKS: int = 600
const SET_DOWN_M: float = 2.0
const JUMP_M: float = 0.35              # in one tick (one out of view is moved every sixth: 0.3 m at a run of the walk clip)
const APART_M: float = 0.7
const TOGETHER_S: float = 1.5
const MUST_OVER: int = 6                # full bodies past the limit that only MUST cases may make (architecture.md 7)
const OVER_TICKS: int = 30                # ...and for no longer than this in half a minute of killing
const OLD_SAVE: String = "res://tests/golden/saves/village_24_people.json"
const NEVER: Array[String] = ["through_wall", "through_shut_door", "inside_solid", "under_ground", "fall_or_float", "two_in_one",
		"stall", "slow_door", "appeared_in_view", "gone_in_view", "door_open_at_night", "door_unlocked_at_night"]

var _tree: SceneTree
var _slice: VillageSlice
var _cam: Camera3D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	if _slice != null:
		_slice.queue_free()
		_slice = null
	await _ticks(5)
	Game.new_game(1)


func _ticks(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _village(hour: float) -> void:
	_slice = VillageSlice.build(_tree.root, hour, SPOT)
	await _slice.settle()
	_cam = Camera3D.new()
	_slice.add_child(_cam)
	_cam.global_position = AWAY
	_cam.make_current()


## The clock is set with nobody looking; everybody out of doors must then be where the rule has them.
func _set_hour(hour: float) -> void:
	_cam.global_position = AWAY
	Clock.set_hour(hour)
	await _ticks(BUILD_TICKS)
	var wrong: Array[String] = []
	for id: StringName in _slice.director.people():
		var body: CombatActor = _slice.director.body_of(id)
		if body == null or _slice.director.at_door(id):
			continue
		var rule: Vector3 = _slice.director.rule_position(id)
		var gap: float = Vector2(body.global_position.x - rule.x, body.global_position.z - rule.z).length()
		var slot: PlaceSlot = _slice.director.slot_of(id)
		if gap > SET_DOWN_M and slot.from_place == slot.to_place:
			wrong.append("%s %.1f m from %s" % [id, gap, slot.to_place])
	assert_true(wrong.is_empty(), "set down at %.1f: %s" % [hour, str(wrong)])


func test_the_real_village_at_the_hours_that_matter() -> void:
	await _village(7.0)
	var probe: VillageProbe = VillageProbe.new(_slice)
	var most: int = 0
	for hour: float in [7.0, 9.0, 12.0, 18.0]:
		await _set_hour(hour)
		probe.tracks.clear()
		Engine.time_scale = 2.0
		for i: int in range(WATCH_TICKS):
			await _tree.physics_frame
			probe.sample(2.0 / 60.0)
		Engine.time_scale = 1.0
		most = maxi(most, probe.most_bodies)
	for kind: String in NEVER:
		assert_false(probe.issues.has(kind), "%s: %s" % [kind, str(probe.log_lines.get(kind, []))])
	assert_true(most >= 18, "%d bodies at most" % most)


## After Vespers and by night: the doors shut and locked, only the watch, the innkeeper and the drinkers out.
func test_the_night_is_the_watch_s() -> void:
	await _village(23.6)
	await _set_hour(2.0)
	var probe: VillageProbe = VillageProbe.new(_slice)
	probe.doors_at_night()
	assert_true(probe.issues.is_empty(), str(probe.log_lines))
	var watch: int = 0
	for id: StringName in _slice.director.people():
		if _slice.director.body_of(id) != null and _slice.director.look_of(id) >= 0:
			assert_eq(id, &"npc_innkeeper", "%s is out at night" % id)
		elif _slice.director.body_of(id) != null:
			watch += 1
	assert_eq(watch, 2, "two on duty")


## Somebody coming home late is in their doorway when the clock is set (one sleeps): the door is shut behind them.
func test_a_door_does_not_stay_open_when_the_clock_is_set() -> void:
	await _village(21.6)
	var door: Door = null
	Engine.time_scale = 2.0
	for i: int in range(LATE_TICKS * 2):
		await _ticks(1)
		for id: StringName in _slice.director.people():
			var p: VillageDirector.Person = _slice.director._by_id[id]
			if p.phase == VillageDirector.Phase.ENTER_STEP and p.door != &"door_inn_front" and _slice.director.door_of(p.door).is_open():
				door = _slice.director.door_of(p.door)
				break
		if door != null:
			break
	Engine.time_scale = 1.0
	assert_not_null(door, "somebody comes home")
	await _set_hour(2.0)
	var probe: VillageProbe = VillageProbe.new(_slice)
	probe.doors_at_night()
	assert_true(door.state() != Enums.DoorState.OPEN, "%s is shut" % door.door_id)
	assert_false(probe.issues.has("door_open_at_night"), str(probe.log_lines.get("door_open_at_night", [])))


func test_some_guests_sit_on_the_inn_benches_in_the_evening() -> void:
	await _village(19.0)
	await _set_hour(19.0)
	Engine.time_scale = 2.0
	await _ticks(WATCH_TICKS * 2)
	Engine.time_scale = 1.0
	var seated: int = 0
	for id: StringName in _slice.director.people():
		var body: CombatActor = _slice.director.body_of(id)
		if body != null and body.seated:
			seated += 1
	assert_true(seated >= 2, "%d seated" % seated)
	var far_bench: int = 0
	for id: StringName in _slice.director.people():                   # whoever has a bench has reached it: none goes to and fro
		var p: VillageDirector.Person = _slice.director._by_id[id]
		if p.body != null and p.slot.to_place == &"plc_inn_common" and p.slot.from_place == p.slot.to_place and p.spot < 4:
			assert_eq(p.seat, p.spot, "%s is on bench %d" % [id, p.spot])
			far_bench += 1
	assert_true(far_bench >= 2, "%d for the benches" % far_bench)
	var room: PlaceDef = _slice.director._places[&"plc_inn_common"]
	_slice.director._spot_cache.clear()                               # whoever is asked for first: the counter shares the floor
	_slice.director._spots(_slice.director._places[&"plc_inn_counter"])
	var spots: PackedVector3Array = _slice.director._spots(room)
	assert_eq(spots.size(), 8, "room for eight")
	for id: StringName in _slice.director._places:              # every place holds the number it says: nobody shares a spot
		var place: PlaceDef = _slice.director._places[id]
		if place.room_for > 1:
			assert_true(_slice.director._spots(place).size() >= place.room_for, "%s: %d of %d" % [id, _slice.director._spots(place).size(), place.room_for])
	var door: Door = _slice.director.door_of(room.door_id)
	for at: Vector3 in spots:
		assert_true(_slice.director._behind(at, door, room.position, room.position), "%s is in the room" % at)


## Every tick of every light body, through the hours at which people set out from where they stand (a way starts at the middle of a
## place, one stands beside it): no step is a jump. Then: walkers do not go one inside another.
func test_no_jump_of_a_light_body_and_room_between_walkers() -> void:
	await _village(8.85)
	_slice.put_player(Vector2(8.0, 22.0), 0.0)
	var d: VillageDirector = _slice.director
	var set_out_light: int = 0
	var jumps: Array[String] = []
	var together: Array[String] = []
	for window: Vector2 in [Vector2(8.85, 25.0), Vector2(13.2, 40.0), Vector2(18.0, 20.0)]:
		await _set_hour(window.x)
		var last: Dictionary[StringName, Vector3] = {}
		var from: Dictionary[StringName, StringName] = {}
		var close: Dictionary[String, float] = {}
		for t: int in range(int(window.y * 60.0)):
			await _tree.physics_frame
			var walkers: Array[StringName] = []
			for id: StringName in d.people():
				var body: CombatActor = d.body_of(id)
				if body == null:
					last.erase(id)
					continue
				var at: Vector3 = body.global_position
				var slot: PlaceSlot = d.slot_of(id)
				if slot.from_place != slot.to_place and not d.at_door(id):
					walkers.append(id)
				if not d.is_light(id):
					last.erase(id)
					continue
				if last.has(id):
					var step: float = Vector2(at.x - last[id].x, at.z - last[id].z).length()
					if step > JUMP_M:
						jumps.append("%s %.2f at %s" % [id, step, VillageProbe.clock_text()])
					if slot.from_place != slot.to_place and from[id] != slot.to_place:
						set_out_light += 1
				last[id] = at
				from[id] = slot.to_place
			var near: Dictionary[String, float] = {}
			for i: int in range(walkers.size()):
				for k: int in range(i + 1, walkers.size()):
					var gap: Vector3 = d.body_of(walkers[i]).global_position - d.body_of(walkers[k]).global_position
					if Vector2(gap.x, gap.z).length() >= APART_M:
						continue
					var key: String = "%s+%s" % [walkers[i], walkers[k]]
					near[key] = close.get(key, 0.0) + 1.0 / 60.0
					if near[key] >= TOGETHER_S and close.get(key, 0.0) < TOGETHER_S:
						together.append("%s at %s" % [key, VillageProbe.clock_text()])
			close = near
	assert_true(set_out_light >= 5, "%d set out light" % set_out_light)
	assert_true(jumps.is_empty(), str(jumps))
	assert_true(together.is_empty(), str(together))


## Two who set out from one place at the same time wear different bodies where the bodies allow it.
func test_who_set_out_together_differ() -> void:
	await _village(12.0)
	var d: VillageDirector = _slice.director
	var same: int = 0
	var pairs: int = 0
	for a: VillageDirector.Person in d._people:
		for b: VillageDirector.Person in d._people:
			if a.id >= b.id or a.watch or b.watch:
				continue
			if d._set_out_together(a, b) > 0.0:
				pairs += 1
				same += 1 if d.look_of(a.id) == d.look_of(b.id) else 0
	var heels: Array[String] = []                       # ...and none of them on the very heels of another
	for a: VillageDirector.Person in d._people:
		for b: VillageDirector.Person in d._people:
			for leg: ScheduleRules.Leg in a.day:
				for other: ScheduleRules.Leg in b.day:
					if a.id < b.id and leg.travel_s > 0.0 and other.travel_s > 0.0 and leg.from_place == other.from_place \
							and absf(leg.depart_s - other.depart_s) < VillageDirector.SET_OUT_GAP_S - 0.01:
						heels.append("%s %s from %s" % [a.id, b.id, leg.from_place])
	assert_true(heels.is_empty(), str(heels))
	print("[VILLAGE] set out together: %d pairs, %d in one body" % [pairs, same])
	assert_true(pairs > 0, "%d pairs" % pairs)
	assert_true(same * 20 <= pairs, "%d of %d look alike" % [same, pairs])


## A killing after killing in the square with the player looking: holds and aim give way to the limit of full bodies; only what must
## stay full (a blow, a fight, a door, a bench, the last steps) may pass it, and not by much (architecture.md 7).
func test_the_full_limit_holds_in_a_massacre() -> void:
	await _village(9.5)
	_slice.put_player(Vector2(3.0, 8.0), 0.0)
	var d: VillageDirector = _slice.director
	_cam.global_position = _slice.player.global_position + Vector3.UP * 1.65
	await _ticks(600)
	var most: int = 0
	var over: int = 0
	var killed: int = 0
	var fled: int = (load("res://tools/playtest/crowd.gd") as GDScript).call(&"_massacre", d, 30)
	assert_true(fled >= 20, "%d fled" % fled)
	for t: int in range(60 * 30):
		await _tree.physics_frame
		_cam.global_transform = Transform3D(Basis(Vector3.UP, t * 0.01), _cam.global_position)
		if t % 30 == 0:
			var near: CombatActor = null
			for id: StringName in d.people():
				var body: CombatActor = d.body_of(id)
				if body != null and body.is_alive() and not body.is_protected() and (near == null or body.global_position.distance_squared_to(_slice.player.global_position) \
						< near.global_position.distance_squared_to(_slice.player.global_position)):
					near = body
			if near != null:
				var info: HitInfo = HitInfo.new()
				info.attacker_id = &"player"
				var result: HitResult = HitResult.new()
				result.damage_dealt = 500.0
				near.apply_hit(info, result)
				Bus.noise_made.emit(near.global_position, 20.0, &"player")
				killed += 1
		var full: int = 0
		for node: Node in _tree.get_nodes_in_group(&"combat_actor"):
			var a: CombatActor = node as CombatActor
			if a.is_dead():
				continue
			var p: VillageDirector.Person = d._by_id.get(a.actor_id)
			full += 0 if p != null and p.body == a and p.light else 1
		most = maxi(most, full)
		over += 1 if full > d.full_limit else 0
	print("[VILLAGE] massacre: %d killed, most full %d, %d ticks of %d over %d" % [killed, most, over, 60 * 30, d.full_limit])
	assert_true(killed >= 30, "%d" % killed)
	assert_true(most <= d.full_limit + MUST_OVER, "%d full" % most)
	assert_true(over <= OVER_TICKS, "%d ticks over" % over)


## A save really written by the village of 24 (main at c74aa3de: two of them killed, two hiding after it) goes on with the 66 and
## the fifteen children who walk: the dead stay dead, what people know stays, the new ones live.
func test_a_save_of_the_village_of_24_loads_with_the_66() -> void:
	var data: Dictionary = SaveStore.parse(FileAccess.get_file_as_string(OLD_SAVE))
	assert_false(data.is_empty(), "read")
	SaveSession.enter(GameState.from_dict(data))
	var dead: Array[StringName] = []
	dead.assign(Game.state.valley.dead_npcs.keys())
	assert_eq(dead.size(), 2)
	await _village(Game.state.time.hour)
	await _ticks(BUILD_TICKS * 2)
	var d: VillageDirector = _slice.director
	assert_eq(d.people().size(), 66 + 15 - dead.size())
	for p: VillageDirector.Person in d.children.kids:
		assert_false(p.dead, "%s: a child the old save never knew" % p.id)
	assert_eq(d.infants().size(), 3)
	for id: StringName in dead:
		assert_false(d.people().has(id), String(id))
		var body: CombatActor = d.body_of(id)
		assert_true(body == null or body.is_dead(), "%s does not walk" % id)
	assert_true(Game.npc(&"npc_housekeeper").knows.size() > 0, "what was seen is still known")
	assert_true(Game.npc(&"amb_50").alive and d.people().has(&"amb_50"), "one of the new ones")
