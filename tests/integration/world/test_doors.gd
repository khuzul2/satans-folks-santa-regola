extends TestCase
## M1-08: doors, locks, containers and the player interactor in the interact yard, driven by a bot
## player that only feeds PlayerCommand (no Input).

const DT: float = 1.0 / 60.0
const YARD: String = "res://scenes/arenas/interact_yard.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
const KEY: StringName = &"key_yard_strong"
const BUILDINGS: String = "res://scenes/world/buildings/"

var _root: Node
var _yard: Node3D
var _p: Player
var _tree: SceneTree
var _prompts: Array[StringName] = []
var _noises: Array[float] = []


func _on_focus(prompt: StringName) -> void:
	_prompts.append(prompt)


func _on_noise(_pos: Vector3, radius: float, source: StringName) -> void:
	if source == &"player":
		_noises.append(radius)


func _setup(at: Vector3 = Vector3(0.0, 0.02, 8.0)) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	await _spawn(at)


func _spawn(at: Vector3) -> void:
	_root = Node.new()
	_tree.root.add_child(_root)
	_yard = (load(YARD) as PackedScene).instantiate() as Node3D
	_root.add_child(_yard)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_root.add_child(_p)
	if _interactor() == null:
		_p.add_child(PlayerInteractor.new())
	_p.global_position = at
	_p.feed(PlayerCommand.new())
	_prompts.clear()
	_noises.clear()
	Bus.focus_changed.connect(_on_focus)
	Bus.noise_made.connect(_on_noise)
	await _frames(8)


func _teardown() -> void:
	if Bus.focus_changed.is_connected(_on_focus):
		Bus.focus_changed.disconnect(_on_focus)
	if Bus.noise_made.is_connected(_on_noise):
		Bus.noise_made.disconnect(_on_noise)
	if _root != null:
		_root.queue_free()
		_root = null


func after_each() -> void:
	Settings.test_doors_unlocked = false
	_teardown()


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _last_prompt() -> StringName:
	if _prompts.is_empty():
		return &""
	return _prompts[_prompts.size() - 1]


func _last_ratio(list: Array[float]) -> float:
	return list[list.size() - 1] if not list.is_empty() else -1.0


func _interactor() -> PlayerInteractor:
	for c: Node in _p.get_children():
		if c is PlayerInteractor:
			return c as PlayerInteractor
	return null


func _door(node_name: String) -> Door:
	return _yard.get_node(node_name) as Door


func _container(node_name: String) -> LootContainer:
	return _yard.get_node(node_name) as LootContainer


## Faces the player at a world point (yaw and head pitch).
func _aim_at(target: Vector3) -> void:
	var d: Vector3 = target - _p.camera.global_position
	_p.rotation.y = atan2(-d.x, -d.z)
	_p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _walk_to(x: float, z: float, tol: float = 0.15) -> void:
	_p.head.rotation.x = 0.0
	for i: int in range(900):
		var dx: float = x - _p.global_position.x
		var dz: float = z - _p.global_position.z
		if Vector2(dx, dz).length() < tol:
			break
		_p.rotation.y = atan2(-dx, -dz)
		_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _tree.physics_frame
	_p.feed(PlayerCommand.new())
	await _frames(12)


func _press_interact() -> void:
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT], [InputActions.INTERACT]))


func _release() -> void:
	_p.feed(PlayerCommand.new())


## Presses and holds until the interactable fires `interacted`; returns the held seconds
## (frames between begin_hold and the result, times the physics step), or -1.0 on timeout.
func _hold_until_done(i: Interactable, max_s: float) -> float:
	var marks: Dictionary = {"start": -1, "end": -1}
	var on_start: Callable = func(_a: Node) -> void: marks["start"] = Engine.get_physics_frames()
	var on_done: Callable = func(_a: Node) -> void: marks["end"] = Engine.get_physics_frames()
	i.started.connect(on_start)
	i.interacted.connect(on_done)
	_press_interact()
	var n: int = int(max_s / DT) + 5
	for k: int in range(n):
		await _tree.physics_frame
		if marks["end"] >= 0:
			break
	i.started.disconnect(on_start)
	i.interacted.disconnect(on_done)
	_release()
	if marks["end"] < 0 or marks["start"] < 0:
		return -1.0
	var start: int = marks["start"]
	var end: int = marks["end"]
	return float(end - start) * DT


func test_bot_walks_through_all_doors() -> void:
	await _setup()
	var front: Door = _door("DoorA")
	var simple: Door = _door("DoorB")
	var strong: Door = _door("DoorC")
	assert_eq(front.state(), Enums.DoorState.CLOSED, "front starts closed")
	assert_eq(simple.state(), Enums.DoorState.LOCKED, "simple starts locked")
	assert_eq(strong.state(), Enums.DoorState.LOCKED, "strong starts locked")
	# Out of reach: no focus. Walk up; a closed door blocks the body.
	await _walk_to(0.0, 3.5)
	_aim_at(Vector3(0.0, 1.6, 0.0))
	await _frames(3)
	assert_true(_last_prompt() == &"", "no focus beyond 2.2 m")
	await _walk_to(0.0, 1.5)
	_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
	await _frames(90)
	assert_true(_p.global_position.z > 0.25, "closed door blocks the player (z=%.2f)" % _p.global_position.z)
	_release()
	await _frames(10)
	_aim_at(Vector3(0.0, 1.6, 0.0))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_DOOR_OPEN", "open prompt in reach")
	_press_interact()
	await _frames(2)
	_release()
	assert_eq(front.state(), Enums.DoorState.OPEN, "front door opened by a press")
	await _frames(45)
	assert_true(front.global_transform.basis.x.z < -0.95, "swung away from the player (toward -z)")
	await _walk_to(0.0, -3.0)
	assert_true(_p.global_position.z < -2.5, "bot is inside the hall")
	# Cabinet holds the key.
	assert_false(Game.has_item(KEY), "no key yet")
	await _walk_to(3.0, -3.0)
	_aim_at(Vector3(4.5, 1.0, -3.0))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_TAKE", "cabinet prompt")
	_press_interact()
	await _frames(2)
	_release()
	assert_true(Game.has_item(KEY), "key taken from the cabinet")
	assert_true(_container("Cabinet").is_empty(), "cabinet emptied")
	# Strong door: the key opens it at once.
	await _walk_to(3.0, -4.5)
	_aim_at(Vector3(3.0, 1.6, -6.0))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_UNLOCK", "unlock prompt with the key")
	_press_interact()
	await _frames(2)
	_release()
	assert_eq(strong.state(), Enums.DoorState.OPEN, "strong door opened at once with the key")
	await _frames(45)
	await _walk_to(3.0, -8.5)
	assert_true(_p.global_position.z < -7.0, "bot went through the strong door")
	# Simple lock from behind: picked in 6 s, noisy.
	await _walk_to(-3.0, -7.5)
	_aim_at(Vector3(-3.0, 1.6, -6.0))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_PICK", "pick prompt")
	_noises.clear()
	var secs: float = await _hold_until_done(simple.interactable, 8.0)
	assert_almost(secs, 6.0, DT + 0.0001, "simple lock picked in %.3f s" % secs)
	assert_eq(simple.state(), Enums.DoorState.OPEN, "simple door open after picking")
	assert_true(_noises.size() >= 5, "picking is noisy (%d pulses)" % _noises.size())
	for r: float in _noises:
		assert_almost(r, 4.0, 0.0001, "noise radius 4 m")
	await _frames(45)
	assert_true(simple.global_transform.basis.x.z > 0.95, "swung away from the player (toward +z)")
	await _walk_to(-3.0, -4.0)
	assert_true(_p.global_position.z > -5.0, "bot is back in the hall through the simple door")
	# Closing again.
	_aim_at(Vector3(-3.0, 1.6, -6.0))
	await _frames(45)
	assert_eq(simple.state(), Enums.DoorState.OPEN, "still open")


func test_strong_lock_takes_12_s_without_key() -> void:
	await _setup(Vector3(3.0, 0.02, -4.5))
	var strong: Door = _door("DoorC")
	_aim_at(Vector3(3.0, 1.6, -6.0))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_PICK", "pick prompt without the key")
	assert_almost(strong.interactable.hold_time, 12.0, 0.0001, "strong hold time")
	var secs: float = await _hold_until_done(strong.interactable, 14.0)
	assert_almost(secs, 12.0, DT + 0.0001, "strong lock picked in %.3f s" % secs)
	assert_eq(strong.state(), Enums.DoorState.OPEN, "open after picking")


func test_hit_or_release_restarts_picking() -> void:
	await _setup(Vector3(-3.0, 0.02, -4.5))
	var simple: Door = _door("DoorB")
	_aim_at(Vector3(-3.0, 1.6, -6.0))
	await _frames(3)
	var cancels: Array[int] = [0]
	var on_cancel: Callable = func() -> void: cancels[0] += 1
	var ratios: Array[float] = []
	var on_progress: Callable = func(r: float) -> void: ratios.append(r)
	simple.interactable.cancelled.connect(on_cancel)
	simple.interactable.progress.connect(on_progress)
	_press_interact()
	await _frames(301)   # 5 s of holding
	assert_true(_last_ratio(ratios) > 0.8 and _last_ratio(ratios) < 0.9, "progress near 5/6 (%.3f)" % _last_ratio(ratios))
	assert_eq(simple.state(), Enums.DoorState.LOCKED, "not open at 5 s")
	Game.set_wounds(1, 0.0)   # a hit
	await _frames(2)
	assert_eq(cancels[0], 1, "hit cancelled the pick")
	assert_almost(_last_ratio(ratios), 0.0, 0.0001, "progress reset")
	await _frames(120)   # button still held: no restart
	assert_eq(simple.state(), Enums.DoorState.LOCKED, "holding on after a hit does not resume")
	_release()
	await _frames(3)
	var secs: float = await _hold_until_done(simple.interactable, 8.0)
	assert_almost(secs, 6.0, DT + 0.0001, "restarted from zero: %.3f s" % secs)
	assert_eq(simple.state(), Enums.DoorState.OPEN, "opened after the restart")
	# Letting go midway also starts over.
	simple.set_state(Enums.DoorState.LOCKED)
	await _frames(60)
	cancels[0] = 0
	_press_interact()
	await _frames(180)
	_release()
	await _frames(3)
	assert_eq(cancels[0], 1, "release cancelled")
	simple.interactable.cancelled.disconnect(on_cancel)
	simple.interactable.progress.disconnect(on_progress)


func test_looking_away_cancels_picking() -> void:
	await _setup(Vector3(-3.0, 0.02, -4.5))
	var simple: Door = _door("DoorB")
	_aim_at(Vector3(-3.0, 1.6, -6.0))
	await _frames(3)
	_press_interact()
	await _frames(60)
	assert_true(_interactor().is_holding(), "holding")
	_aim_at(Vector3(-3.0, 1.6, -3.0))
	await _frames(3)
	assert_false(_interactor().is_holding(), "ray left the door: cancelled")
	assert_eq(simple.state(), Enums.DoorState.LOCKED, "still locked")
	_release()


func test_locked_container_is_picked_and_gives_items() -> void:
	await _setup(Vector3(-3.0, 0.02, -3.0))
	var chest: LootContainer = _container("Chest")
	assert_true(chest.is_locked(), "chest starts locked")
	_aim_at(Vector3(-4.5, 0.3, -3.0))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_PICK", "pick prompt on the chest")
	var secs: float = await _hold_until_done(chest.interactable, 8.0)
	assert_almost(secs, 6.0, DT + 0.0001, "chest picked in %.3f s" % secs)
	assert_eq(Game.state.player.items.get(&"candle", 0), 2, "candles taken")
	assert_true(chest.is_empty(), "chest emptied")
	assert_true(Game.state.world.containers.has(&"container_yard_chest"), "container state saved")


func test_door_and_container_state_survive_save() -> void:
	await _setup(Vector3(0.0, 0.02, 1.5))
	var front: Door = _door("DoorA")
	_aim_at(Vector3(0.0, 1.6, 0.0))
	await _frames(3)
	_press_interact()
	await _frames(2)
	_release()
	Game.add_item(KEY, 1)
	_container("Cabinet").interactable.trigger(_p)
	await _frames(45)
	assert_eq(front.state(), Enums.DoorState.OPEN, "front open before saving")
	var saved: GameState = GameState.from_json(Game.state.to_json())
	assert_eq(saved.world.doors[&"door_yard_front"], int(Enums.DoorState.OPEN), "open persisted")
	assert_eq(saved.world.doors[&"door_yard_simple"], int(Enums.DoorState.LOCKED), "locked persisted")
	_teardown()
	await _frames(2)
	Game.state = saved
	await _spawn(Vector3(0.0, 0.02, 8.0))
	assert_eq(_door("DoorA").state(), Enums.DoorState.OPEN, "front door still open after load")
	assert_true(_door("DoorA").global_transform.basis.x.z < -0.95, "and shown open")
	assert_eq(_door("DoorB").state(), Enums.DoorState.LOCKED, "simple still locked")
	assert_true(_container("Cabinet").is_empty(), "cabinet still empty after load")
	# Closing the door through the interactor.
	await _walk_to(0.0, 2.0)
	_aim_at(Vector3(-0.5, 1.6, -0.4))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_DOOR_CLOSE", "close prompt on an open door")


func test_test_switch_is_off_at_every_start_and_in_the_menu() -> void:
	assert_false(Settings.test_doors_unlocked, "off by default")
	for section: String in Settings.SAVED:
		var keys: Array = Settings.SAVED[section]
		assert_false(keys.has("test_doors_unlocked"), "never written to the settings file")
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: PauseMenu = PauseMenu.new()
	tree.root.add_child(menu)
	var label: String = tr(&"UI_TEST_DOORS")
	assert_eq(label, "Test: all doors unlocked")
	var found: Button = null
	for n: Node in menu.gameplay_page.get_children():
		if n is Button and (n as Button).text.begins_with(label):
			found = n as Button
	assert_true(found != null, "the switch is on the Gameplay settings page")
	if found != null:
		assert_false(found.button_pressed, "shown off")
		found.button_pressed = true
		assert_true(Settings.test_doors_unlocked, "switched on from the menu")
		found.button_pressed = false
		assert_false(Settings.test_doors_unlocked, "and off")
	menu.free()


func test_test_switch_opens_locked_doors_and_leaves_the_rest() -> void:
	await _setup(Vector3(-3.0, 0.02, -4.5))
	var simple: Door = _door("DoorB")
	var strong: Door = _door("DoorC")
	_aim_at(Vector3(-3.0, 1.6, -6.0))
	await _frames(3)
	assert_eq(_last_prompt(), &"PROMPT_PICK", "locked while off")
	Settings.test_doors_unlocked = true
	await _frames(2)
	assert_eq(_last_prompt(), &"PROMPT_DOOR_OPEN", "the focused prompt changed")
	assert_eq(simple.state(), Enums.DoorState.LOCKED, "the switch leaves the saved state")
	assert_eq(strong.state(), Enums.DoorState.LOCKED, "the switch leaves the saved state")
	_press_interact()
	await _frames(2)
	_release()
	assert_eq(simple.state(), Enums.DoorState.OPEN, "one press opens")
	Settings.test_doors_unlocked = false
	assert_eq(simple.state(), Enums.DoorState.OPEN, "an opened door stays open")
	assert_eq(strong.state(), Enums.DoorState.LOCKED, "an unopened one is locked")
	assert_almost(strong.interactable.hold_time, 12.0, 0.0001, "and has to be picked")
	simple.set_state(Enums.DoorState.LOCKED)
	await _frames(60)
	assert_eq(_last_prompt(), &"PROMPT_PICK", "pick prompt again")
	var secs: float = await _hold_until_done(simple.interactable, 8.0)
	assert_almost(secs, 6.0, DT + 0.0001, "picked in %.3f s" % secs)


func test_test_switch_reaches_later_doors_and_no_container() -> void:
	Settings.test_doors_unlocked = true
	await _setup(Vector3(-3.0, 0.02, -3.0))
	assert_eq(_door("DoorB").interactable.prompt_key, &"PROMPT_DOOR_OPEN", "a door that loads afterwards")
	assert_almost(_door("DoorB").interactable.hold_time, 0.0, 0.0001)
	var chest: LootContainer = _container("Chest")
	_aim_at(Vector3(-4.5, 0.3, -3.0))
	await _frames(3)
	assert_true(chest.is_locked(), "chest still locked")
	assert_eq(_last_prompt(), &"PROMPT_PICK", "chest still has to be picked")
	assert_almost(chest.interactable.hold_time, 6.0, 0.0001)


## Every locked door of the village, by player input from the street side (+Z: all the fronts face that way). The pick
## times are cut short here; the yard tests hold the real 6 s and 12 s.
func test_every_locked_building_door_can_be_picked_from_outside() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	var quick: InteractTuning = (load("res://content/rules/interact_tuning.tres") as InteractTuning).duplicate() as InteractTuning
	quick.pick_simple_s = 0.3
	quick.pick_strong_s = 0.6
	var picked: int = 0
	for file: String in ResourceLoader.list_directory(BUILDINGS):
		if not file.ends_with(".tscn"):
			continue
		var building: Node3D = (load(BUILDINGS + file) as PackedScene).instantiate() as Node3D
		var locked_doors: Array[Door] = []
		for n: Node in building.find_children("*", "AnimatableBody3D", true, false):
			var d: Door = n as Door
			if d != null and d.locked:
				d.tuning = quick
				locked_doors.append(d)
		if locked_doors.is_empty():
			building.free()
			continue
		_root = Node.new()
		_tree.root.add_child(_root)
		_root.add_child(building)
		var street: StaticBody3D = StaticBody3D.new()
		var slab: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(80.0, 1.0, 80.0)
		slab.shape = box
		street.add_child(slab)
		street.position.y = -0.5
		_root.add_child(street)
		for d: Door in locked_doors:
			_p = (load(PLAYER) as PackedScene).instantiate() as Player
			_root.add_child(_p)
			if _interactor() == null:
				_p.add_child(PlayerInteractor.new())
			_p.global_position = d.to_global(Vector3(0.55, 0.15, 1.4))
			_p.feed(PlayerCommand.new())
			await _frames(20)
			_aim_at(d.to_global(Vector3(0.55, 1.2, 0.0)))
			await _frames(3)
			assert_true(d.to_local(_p.global_position).z > 0.5, "%s: the player is outside" % d.door_id)
			assert_eq(_interactor().focused(), d.interactable, "%s: in reach from outside" % d.door_id)
			var want: float = quick.pick_strong_s if d.strength == LockRules.Strength.STRONG else quick.pick_simple_s
			var secs: float = await _hold_until_done(d.interactable, 2.0)
			assert_almost(secs, want, DT + 0.0001, "%s: picked in %.3f s" % [d.door_id, secs])
			assert_eq(d.state(), Enums.DoorState.OPEN, "%s: open" % d.door_id)
			picked += 1
			_p.free()
		_root.free()
		_root = null
	assert_true(picked >= 18, "locked building doors found: %d" % picked)
