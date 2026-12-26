extends TestCase
## LORE-4: the snow line of the valley walls. Its schedule over the two nights, the wedges that only change out of sight,
## what takes snow at all, and a new run.

const NOON: float = 12.0
const EVENING: float = 21.0
const SMALL_HOURS: float = 2.0
const CAMERAS: int = 500

var _nodes: Array[Node] = []


func before_each() -> void:
	Game.new_game(1)
	Clock.set_hour(NOON)


func after_each() -> void:
	for n: Node in _nodes:
		n.get_parent().remove_child(n)
		n.free()
	_nodes.clear()
	for material: ShaderMaterial in SnowLine.materials():
		material.set_shader_parameter(&"snow_on", 0.0)
	Game.new_game(1)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _line() -> SnowLine:
	var line: SnowLine = SnowLine.new()
	_tree().root.add_child(line)
	line.set_process(false)
	_nodes.append(line)
	return line


func _height(level: int) -> float:
	return SnowLineRules.height_of(level, (load(SnowLine.TUNING_PATH) as SnowLineTuning).heights)


func _night(day: int) -> void:
	Game.state.time.day = day
	Clock.set_hour(EVENING)


func test_six_heights_each_lower_and_the_last_above_the_treetops() -> void:
	var t: SnowLineTuning = load(SnowLine.TUNING_PATH) as SnowLineTuning
	assert_eq(t.heights.size(), 6)
	for i: int in range(1, 6):
		assert_true(t.heights[i] <= t.heights[i - 1] - 14.0, "level %d lower" % (i + 1))
	assert_true(t.heights[5] >= 45.0 and t.heights[5] <= 60.0, "just above the roofs and the trees of the floor")
	assert_true(t.lowest_m >= 40.0, "the ragged edge stays up")


func test_it_comes_down_over_two_nights() -> void:
	var line: SnowLine = _line()
	assert_almost(line.sync(), _height(1), 0.01, "a new run stands at its level")
	Soul.debug_set_shadow(3)
	var half: float = (_height(1) + _height(3)) * 0.5
	assert_almost(line.sync(), _height(1), 0.01, "nothing moves by day")
	_night(0)
	assert_almost(line.sync(), half, 0.01, "half way the first night")
	Clock.set_hour(SMALL_HOURS)
	assert_almost(line.sync(), half, 0.01, "past midnight is the same night")
	Clock.wake_to_dawn()
	assert_almost(line.sync(), half, 0.01, "slept to dawn: still the first night's height")
	_night(1)
	assert_almost(line.sync(), _height(3), 0.01, "the rest on the second night")
	_night(4)
	assert_almost(line.sync(), _height(3), 0.01, "and there it stops")


func test_sleeping_through_both_nights_and_jumps() -> void:
	var line: SnowLine = _line()
	line.sync()
	Soul.debug_set_shadow(4)
	Clock.wake_to_dawn()
	Clock.wake_to_dawn()
	assert_almost(line.sync(), _height(4), 0.01, "two nights gone by in jumps")


func test_a_rise_in_the_night_counts_the_nights_that_follow() -> void:
	var line: SnowLine = _line()
	_night(0)
	line.sync()
	Soul.debug_set_shadow(3)
	assert_almost(line.sync(), _height(1), 0.01)
	_night(1)
	assert_almost(line.sync(), (_height(1) + _height(3)) * 0.5, 0.01)
	_night(2)
	assert_almost(line.sync(), _height(3), 0.01)


func test_a_second_rise_goes_on_from_where_it_is_and_it_never_goes_up() -> void:
	var line: SnowLine = _line()
	line.sync()
	Soul.debug_set_shadow(3)
	_night(0)
	var half: float = line.sync()
	Game.state.time.day = 1
	Clock.set_hour(NOON)
	Soul.debug_set_shadow(5)
	assert_almost(line.sync(), half, 0.01, "no step back up and none yet down")
	_night(1)
	assert_almost(line.sync(), (half + _height(5)) * 0.5, 0.01)
	Soul.debug_set_shadow(2)
	_night(6)
	assert_almost(line.sync(), (half + _height(5)) * 0.5, 0.01, "a lower level does not lift the snow")


func test_saves_between_the_nights() -> void:
	var line: SnowLine = _line()
	line.sync()
	Soul.debug_set_shadow(3)
	_night(0)
	line.sync()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	Game.new_game(1)
	Game.state = GameState.from_dict(saved)
	line.snap()
	assert_almost(SnowLine.shown()[0], (_height(1) + _height(3)) * 0.5, 0.01, "loaded: every wedge at once")
	_night(1)
	assert_almost(line.sync(), _height(3), 0.01)


func test_shadow_six_is_there_at_once() -> void:
	var line: SnowLine = _line()
	Soul.debug_set_shadow(5)
	line.snap()
	var ending: Enums.Ending = 0 as Enums.Ending
	assert_true(Soul.begin_ending(ending), "the Reckoning begins")
	assert_eq(Soul.shadow(), 6)
	for y: float in SnowLine.shown():
		assert_almost(y, _height(6), 0.01, "every wedge, seen or not")
	assert_eq(Game.state.run.flags[SnowLine.FLAG_HEIGHT], roundi(_height(6) * 100.0))
	Clock.hold(&"last_night", false)


func test_a_new_run_starts_at_its_own_level() -> void:
	var line: SnowLine = _line()
	Soul.debug_set_shadow(6)
	line.snap()
	Game.state = NextRun.make(Game.state, Clock.tuning.start_hour)
	line.snap()
	for y: float in SnowLine.shown():
		assert_almost(y, _height(Soul.shadow()), 0.01)
	assert_true(SnowLine.shown()[0] > _height(6) + 35.0, "back up in the new run")


func test_the_boxes_are_built_with_the_node_and_a_step_is_cheap() -> void:
	SnowLine._boxes = []
	var line: SnowLine = _line()
	assert_eq(SnowLine._boxes.size(), SnowLine.SECTORS, "built in _ready, behind the loading screen")
	var held: Array[ShaderMaterial] = SnowLine.materials()   # as the drawn valley holds them: else every step reads them from the disk
	var held_tuning: Resource = load(SnowLine.TUNING_PATH)
	assert_true(not held.is_empty() and held_tuning != null, "what a step feeds")
	var camera: Camera3D = Camera3D.new()
	camera.far = 4000.0
	_tree().root.add_child(camera)
	_nodes.append(camera)
	camera.global_position = Vector3(0.0, 2.0, 100.0)
	var worst_us: int = 0
	var stepped: int = 0
	for i: int in 16:
		SnowLine.show_all(_height(1))
		Game.state.run.flags[SnowLine.FLAG_HEIGHT] = roundi(_height(3) * 100.0)
		camera.rotation = Vector3(0.0, TAU * float(i) / 16.0, 0.0)
		await _tree().process_frame
		var from: int = Time.get_ticks_usec()
		stepped += line.step(camera).size()
		worst_us = maxi(worst_us, Time.get_ticks_usec() - from)
	print("[SNOW] worst step %.2f ms, %d wedges stepped in 16 looks" % [worst_us / 1000.0, stepped])
	assert_true(stepped > 0, "wedges stepped")
	assert_true(worst_us < 8000, "a look with a step costs %d us" % worst_us)


func test_no_wedge_changes_in_view() -> void:
	var line: SnowLine = _line()
	var tuning: SnowLineTuning = load(SnowLine.TUNING_PATH) as SnowLineTuning
	var ground: PackedVector3Array = PackedVector3Array()
	for path: String in FarHaze.BACKDROP_MESHES:
		var verts: PackedVector3Array = (load(path) as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i: int in range(0, verts.size(), 3):
			ground.append(verts[i])
	var camera: Camera3D = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.far = 4000.0
	_tree().root.add_child(camera)
	camera.make_current()
	_nodes.append(camera)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 41
	var stepped_total: int = 0
	var held_total: int = 0
	var seen_wrong: int = 0
	for c: int in CAMERAS:
		var level: int = rng.randi_range(1, 4)
		var from_y: float = _height(level)
		var to_y: float = _height(level + 1)
		SnowLine.show_all(from_y)
		Game.state.run.flags[SnowLine.FLAG_HEIGHT] = roundi(to_y * 100.0)
		camera.fov = rng.randf_range(45.0, 100.0)
		camera.global_position = Vector3(rng.randf_range(-100.0, 100.0), rng.randf_range(-8.0, 30.0), rng.randf_range(-100.0, 400.0))
		camera.rotation = Vector3(rng.randf_range(-0.6, 0.9), rng.randf_range(-PI, PI), 0.0)
		await _tree().process_frame
		var stepped: Array[int] = line.step(camera)
		stepped_total += stepped.size()
		held_total += SnowLine.SECTORS - stepped.size()
		var changed: PackedByteArray = PackedByteArray()
		changed.resize(SnowLine.SECTORS)
		for i: int in stepped:
			changed[i] = 1
		var planes: Array[Plane] = camera.get_frustum()
		for v: Vector3 in ground:
			if v.y < to_y - 100.0 or v.y > from_y + 100.0:
				continue
			var k: int = floori(SnowLine.sector_of(Vector2(v.x, v.z)))
			if changed[k % SnowLine.SECTORS] == 0 and changed[(k + 1) % SnowLine.SECTORS] == 0:
				continue
			var inside: bool = true
			for p: Plane in planes:
				if p.distance_to(v) > 0.0:
					inside = false
					break
			if inside:
				seen_wrong += 1
	assert_eq(seen_wrong, 0, "ground that changed while the camera saw it")
	assert_true(stepped_total > CAMERAS, "wedges behind the camera do step (%d, held %d)" % [stepped_total, held_total])
	assert_true(held_total > CAMERAS, "wedges in view wait")
	print("[SNOW] cameras=%d stepped=%d held=%d seen_wrong=%d margin=%.0f" % [CAMERAS, stepped_total, held_total, seen_wrong, tuning.margin_m])


func test_nothing_on_the_slice_takes_snow() -> void:
	SnowLine.apply_level(6)
	for material: ShaderMaterial in [FarHaze.tree_material(true), FarHaze.south_tree_material(), FarHaze.stand_in_material()]:
		var value: Variant = material.get_shader_parameter(&"snow_on")
		var on: float = 0.0
		if value != null:
			on = value
		assert_true(is_zero_approx(on), "the slice's trees and stand-ins stay as they are")
	for path: String in FarHaze.BACKDROP_MESHES:
		var verts: PackedVector3Array = (load(path) as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var inside: int = 0
		for v: Vector3 in verts:
			for rect: Rect2 in FarForest.RECTS:
				if rect.grow(-20.0).has_point(Vector2(v.x, v.z)):
					inside += 1
		assert_eq(inside, 0, "the backdrop has no ground on the slice (%s)" % path)
	# The shader fades the snow out toward the slice: its two rectangles are the far forest's.
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/snow_line.gdshaderinc")
	for rect: Rect2 in FarForest.RECTS:
		var want: String = "abs(p - vec2(%.1f, %.1f)) - vec2(%.1f, %.1f)" % [rect.get_center().x, rect.get_center().y,
				rect.size.x * 0.5, rect.size.y * 0.5]
		assert_true(code.contains(want), "the shader knows the slice: " + want)
