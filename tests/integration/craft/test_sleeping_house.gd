extends TestCase
## R1's sleeping house against the household's own days (studio/craft/plan.md): a night call-out, who is still out, the
## neighbours, the muster, a witness, the door's lock and dawn. Loads the whole village; the clock is passed, never set,
## wherever the day of somebody at home is at stake.

const MAIN: String = "res://scenes/main.tscn"
const SLICE_SHADOW: String = "res://content/rules/shadow_rules_slice.tres"
const HOUSE: StringName = &"plc_home_square_row_2"
const WATCHER: StringName = &"amb_55"                 # of that house; leaves for the watch square at 22.6
const NEIGHBOUR: StringName = &"amb_54"               # of house 8; leaves for the gate at 22.6
const LATE: StringName = &"npc_baker"                 # walks home at 17.5

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String
var _shadow_was: ShadowTuning


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_sleep_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_shadow_was = Soul.shadow_tuning
	Soul.shadow_tuning = load(SLICE_SHADOW) as ShadowTuning


func after_each() -> void:
	await _close()
	Soul.shadow_tuning = _shadow_was
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _open(hour: float) -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	_main.opening.fade_out_s = 0.05
	_main.opening.fade_in_s = 0.05
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	assert_true(_main.is_ready_to_play, "the valley is up")
	_main.opening.stage = OpeningDirector.Stage.DONE
	Clock.set_hour(hour)
	await _frames(90)


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


## The time passes until `hour`, too little at a tick to count as a jump.
func _pass_to(hour: float) -> void:
	var to: float = Clock.absolute_hours() + fposmod(hour - Clock.now_hours(), 24.0)
	for i: int in range(6000):
		if Clock.absolute_hours() >= to:
			break
		Clock.advance(1.0)
		await _tree.physics_frame
	await _frames(20)


func _candle(house: StringName) -> void:
	Game.state.run.sleeping_house = house
	Game.state.run.sleeping_until = float(Clock.day() + 1) * 24.0


func _village() -> VillageDirector:
	return VillageDirector.current()


func _sleeps_at_home(id: StringName, what: String) -> void:
	var v: VillageDirector = _village()
	var slot: PlaceSlot = v.slot_of(id)
	assert_eq(slot.to_place, v.home_of(id).id, "%s %s: at home at %.2f" % [id, what, Clock.now_hours()])
	assert_eq(slot.from_place, slot.to_place, "%s %s: not on the way" % [id, what])
	assert_true(v.is_asleep(id), "%s %s: asleep, indoors" % [id, what])
	assert_true(v.under_candle(id), "%s %s: under the candle" % [id, what])


func _hears_it(id: StringName) -> bool:
	var at: Vector3 = _village().home_of(id).position
	return WitnessService.current().noticers(at, Enums.WitnessKind.SOUND).has(id)


func test_the_call_of_the_night_does_not_take_them_out() -> void:
	await _open(22.03)
	var v: VillageDirector = _village()
	assert_true(v.is_indoors(WATCHER) and v.is_indoors(NEIGHBOUR), "both at home before their watch")
	_candle(HOUSE)
	await _frames(30)
	_sleeps_at_home(WATCHER, "taken")
	await _pass_to(23.5)
	_sleeps_at_home(WATCHER, "past the call of the watch")
	assert_false(_hears_it(WATCHER), "no witness")
	v.turn_out(WATCHER)
	assert_false(v.is_called_away(WATCHER), "not for the muster either")
	assert_false(v.under_candle(NEIGHBOUR), "the neighbour is not under it")
	assert_eq(v.slot_of(NEIGHBOUR).to_place, &"plc_watch_gate", "and went to the gate as ever")
	v.turn_out(NEIGHBOUR)
	assert_true(v.is_called_away(NEIGHBOUR), "the muster has the neighbour")
	v.let_go(NEIGHBOUR)

	# a load in the middle of the night, long after their day said to go
	assert_true(Saves.save_now())
	await _close()
	Game.new_game(99)
	await _open(23.5 if Clock.now_hours() < 23.5 else Clock.now_hours())
	_main.opening.stage = OpeningDirector.Stage.DONE
	_sleeps_at_home(WATCHER, "after a load")
	await _pass_to(2.0)
	_sleeps_at_home(WATCHER, "in the small hours")

	await _pass_to(5.1)
	v = _village()
	assert_false(Rites.is_house_asleep(HOUSE), "dawn ends it")
	assert_false(v.under_candle(WATCHER))
	assert_eq(v.slot_of(WATCHER).to_place, &"plc_watch_square", "the day goes on where it has got to")


func test_who_is_out_sleeps_once_home() -> void:
	await _open(17.52)
	var v: VillageDirector = _village()
	assert_ne(v.slot_of(LATE).from_place, v.slot_of(LATE).to_place, "still on the way home")
	var home: StringName = v.home_of(LATE).id
	_candle(home)
	await _frames(30)
	assert_ne(v.slot_of(LATE).from_place, v.slot_of(LATE).to_place, "who is out keeps their way")
	assert_false(v.under_candle(LATE))
	await _pass_to(19.0)
	_sleeps_at_home(LATE, "once in")


func test_the_real_door_until_dawn_and_after() -> void:
	await _open(1.0)
	var v: VillageDirector = _village()
	var door_id: StringName = v.place_def(HOUSE).door_id
	var door: Door = null
	for n: Node in _main.find_children("*", "AnimatableBody3D", true, false):
		if n is Door and (n as Door).door_id == door_id:
			door = n as Door
	assert_not_null(door)
	door.strength = LockRules.Strength.STRONG
	door.set_state(Enums.DoorState.LOCKED)
	var strong: float = door.interactable.hold_time
	assert_true(strong > 0.0, "locked: %s" % strong)
	_candle(HOUSE)
	Bus.ritual_finished.emit(Rites.SMALL_HOURS, true)
	var simple: float = door.interactable.hold_time
	assert_true(simple < strong, "a simple lock under the candle: %s and %s" % [simple, strong])
	await _pass_to(4.9)
	assert_eq(door.interactable.hold_time, simple, "still so before dawn")
	door.set_state(Enums.DoorState.LOCKED)
	await _pass_to(5.05)
	assert_false(Rites.door_asleep(door_id))
	if door.state() == Enums.DoorState.LOCKED:
		assert_eq(door.interactable.hold_time, strong, "its own lock again at dawn")
