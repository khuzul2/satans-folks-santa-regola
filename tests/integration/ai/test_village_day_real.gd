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
	var spots: PackedVector3Array = _slice.director._spots(room)
	assert_eq(spots.size(), 8, "room for eight")
	var door: Door = _slice.director.door_of(room.door_id)
	for at: Vector3 in spots:
		assert_true(_slice.director._behind(at, door, room.position, room.position), "%s is in the room" % at)
