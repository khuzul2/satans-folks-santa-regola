extends TestCase
## M1-02: 20 lamps around a moving camera: never more than 4 with shadows, and the nearest ones win.

const DT: float = 1.0 / 60.0

var _root: Node3D
var _registry: LampRegistry
var _camera: Camera3D
var _lamps: Array[OmniLight3D] = []
var _was_level: int = 1


func before_each() -> void:
	_was_level = Settings.graphics_level
	Settings.graphics_level = 1
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	tree.root.add_child(_root)
	_registry = LampRegistry.new()
	_registry.follow_tree = false
	_root.add_child(_registry)
	_camera = Camera3D.new()
	_root.add_child(_camera)
	_registry.camera_override = _camera
	_lamps.clear()
	# 20 lamps on a line, 7 m apart (x = 0 .. 133).
	for i: int in range(20):
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = Vector3(float(i) * 7.0, 2.5, 0.0)
		lamp.shadow_enabled = true               # a lamp must not keep its own shadow flag
		lamp.add_to_group(GroupNames.LAMP)
		_root.add_child(lamp)
		_lamps.append(lamp)
	_registry.scan_group()


func after_each() -> void:
	Settings.graphics_level = _was_level
	# Freed at once: lamps of this test must not stay in the `lamp` group for the next test.
	_root.get_parent().remove_child(_root)
	_root.free()


func _count_shadows() -> int:
	var n: int = 0
	for lamp: OmniLight3D in _lamps:
		if lamp.shadow_enabled:
			n += 1
	return n


func test_all_lamps_registered_and_start_without_shadows() -> void:
	assert_eq(_registry.lamp_count(), 20)
	assert_eq(_count_shadows(), 0)


func test_never_more_than_four_while_the_camera_moves() -> void:
	var worst: int = 0
	var settled_seen: bool = false
	# The camera walks the line from x = 0 to 133 over 20 s, with a hard jump back half way.
	for frame: int in range(60 * 24):
		var t: float = float(frame) * DT
		var x: float = t * 6.65
		if frame > 60 * 10 and frame < 60 * 11:
			x = 20.0                                    # teleport: many lamps change at once
		_camera.position = Vector3(x, 1.7, 3.0)
		_registry.update(DT)
		var n: int = _count_shadows()
		worst = maxi(worst, n)
		assert_true(n <= 4, "frame %d has %d shadow lamps" % [frame, n])
		if n == 4:
			settled_seen = true
	assert_true(settled_seen, "four slots are used")
	assert_eq(worst, 4)


func test_nearest_lamps_are_chosen() -> void:
	_camera.position = Vector3(50.0, 1.7, 3.0)         # between lamp 7 (49) and 8 (56)
	for frame: int in range(120):                       # 2 s: fades done
		_registry.update(DT)
	var expected: Array[int] = [6, 7, 8, 9]              # x = 42 .. 63, the four nearest to x = 50
	for i: int in range(20):
		assert_eq(_lamps[i].shadow_enabled, expected.has(i), "lamp %d" % i)
		if expected.has(i):
			assert_almost(_lamps[i].shadow_opacity, 1.0, 0.001, "lamp %d opacity" % i)
	# Move on: after the fades the set follows the camera.
	_camera.position = Vector3(110.0, 1.7, 3.0)
	for frame: int in range(240):
		_registry.update(DT)
	var expected2: Array[int] = [14, 15, 16, 17]
	for i: int in range(20):
		assert_eq(_lamps[i].shadow_enabled, expected2.has(i), "after move lamp %d" % i)


## The inn's hearth: from the yard nearer small lamps would take every slot, and its light would lie on the ground outside.
func test_a_ranked_lamp_goes_before_nearer_ones() -> void:
	_lamps[4].set_meta(LampRegistry.RANK, 0.5)         # x = 28, 22 m away: counts as 11
	_camera.position = Vector3(50.0, 1.7, 3.0)
	for frame: int in range(120):
		_registry.update(DT)
	var expected: Array[int] = [4, 6, 7, 8]
	for i: int in range(20):
		assert_eq(_lamps[i].shadow_enabled, expected.has(i), "lamp %d" % i)


func test_switch_fades_over_half_a_second() -> void:
	_camera.position = Vector3(0.0, 1.7, 3.0)
	for frame: int in range(120):
		_registry.update(DT)
	assert_true(_lamps[0].shadow_enabled and _lamps[3].shadow_enabled)
	_camera.position = Vector3(133.0, 1.7, 3.0)
	for frame: int in range(15):                        # 0.25 s: a quarter-way down, not yet off
		_registry.update(DT)
	assert_true(_lamps[0].shadow_enabled, "leaving lamp still casts")
	assert_true(_lamps[0].shadow_opacity < 1.0 and _lamps[0].shadow_opacity > 0.0, "and is fading")
	for frame: int in range(40):
		_registry.update(DT)
	assert_false(_lamps[0].shadow_enabled, "gone after the fade")


## MOOD-3: a faint point or a lamp that is off takes no slot from the room's flame.
func test_faint_and_hidden_lamps_take_no_shadow() -> void:
	_camera.position = Vector3(0.0, 1.7, 3.0)
	_lamps[0].light_energy = 0.07
	_lamps[1].visible = false
	for frame: int in range(120):
		_registry.update(DT)
	assert_false(_lamps[0].shadow_enabled, "faint")
	assert_false(_lamps[1].shadow_enabled, "hidden")
	assert_true(_lamps[2].shadow_enabled and _lamps[5].shadow_enabled, "the next burning ones")


func test_a_lamp_far_off_takes_no_slot() -> void:
	var limit: float = _lamps[0].omni_range + _registry.tuning.lamp_shadow_far_m
	_camera.position = Vector3(-(limit + 2.0), 2.5, 0.0)    # even the nearest lamp is past its range + the far value
	assert_eq(_registry.wanted_lamps().size(), 0)
	_camera.position = Vector3(-(limit - 1.0), 2.5, 0.0)    # only lamp 0 is inside it
	var wanted: Array[Light3D] = _registry.wanted_lamps()
	assert_eq(wanted.size(), 1)
	assert_true(wanted.has(_lamps[0]))
	_lamps[1].omni_range = 20.0                             # a longer reach counts from farther off
	assert_eq(_registry.wanted_lamps().size(), 2)


func test_the_graphics_level_sets_the_number_while_the_game_runs() -> void:
	_camera.position = Vector3(50.0, 1.7, 3.0)
	for frame: int in range(120):
		_registry.update(DT)
	assert_eq(_count_shadows(), 4, "High")
	Settings.graphics_level = 2
	for frame: int in range(120):
		_registry.update(DT)
	assert_eq(_count_shadows(), 8, "Cinematic")
	Settings.graphics_level = 0
	for frame: int in range(15):
		_registry.update(DT)
	assert_eq(_count_shadows(), 8, "the surplus fades, it is not cut")
	var fading: int = 0
	for lamp: OmniLight3D in _lamps:
		if lamp.shadow_enabled and lamp.shadow_opacity < 1.0:
			fading += 1
	assert_eq(fading, 4)
	for frame: int in range(40):
		_registry.update(DT)
	assert_eq(_count_shadows(), 4, "Low")
