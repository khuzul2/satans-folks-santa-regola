extends TestCase
## M2-01: the player controller in the movement yard, driven by scripted commands (no Input).

const DT: float = 1.0 / 60.0
const YARD: String = "res://scenes/arenas/movement_yard.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
const F: Vector2 = Vector2(0.0, 1.0)

var _root: Node
var _yard: Node3D
var _p: Player
var _tree: SceneTree


func _setup(lane: String, offset: Vector3 = Vector3.ZERO) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_yard = (load(YARD) as PackedScene).instantiate() as Node3D
	_root.add_child(_yard)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_root.add_child(_p)
	var marker: Marker3D = _yard.get_node("Lanes/" + lane) as Marker3D
	_p.global_position = marker.global_position + Vector3(0.0, 0.02, 0.0) + offset
	_p.feed(PlayerCommand.new())
	await _frames(8)


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _hold(move: Vector2, held: Array[StringName] = []) -> void:
	_p.feed(PlayerCommand.make(move, held))


func _press(move: Vector2, pressed: Array[StringName], held: Array[StringName] = []) -> void:
	var c: PlayerCommand = PlayerCommand.make(move, held, pressed)
	_p.feed(c)


func _hspeed() -> float:
	return Vector3(_p.velocity.x, 0.0, _p.velocity.z).length()


## Average speed over `secs` after a 0.5 s run-up.
func _measure_speed(move: Vector2, held: Array[StringName]) -> float:
	_hold(move, held)
	await _frames(30)
	var a: Vector3 = _p.global_position
	var n: int = 60
	await _frames(n)
	var b: Vector3 = _p.global_position
	return Vector2(b.x - a.x, b.z - a.z).length() / (float(n) * DT)


func test_speeds_walk_sprint_crouch() -> void:
	await _setup("Run")
	var walk: float = await _measure_speed(F, [])
	assert_almost(walk, 3.2, 3.2 * 0.03, "walk speed %.3f" % walk)
	_p.global_position = (_yard.get_node("Lanes/Run") as Marker3D).global_position + Vector3(0.0, 0.02, 0.0)
	var sprint: float = await _measure_speed(F, [InputActions.SPRINT])
	assert_almost(sprint, 5.4, 5.4 * 0.03, "sprint speed %.3f" % sprint)
	_p.global_position = (_yard.get_node("Lanes/Run") as Marker3D).global_position + Vector3(0.0, 0.02, 0.0)
	var crouch: float = await _measure_speed(F, [InputActions.CROUCH])
	assert_almost(crouch, 1.6, 1.6 * 0.03, "crouch speed %.3f" % crouch)
	assert_true(_p.crouched, "crouched flag")


func test_wound_tiers_slow_and_block_sprint() -> void:
	await _setup("Run")
	Game.set_wounds(5, 0.0)   # Major: speed -10%
	var major: float = await _measure_speed(F, [])
	assert_almost(major, 2.88, 2.88 * 0.03, "major walk %.3f" % major)
	_p.global_position = (_yard.get_node("Lanes/Run") as Marker3D).global_position + Vector3(0.0, 0.02, 0.0)
	Game.set_wounds(7, 45.0)   # Grievous: -50%, no sprint
	var grievous: float = await _measure_speed(F, [InputActions.SPRINT])
	assert_almost(grievous, 1.6, 1.6 * 0.03, "grievous with sprint held %.3f" % grievous)
	assert_false(_p.sprinting, "no sprint when grievous")


func test_stairs_step_up_035_and_020_but_not_045() -> void:
	await _setup("Stairs020")
	_hold(F)
	for i: int in range(400):
		await _frames(1)
		if _p.global_position.z < -9.5:
			break
	assert_almost(_p.global_position.y, 1.0, 0.05, "top of the 0.2 m flight, z=%.2f" % _p.global_position.z)
	_root.queue_free()
	await _setup("Stairs035")
	_hold(F)
	for i: int in range(400):
		await _frames(1)
		if _p.global_position.z < -9.0:
			break
	assert_almost(_p.global_position.y, 1.05, 0.05, "top of the 0.35 m flight, z=%.2f" % _p.global_position.z)
	_root.queue_free()
	await _setup("Step045")
	_hold(F)
	await _frames(240)
	assert_true(_p.global_position.y < 0.1, "0.45 m step not climbed, y=%.2f" % _p.global_position.y)
	assert_true(_p.global_position.z > -3.9, "stopped at the face, z=%.2f" % _p.global_position.z)


func _mantle_at(lane: String) -> void:
	await _setup(lane, Vector3(0.0, 0.0, -2.5))
	_press(Vector2.ZERO, [InputActions.JUMP_MANTLE])
	await _frames(60)


func test_mantle_080_and_120_succeed() -> void:
	await _mantle_at("Mantle080")
	assert_almost(_p.global_position.y, 0.8, 0.05, "on top of 0.8 box")
	assert_true(_p.global_position.z < -3.0, "forward of the face, z=%.2f" % _p.global_position.z)
	_root.queue_free()
	await _mantle_at("Mantle120")
	assert_almost(_p.global_position.y, 1.2, 0.05, "on top of 1.2 box")
	assert_true(_p.global_position.z < -3.0, "forward of the face, z=%.2f" % _p.global_position.z)
	assert_true(_p.is_on_floor(), "standing there")


func test_mantle_150_fails() -> void:
	await _mantle_at("Mantle150")
	assert_true(_p.global_position.y < 0.1, "back on the ground, y=%.2f" % _p.global_position.y)
	assert_true(_p.global_position.z > -3.0, "not on the box, z=%.2f" % _p.global_position.z)


func test_cannot_stand_under_low_ceiling() -> void:
	await _setup("Ceiling")
	_hold(F, [InputActions.CROUCH])
	for i: int in range(300):
		await _frames(1)
		if _p.global_position.z < -6.0:
			break
	assert_true(_p.global_position.z < -5.5, "crouched under the ceiling")
	_hold(Vector2.ZERO)   # let go of crouch
	await _frames(30)
	assert_true(_p.crouched, "still crouched: no room to stand")
	_hold(Vector2(0.0, -1.0))
	for i: int in range(300):
		await _frames(1)
		if _p.global_position.z > -3.0:
			break
	await _frames(20)
	assert_false(_p.crouched, "stands up once out from under it")


func _leave_ledge_and_jump_at(air_s: float) -> float:
	_hold(F)
	for i: int in range(300):
		await _frames(1)
		if not _p.is_on_floor():
			break
	for i: int in range(60):
		if _p.time_since_grounded >= air_s - 0.001:
			break
		await _frames(1)
	_press(F, [InputActions.JUMP_MANTLE])
	await _frames(1)
	return _p.velocity.y


func test_coyote_jump_at_100ms_works_and_150ms_fails() -> void:
	await _setup("Platform")
	var vy100: float = await _leave_ledge_and_jump_at(0.10)
	assert_true(vy100 > 3.0, "jump 100 ms after leaving the ledge, vy=%.2f" % vy100)
	_root.queue_free()
	await _setup("Platform")
	var vy150: float = await _leave_ledge_and_jump_at(0.15)
	assert_true(vy150 < 0.0, "no jump 150 ms after leaving the ledge, vy=%.2f" % vy150)


func test_jump_buffer_fires_on_landing() -> void:
	await _setup("Run")
	_press(Vector2.ZERO, [InputActions.JUMP_MANTLE])
	await _frames(1)
	assert_true(_p.velocity.y > 3.0, "first jump")
	var rejumped: bool = false
	var pressed_again: bool = false
	for i: int in range(120):
		await _frames(1)
		if not pressed_again and _p.velocity.y < 0.0 and _p.global_position.y < 0.25:
			_press(Vector2.ZERO, [InputActions.JUMP_MANTLE])
			pressed_again = true
			continue
		if pressed_again and _p.velocity.y > 3.0:
			rejumped = true
			break
	assert_true(pressed_again, "second press sent in the air")
	assert_true(rejumped, "buffered press jumped on landing")


func test_dodge_costs_stamina_and_regen_waits() -> void:
	await _setup("Run")
	var seen: Array[float] = []
	var cb: Callable = func(ratio: float, _w: bool) -> void: seen.append(ratio)
	Bus.stamina_changed.connect(cb)
	var start: Vector3 = _p.global_position
	_press(F, [InputActions.DODGE])
	await _frames(2)
	assert_eq(_p.state_id, PlayerFsm.Id.DODGE, "in DODGE")
	assert_almost(_p.stamina.value, 85.0, 0.01, "15 spent")
	assert_true(_p.is_invulnerable(), "immune at the start")
	_hold(F)
	await _frames(10)
	assert_true(_p.is_invulnerable(), "immune at 170 ms")
	await _frames(6)
	assert_false(_p.is_invulnerable(), "immunity over by 270 ms")
	for i: int in range(60):
		if _p.state_id == PlayerFsm.Id.FREE:
			break
		await _frames(1)
	var moved: float = start.distance_to(_p.global_position)
	assert_almost(moved, 2.5, 0.2, "dodge distance %.2f" % moved)
	assert_true(_p.global_position.z < start.z, "dodged forward with forward held")
	_hold(Vector2.ZERO)
	while _p.stamina.since_spend < 0.7:
		await _frames(1)
	assert_almost(_p.stamina.value, 85.0, 0.01, "no regen before 0.8 s")
	while _p.stamina.since_spend < 1.0:
		await _frames(1)
	assert_true(_p.stamina.value > 85.0, "regen running after 0.8 s: %.2f" % _p.stamina.value)
	Bus.stamina_changed.disconnect(cb)
	assert_true(seen.size() >= 2, "stamina_changed emitted")
	assert_almost(seen[0], 0.85, 0.006, "first ratio after the dodge")


func test_winded_blocks_sprint_start() -> void:
	await _setup("Run")
	_p.spend_stamina(500.0)
	assert_true(_p.stamina.is_winded(), "winded at 0")
	_hold(F, [InputActions.SPRINT])
	await _frames(30)
	assert_false(_p.sprinting, "cannot start sprinting while winded")
	assert_almost(_hspeed(), 3.2, 0.2, "walking pace while winded")
	await _frames(70)   # 1.7 s since 0
	assert_false(_p.stamina.is_winded(), "winded is over after 1.5 s")
	assert_true(_p.sprinting, "sprint allowed again")
	assert_almost(_hspeed(), 5.4, 0.2, "sprint pace again")
	assert_true(_p.stamina.value > 0.0, "stamina regenerating")


func test_wound_caps_stamina() -> void:
	await _setup("Run")
	Game.set_wounds(5, 0.0)
	await _frames(5)
	assert_almost(_p.stamina.value, 75.0, 0.01, "Major: max stamina 75")


func test_footstep_noise_radii() -> void:
	await _setup("Run")
	var radii: Array[float] = []
	var cb: Callable = func(_pos: Vector3, r: float, src: StringName) -> void:
		if src == &"player":
			radii.append(r)
	Bus.noise_made.connect(cb)
	_hold(F)
	await _frames(120)
	assert_true(radii.size() >= 3, "steps while walking: %d" % radii.size())
	for r: float in radii:
		assert_almost(r, 6.0, 0.001, "walk radius")
	radii.clear()
	_hold(F, [InputActions.SPRINT])
	await _frames(60)
	assert_true(radii.size() >= 2, "steps while sprinting")
	var last_sprint: float = radii[radii.size() - 1]
	assert_almost(last_sprint, 14.0, 0.001, "sprint radius")
	radii.clear()
	_hold(F, [InputActions.CROUCH])
	await _frames(120)
	assert_true(radii.size() >= 2, "steps while crouching")
	var last_crouch: float = radii[radii.size() - 1]
	assert_almost(last_crouch, 2.0, 0.001, "crouch radius")
	Bus.noise_made.disconnect(cb)


func test_surface_detection() -> void:
	await _setup("StonePad")
	assert_eq(_p.current_surface(), Enums.Surface.STONE, "stone pad")
	_root.queue_free()
	await _setup("Run")
	assert_eq(_p.current_surface(), Enums.Surface.MUD, "mud by default")


func test_slopes_40_walkable_50_not() -> void:
	await _setup("Slope40")
	_hold(F)
	await _frames(150)
	assert_true(_p.global_position.y > 1.5, "climbs the 40 degree slope, y=%.2f" % _p.global_position.y)
	_root.queue_free()
	await _setup("Slope50")
	_hold(F)
	await _frames(150)
	assert_true(_p.global_position.y < 0.5, "does not climb the 50 degree slope, y=%.2f" % _p.global_position.y)


func test_command_takes_effect_within_two_frames() -> void:
	await _setup("Run")
	_hold(F)
	var frames: int = 0
	while _hspeed() < 0.1 and frames < 10:
		await _frames(1)
		frames += 1
	assert_true(frames <= 2, "move command to velocity in %d frames" % frames)
	_hold(Vector2.ZERO)
	await _frames(30)
	_press(Vector2.ZERO, [InputActions.JUMP_MANTLE])
	frames = 0
	while _p.velocity.y < 0.1 and frames < 10:
		await _frames(1)
		frames += 1
	assert_true(frames <= 2, "jump command to velocity in %d frames" % frames)


func test_every_transition_in_the_table_is_visited() -> void:
	await _setup("Run")
	var listed: Array[Vector2i] = PlayerFsm.all_transitions()
	assert_true(listed.size() >= 30, "table has %d transitions" % listed.size())
	var circle: RiteCircle = RiteCircle.new()          # the rite and the bench are only entered where there is one
	circle.player = _p
	_root.add_child(circle)
	circle.global_position = _p.global_position
	var bench: BrewBench = BrewBench.make(&"TestBench", false)
	_root.add_child(bench)
	bench.global_position = _p.global_position + Vector3(0.0, 0.9, -0.9)
	for tr_pair: Vector2i in listed:
		_p.feed(PlayerCommand.new())
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		_p.stamina.since_spend = 999.0
		_p.debug_force_state(tr_pair.x)
		circle.choosing = tr_pair.y == PlayerFsm.Id.RITUAL
		BrewBench.pending = bench if tr_pair.y == PlayerFsm.Id.BREW else null
		var ok: bool = _p.request_state(tr_pair.y)
		circle.choosing = false
		BrewBench.pending = null
		if tr_pair.y == PlayerFsm.Id.BREW:
			_hold(-F)                                       # a step back leaves the bench
		assert_true(ok, "%s -> %s accepted" % [PlayerFsm.name_of(tr_pair.x), PlayerFsm.name_of(tr_pair.y)])
		assert_eq(_p.state_id, tr_pair.y, "now in %s" % PlayerFsm.name_of(tr_pair.y))
		for i: int in range(90):
			if _p.state_id == PlayerFsm.Id.FREE:
				break
			await _frames(1)
		assert_eq(_p.state_id, PlayerFsm.Id.FREE, "%s returns to FREE" % PlayerFsm.name_of(tr_pair.y))
	for tr_pair: Vector2i in listed:
		assert_true(_p.visited.has(tr_pair), "visited %s -> %s" % [PlayerFsm.name_of(tr_pair.x), PlayerFsm.name_of(tr_pair.y)])
	# And refusals.
	_p.debug_force_state(PlayerFsm.Id.DOWN)
	assert_false(_p.request_state(PlayerFsm.Id.ATTACK), "DOWN -> ATTACK refused")
	_p.debug_force_state(PlayerFsm.Id.FREE)
	_p.spend_stamina(500.0)
	assert_false(_p.request_state(PlayerFsm.Id.DODGE), "DODGE refused while winded")
	print("[PLAYER] transitions visited=%d" % _p.visited.size())
