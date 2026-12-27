extends TestCase
## The arrows in the Dance of Death (game-design.md 12.4; DanceOfDeath): who gets one and when, for this run and the next,
## and never while the wall is looked at. Uses a painting of its own (tests/fixtures/dance), and the real one where present.

const FIXTURE: String = "res://tests/fixtures/dance/dance.json"

var _made: Array[Node] = []


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	for n: Node in _made:
		if is_instance_valid(n):
			n.free()
	_made.clear()
	Game.new_game(1)


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _wall(path: String = FIXTURE) -> DanceOfDeath:
	var d: DanceOfDeath = DanceOfDeath.new()
	d.data_path = path
	d.set_physics_process(false)
	_root().add_child(d)
	_made.append(d)
	return d


func _dawn() -> void:
	Clock.wake_to_dawn()


func _camera(at: Vector3, towards: Vector3) -> Camera3D:
	var cam: Camera3D = Camera3D.new()
	_root().add_child(cam)
	_made.append(cam)
	cam.look_at_from_position(at, towards)
	cam.current = true
	return cam


func test_the_thirteen_are_the_painting_s_figures() -> void:
	var cast: Array[StringName] = DanceOfDeath.cast()
	assert_eq(cast.size(), 13)
	for path: String in [FIXTURE, DanceOfDeath.DATA_PATH]:
		if not FileAccess.file_exists(path):
			continue
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var ids: Array[StringName] = []
		for entry: Variant in JsonUtil.get_array(data, "figures"):
			var figure: Dictionary = entry
			ids.append(StringName(JsonUtil.get_string(figure, "id")))
		for id: StringName in cast:
			assert_true(ids.has(id), "%s has a figure in %s" % [id, path])
		assert_eq(ids.size(), 15, "13, the child and the devil")
	for id: StringName in cast:
		if id != DanceOfDeath.INQUISITOR and id != DanceOfDeath.MICLET:
			assert_true(Content.has_def(id), "%s is a person of the content" % id)


func test_an_arrow_stands_at_the_next_dawn() -> void:
	var d: DanceOfDeath = _wall()
	Game.kill_npc(&"npc_baker", &"player", 0)
	d.refresh()
	assert_eq(d.arrows.size(), 0, "not on the day itself")
	_dawn()
	assert_eq(d.arrows.keys(), [&"npc_baker"], "with the new day")
	Game.kill_npc(&"amb_01", &"", 0)
	_dawn()
	assert_eq(d.arrows.size(), 1, "no figure for the others")


func test_every_one_of_the_thirteen_but_never_child_or_devil() -> void:
	var d: DanceOfDeath = _wall()
	for id: StringName in DanceOfDeath.cast():
		Game.state.valley.dead_npcs[id] = 0
	Game.state.valley.dead_npcs[&"child"] = 0
	Game.state.valley.dead_npcs[&"devil"] = 0
	_dawn()
	assert_eq(d.arrows.size(), 13)
	assert_false(d.arrows.has(&"child"))
	assert_false(d.arrows.has(&"devil"))
	var arrow: Node3D = d.arrows[&"npc_priest"]
	assert_eq(arrow.find_children("*", "CollisionObject3D", true, false).size(), 0, "nothing to hit or take")
	assert_eq(arrow.find_children("*", "Interactable", true, false).size(), 0)
	var meshes: Array[Node] = arrow.find_children("*", "MeshInstance3D", true, false)
	assert_true(meshes.size() > 1)
	for n: Node in meshes:
		var m: StandardMaterial3D = (n as MeshInstance3D).material_override as StandardMaterial3D
		assert_true(m != null and m.albedo_color.get_luminance() < 0.1, "black")


func test_the_head_is_in_the_breast_and_the_angle_is_its_own() -> void:
	var d: DanceOfDeath = _wall()
	Game.state.valley.dead_npcs[&"npc_priest"] = 0
	Game.state.valley.dead_npcs[&"npc_baker"] = 0
	_dawn()
	var a: Node3D = d.arrows[&"npc_priest"]
	var shaft: Node3D = a.get_node("Arrow") as Node3D
	var tip: Vector3 = a.transform * (shaft.transform * Vector3(0.0, 0.0, -DanceOfDeath.ARROW_LENGTH_M))
	assert_almost(tip.x, 4.0 - DanceOfDeath.SUNK_M, 0.001, "a few centimetres in")
	assert_almost(tip.y, 1.0 + 1.25, 0.001)
	assert_almost(tip.z, 4.0 - (0.5 + 2 * 0.55), 0.001)
	assert_true((a.transform * shaft.transform.origin).x > 4.4, "the rest stands out of the wall")
	var other: Node3D = d.arrows[&"npc_baker"].get_node("Arrow") as Node3D
	assert_false(other.basis.is_equal_approx(shaft.basis), "each at its own angle")


func test_loading_shows_them_at_once_and_so_does_the_next_run() -> void:
	Game.kill_npc(&"npc_hunter", &"player", 0)
	_dawn()
	var valley: Dictionary = JSON.parse_string(JSON.stringify(Game.state.valley.to_dict()))
	var day: int = Game.state.time.day
	Game.new_game(1)
	Game.state.valley = ValleyState.from_dict(valley)
	Game.state.time.day = day
	_camera(Vector3(12.0, 1.7, 0.0), Vector3(4.0, 2.0, 0.0))
	assert_eq(_wall().arrows.keys(), [&"npc_hunter"], "as loaded, in view or not")
	Game.state = NextRun.make(Game.state, 18.5)
	assert_eq(_wall().arrows.keys(), [&"npc_hunter"], "the next run")


func test_not_while_the_wall_is_looked_at() -> void:
	var d: DanceOfDeath = _wall()
	var cam: Camera3D = _camera(Vector3(14.0, 1.7, 0.0), Vector3(4.0, 2.0, 0.0))
	Game.kill_npc(&"npc_carter", &"", 0)
	_dawn()
	assert_true(d.in_view(cam))
	assert_eq(d.arrows.size(), 0, "waits")
	# the edge of the picture is still looked at
	cam.look_at_from_position(Vector3(14.0, 1.7, 0.0), Vector3(14.0 - 10.0 * cos(deg_to_rad(52.0)), 1.7, 10.0 * sin(deg_to_rad(52.0))))
	assert_true(d.in_view(cam), "with the margin")
	d.refresh()
	assert_eq(d.arrows.size(), 0)
	cam.look_at_from_position(Vector3(14.0, 1.7, 0.0), Vector3(30.0, 1.7, 0.0))
	assert_false(d.in_view(cam))
	d.refresh()
	assert_eq(d.arrows.size(), 1, "once the wall is out of view")
	Game.kill_npc(&"npc_priest", &"", 0)
	cam.look_at_from_position(Vector3(120.0, 1.7, 0.0), Vector3(4.0, 2.0, 0.0))
	_dawn()
	assert_eq(d.arrows.size(), 2, "far off, the fog hides it")


func test_miclet_and_the_inquisitor_by_their_flags() -> void:
	var d: DanceOfDeath = _wall()
	Game.state.miclet.dead = true
	Game.state.church.inquisitor_dead = true
	d.refresh()
	assert_eq(d.arrows.size(), 0)
	assert_eq(Game.state.valley.dead_npcs[DanceOfDeath.MICLET], Clock.day(), "noticed today")
	_dawn()
	assert_eq(d.arrows.size(), 2)
	Game.state = NextRun.make(Game.state, 18.5)
	assert_eq(_wall().arrows.size(), 2, "and in the next run, at once")


func test_no_painting_no_arrows() -> void:
	Game.state.valley.dead_npcs[&"npc_priest"] = 0
	_dawn()
	for path: String in ["res://tests/fixtures/dance/none.json", "res://tests/fixtures/dance/broken.json"]:
		var d: DanceOfDeath = _wall(path)
		d.refresh()
		assert_eq(d.arrows.size(), 0)


func test_the_placed_church_has_it() -> void:
	var loader: PlaceLoader = PlaceLoader.new()
	_root().add_child(loader)
	_made.append(loader)
	var found: int = 0
	for n: Node in loader.place(&"poi_church").get_children():
		if n is DanceOfDeath:
			found += 1
	assert_eq(found, 1)
