extends TestCase
## MOOD-8: how many hides hang in the square at each Shadow level, when a new one appears, and that a saved game brings back the same.

const SQUARE_PATH: String = "res://scenes/world/buildings/poi_square__hides.tscn"
const NOON: float = 12.0
const MIDNIGHT: float = 23.5
const FIRST_LIGHT: float = 5.0
const WANTED: Array[int] = [2, 3, 4, 5, 6, 7, 7]        # Shadow 0 to 6

var _nodes: Array[Node] = []


func after_each() -> void:
	for n: Node in _nodes:
		n.get_parent().remove_child(n)
		n.free()
	_nodes.clear()
	Game.new_game(1)
	Clock.set_hour(NOON)


func _square() -> HideFrames:
	var square: Node3D = (load(SQUARE_PATH) as PackedScene).instantiate() as Node3D
	(Engine.get_main_loop() as SceneTree).root.add_child(square)
	_nodes.append(square)
	return square.get_node("HideFrames") as HideFrames


## A camera at `at` that looks along `yaw` degrees.
func _eye(at: Vector3, yaw: float) -> void:
	var camera: Camera3D = Camera3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(camera)
	camera.global_position = at
	camera.rotation_degrees.y = yaw
	camera.make_current()
	_nodes.append(camera)


func _visible(frames: HideFrames) -> int:
	var n: int = 0
	for child: Node in frames.get_children():
		if (child as Node3D).visible:
			n += 1
	return n


func test_two_hides_at_shadow_zero_and_one_more_per_level() -> void:
	var tuning: HideFramesTuning = load(HideFrames.TUNING_PATH) as HideFramesTuning
	for shadow: int in range(WANTED.size()):
		assert_eq(tuning.count_for(shadow), WANTED[shadow], "hides at Shadow %d" % shadow)


## As the owner approved it: a new run starts at Shadow 1, so three hides hang from the first hour on, and from Shadow 5 on, the ending's
## level too, all seven.
func test_a_new_run_shows_three_hides_and_shadow_five_and_up_seven() -> void:
	Game.new_game(1)
	assert_eq(Soul.shadow(), 1, "a new run starts at Shadow 1")
	var frames: HideFrames = _square()
	assert_eq(_visible(frames), 3, "a new run")
	assert_eq(frames.shown(), 3)
	after_each()
	for level: int in range(5, Soul.soul_tuning.ending_shadow + 1):
		Game.new_game(1)
		Game.state.run.shadow_start = level
		assert_eq(Soul.shadow(), level)
		var later: HideFrames = _square()
		assert_eq(_visible(later), 7, "Shadow %d" % level)
		assert_eq(later.shown(), 7)
		after_each()


func test_the_square_shows_the_hides_of_its_level() -> void:
	for level: int in range(1, 6):
		Game.new_game(1)
		Soul.debug_set_shadow(level)
		var frames: HideFrames = _square()
		assert_eq(frames.get_child_count(), WANTED[5], "places for all hides")
		assert_eq(_visible(frames), WANTED[level], "Shadow %d" % level)
		assert_eq(frames.shown(), WANTED[level])
		after_each()                                            # the old world is gone before the next run starts


func test_the_places_are_fixed_and_no_two_are_turned_alike() -> void:
	var first: Array[Transform3D] = []
	var frames: HideFrames = _square()
	for child: Node in frames.get_children():
		first.append((child as Node3D).transform)
	var second: HideFrames = _square()
	for i: int in range(first.size()):
		assert_true((second.get_child(i) as Node3D).transform.is_equal_approx(first[i]), "hide %d stands where it stood" % (i + 1))
		for j: int in range(i):
			var turn: float = absf(rad_to_deg(angle_difference(first[i].basis.get_euler().y, first[j].basis.get_euler().y)))
			assert_true(turn > 1.5, "hides %d and %d are turned differently" % [i + 1, j + 1])
			assert_true(first[i].origin.distance_to(first[j].origin) > 3.0, "hides %d and %d stand apart" % [i + 1, j + 1])


func test_a_new_hide_waits_for_the_night() -> void:
	Game.new_game(1)
	Clock.set_hour(NOON)
	var frames: HideFrames = _square()
	assert_eq(frames.shown(), 3)
	Soul.debug_set_shadow(3)
	frames.step()
	assert_eq(frames.shown(), 3, "nothing changes by day")
	Clock.set_hour(MIDNIGHT)
	frames.step()
	assert_eq(frames.shown(), 5, "at night the skins of Shadow 3 hang")
	assert_eq(_visible(frames), 5)


func test_whoever_slept_the_night_through_finds_the_new_hide() -> void:
	Game.new_game(1)
	Clock.set_hour(NOON)
	var frames: HideFrames = _square()
	Soul.debug_set_shadow(2)
	Clock.set_hour(FIRST_LIGHT)
	frames.step()
	assert_eq(frames.shown(), 4)


func test_no_hide_appears_before_the_players_eyes() -> void:
	Game.new_game(1)
	var frames: HideFrames = _square()
	Clock.set_hour(MIDNIGHT)
	Soul.debug_set_shadow(5)
	_eye(Vector3(0.0, 1.6, 22.0), 0.0)              # from the south lane over the whole square
	frames.step()
	assert_eq(frames.shown(), 3, "the player looks at the square")
	(_nodes[_nodes.size() - 1] as Camera3D).rotation_degrees.y = 180.0
	for i: int in range(3):                                   # the drawn camera follows the turned one a frame later
		await (Engine.get_main_loop() as SceneTree).physics_frame
	frames.step()
	assert_eq(frames.shown(), 7, "the player has turned away")


func test_no_hide_appears_beside_the_player() -> void:
	Game.new_game(1)
	var frames: HideFrames = _square()
	Clock.set_hour(MIDNIGHT)
	Soul.debug_set_shadow(2)
	_eye((frames.get_child(3) as Node3D).global_position + Vector3(0.0, 1.6, 4.0), 180.0)
	frames.step()
	assert_eq(frames.shown(), 3, "too close, even behind the back")


func test_a_loaded_game_shows_the_same_hides() -> void:
	Game.new_game(1)
	Clock.set_hour(NOON)
	var frames: HideFrames = _square()
	Soul.debug_set_shadow(4)                                  # by day: the level is up, the skins are not
	var by_day: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	Clock.set_hour(MIDNIGHT)
	frames.step()
	var by_night: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	assert_eq(frames.shown(), 6)
	Game.state = GameState.from_dict(by_day)
	assert_eq(_square().shown(), 3, "saved before the night: still the old hides")
	Game.state = GameState.from_dict(by_night)
	assert_eq(_square().shown(), 6, "saved after the night: the new hides")


func test_a_new_run_does_not_inherit_the_hides() -> void:
	Game.new_game(1)
	Clock.set_hour(MIDNIGHT)
	var frames: HideFrames = _square()
	Soul.debug_set_shadow(4)
	frames.step()
	assert_eq(frames.shown(), 6)
	Game.new_game(1)                                          # the square stands, the run is another
	Clock.set_hour(NOON)
	for i: int in range(2):                                   # by deeds, as in play, before the square's next look
		Soul.commit_deed(&"deed_murder", Vector3.ZERO, 1, StringName("victim_%d" % i))
	assert_eq(Soul.shadow(), 2, "two murders seen raise the level")
	assert_eq(Game.state.run.flags[HideFrames.FLAG], 3, "the new run remembers its own hides")
	frames.step()
	assert_eq(frames.shown(), 3)


func test_a_hidden_frame_is_not_solid() -> void:
	Game.new_game(1)
	var frames: HideFrames = _square()
	await (Engine.get_main_loop() as SceneTree).process_frame
	for i: int in range(frames.get_child_count()):
		var shapes: Array[Node] = frames.get_child(i).find_children("*", "CollisionShape3D", true, false)
		assert_eq(shapes.size(), 1, "one simple collider")
		for node: Node in shapes:
			assert_eq((node as CollisionShape3D).disabled, i >= 3, "hide %d" % (i + 1))


## The world loses colour from Shadow 4 on (master_world); the hides have a shader of their own that knows no Shadow, so they stay as red
## as at the start.
func test_the_hides_keep_their_red_at_every_shadow_level() -> void:
	var material: ShaderMaterial = load("res://assets/forged/materials/mat_hide.tres") as ShaderMaterial
	assert_eq(material.shader.resource_path, "res://shaders/raw_hide.gdshader")
	assert_false(material.shader.code.contains("g_shadow_level"), "nothing of the Shadow in it")
	var strength: float = material.get_shader_parameter(&"value_gain")
	assert_almost(strength, 0.68, 0.001, "the dark blood red the owner chose")
	assert_true(material.get_shader_parameter(&"lamp_neutral") != null and material.get_shader_parameter(&"lamp_share") != null, "a lamp's light")
