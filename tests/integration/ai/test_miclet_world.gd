extends AiTestBase
## MOOD-14: the haunting against the real world queries (MicletGround: rays, plants, slope, the read of the vegetation)
## and its wiring into the game: the director in the main scene, the opening, roofs, fights, talk and shots.

const MAIN: String = "res://scenes/main.tscn"


## The real queries on a ground that rises `rise` metres per metre toward +X.
class Ramp:
	extends MicletGround
	var rise: float = 0.0

	func ground_y(x: float, _z: float) -> float:
		return x * rise


class Flat:
	extends MicletGround

	func read_cover() -> void:
		pass

	func ground_y(_x: float, _z: float) -> float:
		return 0.0

	func standable(_p: Vector3, _slope_max_deg: float) -> bool:
		return true

	func visible(_eye: Vector3, _feet: Vector3) -> bool:
		return true

	func depth_behind(_eye: Vector3, _feet: Vector3, max_m: float) -> float:
		return max_m


var _stage: SubViewport                    # its own physics space


func after_each() -> void:
	if _stage != null:
		_stage.get_parent().remove_child(_stage)
		_stage.free()
		_stage = null
	super.after_each()


func _space() -> Node3D:
	tree = Engine.get_main_loop() as SceneTree
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	tree.root.add_child(_stage)
	var at: Node3D = Node3D.new()
	_stage.add_child(at)
	return at


func _wall(at: Node3D, where: Vector3, size: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = where
	at.add_child(body)


func _real(at: Node3D) -> MicletGround:
	var g: MicletGround = MicletGround.new()
	g.world = at.get_world_3d()
	return g


func test_solid_things_hide_it_and_close_its_backdrop() -> void:
	var at: Node3D = _space()
	var g: MicletGround = _real(at)
	var eye: Vector3 = Vector3(0.0, 1.7, 0.0)
	var feet: Vector3 = Vector3(0.0, 0.0, -50.0)
	await frames(3)
	assert_true(g.visible(eye, feet), "open ground")
	assert_almost(g.depth_behind(eye, feet, 40.0), 40.0, 0.5, "nothing behind it")
	assert_true(g.standable(feet, 16.0))
	_wall(at, Vector3(0.0, 2.0, -56.0), Vector3(12.0, 8.0, 1.0))
	_wall(at, Vector3(20.0, 2.0, -25.0), Vector3(6.0, 8.0, 6.0))
	await frames(3)
	assert_true(g.depth_behind(eye, feet, 40.0) < 8.0, "a wall right behind: %.1f" % g.depth_behind(eye, feet, 40.0))
	assert_false(g.visible(eye, Vector3(40.0, 0.0, -50.0)), "a rock on the line")
	assert_false(g.standable(Vector3(20.0, 0.0, -25.0), 16.0), "inside the rock")


func test_plants_hide_it_and_the_walk_along_the_line_misses_none() -> void:
	var at: Node3D = _space()
	var g: MicletGround = _real(at)
	var eye: Vector3 = Vector3(0.0, 1.7, 0.0)
	var feet: Vector3 = Vector3(30.0, 0.0, -40.0)
	await frames(3)
	g.add_cover(Vector2(18.0, -24.0), 1.5, 0.4)
	assert_true(g.visible(eye, feet), "a low fern hides nothing")
	g.add_cover(Vector2(18.0, -24.0), 1.5, 3.0)
	assert_false(g.visible(eye, feet), "a bush on the line")
	assert_false(g.standable(Vector3(18.0, 0.0, -24.0), 16.0), "nor can it stand in one")
	# against every plant looked at: the cells walked along the line lose nothing
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var plants: MicletGround = _real(at)
	var list: Array[Vector3] = []
	for i: int in range(120):
		var p: Vector3 = Vector3(rng.randf_range(-60.0, 60.0), rng.randf_range(-60.0, 60.0), rng.randf_range(0.3, 3.0))
		list.append(p)
		plants.add_cover(Vector2(p.x, p.y), p.z, 30.0)
	var wrong: int = 0
	var hidden: int = 0
	for i: int in range(200):
		var a: Vector2 = Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-60.0, 60.0))
		var b: Vector2 = Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-60.0, 60.0))
		var want: bool = false
		for p: Vector3 in list:
			var c: Vector2 = Vector2(p.x, p.y)
			want = want or Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < p.z
		hidden += 1 if want else 0
		wrong += 1 if plants._covered(Vector3(a.x, 1.0, a.y), Vector3(b.x, 1.0, b.y), 0.0) != want else 0
	assert_eq(wrong, 0)
	assert_true(hidden > 40 and hidden < 190, "%d of 200 lines hidden" % hidden)


func test_it_does_not_stand_on_a_steep_slope() -> void:
	var at: Node3D = _space()
	var g: Ramp = Ramp.new()
	g.world = at.get_world_3d()
	await frames(3)
	var p: Vector3 = Vector3(0.0, 0.0, -40.0)
	g.rise = tan(deg_to_rad(10.0))
	assert_true(g.standable(p, 16.0), "a gentle slope")
	g.rise = tan(deg_to_rad(22.0))
	assert_false(g.standable(p, 16.0), "a steep one")


func test_the_plants_are_read_off_the_main_thread() -> void:
	var at: Node3D = _space()
	var g: MicletGround = _real(at)
	g.read_cover_async()
	for i: int in range(3000):
		if g.cover_ready():
			break
		await tree.process_frame
	assert_true(g.cover_ready())
	assert_true(g._cover.size() > 100, "%d cells with plants" % g._cover.size())


## A tall pine is a bare trunk with its own body: it is not read as a fir's wide crown. The low firs between them still are.
func test_tall_pines_are_trunks_not_crowns() -> void:
	var g: MicletGround = MicletGround.new()
	g.read_cover()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VegetationField.DATA_PATH))
	var names: Array = JsonUtil.get_array(data, "species")
	var seen: Dictionary[bool, int] = {true: 0, false: 0}
	var wrong: int = 0
	for entry: Variant in JsonUtil.get_array(data, "cells"):
		var cell: Dictionary = entry
		var d: Array = JsonUtil.get_array(cell, "d")
		for i: int in range(0, d.size() - MicletGround.FLOATS_PER_PLANT + 1, MicletGround.FLOATS_PER_PLANT):
			var species_name: String = str(names[JsonUtil.to_int(d[i])])
			if not species_name.begins_with("pine"):
				continue
			var tall: bool = species_name.begins_with("pine-tall")
			var at: Vector2 = Vector2(JsonUtil.to_float(d[i + 1]), JsonUtil.to_float(d[i + 3]))
			var held: bool = false
			for c: Vector4 in g._cover.get(Vector2i(floori(at.x / MicletGround.CELL_M), floori(at.y / MicletGround.CELL_M)), PackedVector4Array()):
				held = held or Vector2(c.x, c.y).distance_to(at) < 0.005
			seen[tall] += 1
			wrong += 1 if held == tall else 0
	assert_true(seen[true] > 300 and seen[false] > 300, "tall pines and firs in the data %s" % seen)
	assert_eq(wrong, 0, "firs hide a wolf, tall pines do not")


func test_the_main_scene_has_it_and_nothing_comes_during_the_opening() -> void:
	var at: Node3D = _space()
	var main: GameMain = (load(MAIN) as PackedScene).instantiate() as GameMain
	at.add_child(main)
	for i: int in range(2400):
		if main.is_ready_to_play:
			break
		await tree.physics_frame
	var d: MicletDirector = MicletDirector.current(tree)
	assert_not_null(d, "the game makes the director")
	if d == null:
		return
	assert_eq(d.player, main.player)
	assert_eq(d.opening, main.opening, "it knows the opening")
	d.process_mode = Node.PROCESS_MODE_DISABLED
	d.ground = Flat.new()
	Soul.debug_set_shadow(2)
	Game.state.time.hour = 3.0
	Game.state.time.weather = Enums.Weather.CLEAR
	var view: MicletView = d.player_view()
	view.blocked = false
	view.eye = Transform3D(Basis.looking_at(Vector3(1.0, 0.0, 0.0), Vector3.UP), Vector3(140.0, 1.7, 205.0))
	for i: int in range(200):
		d.step(0.25, view)
	assert_null(d.wolf, "the opening is not over")
	main.opening.stage = OpeningDirector.Stage.DONE
	for i: int in range(2000):
		if d.wolf != null:
			break
		d.step(0.25, view)
	assert_not_null(d.wolf, "the first night after it")
	assert_true(Game.state.miclet.opening_over, "and the save remembers")


func _yard_director() -> MicletDirector:
	await make_world(4)
	Clock.reset_to_start()      # the yard holds the clock, which blocks the haunting
	Soul.debug_set_shadow(2)
	var d: MicletDirector = MicletDirector.make(arena, player)
	d.ground = Flat.new()
	return d


func test_a_roof_a_fight_and_a_talk_block_it() -> void:
	var d: MicletDirector = await _yard_director()
	assert_false(d.player_view().blocked, "the open yard")
	for other: Node in tree.get_nodes_in_group(WeatherSystem.GROUP):
		other.remove_from_group(WeatherSystem.GROUP)
	var weather: WeatherSystem = WeatherSystem.new()
	weather.follow_tree = false
	weather.follow_clock = false
	arena.add_child(weather)
	weather.set(&"_indoors", true)
	assert_true(d.player_view().blocked, "indoors")
	weather.set(&"_indoors", false)
	assert_false(d.player_view().blocked)
	Bus.dialogue_started.emit(&"npc_baker")
	assert_true(d.player_view().blocked, "a talk")
	Bus.dialogue_ended.emit(&"npc_baker")
	assert_false(d.player_view().blocked)
	player.wounds.note_combat()
	assert_true(d.player_view().blocked, "a fight outside the waves")


func test_the_players_shot_reaches_it() -> void:
	var d: MicletDirector = await _yard_director()
	var view: MicletView = d.player_view()
	var forward: Vector3 = -view.eye.basis.z
	d.place(player.global_position + Vector3(forward.x, 0.0, forward.z).normalized() * 50.0, view)
	d.set_physics_process(false)
	player.combat.ranged.shot.emit(&"proj_bolt", 40.0, 10.0)
	d.step(0.05, d.player_view())
	assert_eq(d.last_reason, MicletRules.LEAVE_SHOT)


func test_an_ambush_breaking_sends_it_off_but_never_in_one_frame() -> void:
	var d: MicletDirector = await _yard_director()
	var view: MicletView = d.player_view()
	var forward: Vector3 = -view.eye.basis.z
	var wolf: GreyWolf = d.place(player.global_position + Vector3(forward.x, 0.0, forward.z).normalized() * 50.0, view)
	d.set_physics_process(false)
	for i: int in range(40):
		d.step(0.05, d.player_view())
	view = d.player_view()
	view.blocked = true
	d.step(0.05, view)
	assert_eq(d.wolf, wolf, "still there")
	assert_eq(d.last_reason, MicletRules.LEAVE_BLOCKED)
	var steps: int = 0
	var lead: float = 0.0
	while d.wolf != null and steps < 200:
		d.step(0.05, view)
		steps += 1
		if d.wolf != null and steps == 6:
			lead = absf(wolf.turned().x) - absf(wolf.turned().z)
	var want: float = MicletRules.leave_s(d.tuning) / d.tuning.hurry_pace
	assert_almost(steps * 0.05, want, 0.15, "it turns and fades, faster")
	assert_true(lead > 0.1, "the head leads the hips: %.2f rad" % lead)


func test_the_turn_takes_about_a_second_head_first() -> void:
	var t: MicletTuning = load(MicletTuning.PATH) as MicletTuning
	assert_true(t.turn_s >= 0.9 and t.turn_s <= 1.2, "%.2f s" % t.turn_s)
	var at: Node3D = _space()
	var wolf: GreyWolf = GreyWolf.make(t)
	at.add_child(wolf)
	var view: MicletView = MicletView.new()
	view.eye = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.7, 45.0))
	wolf.leave(PI * 0.5)
	var bones: Skeleton3D = wolf.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var last: Vector3 = Vector3.ZERO
	for i: int in range(1, 11):
		wolf.pose(t.turn_s / 10.0, view)
		var now: Vector3 = wolf.turned().abs()
		assert_true(now.x >= now.y - 0.001 and now.y >= now.z - 0.001, "head, shoulders, hips at step %d: %s" % [i, now])
		assert_true(now.x >= last.x - 0.001 and now.z >= last.z - 0.001)
		last = now
	assert_almost(last.z, PI * 0.5, 0.02, "all the way round")


## The model and the values that name its parts agree (a new body is new values): bones, clips, and the eyes where the
## forge put them.
func test_the_tuning_names_the_parts_of_its_body() -> void:
	var t: MicletTuning = load(MicletTuning.PATH) as MicletTuning
	var model: Node3D = _space()
	var body: Node = t.body_scene.instantiate()
	model.add_child(body)
	var bones: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var anim: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var named: Array[StringName] = [t.bone_head]
	named.append_array(t.bones_fore)
	for bone_name: StringName in t.head_turn_bones:
		named.append(bone_name)
	for bone_name: StringName in named:
		assert_true(bones.find_bone(bone_name) >= 0, "bone %s" % bone_name)
	assert_true(anim.has_animation(t.clip_stand) and anim.has_animation(t.clip_step), "%s" % [anim.get_animation_list()])
	var text: String = FileAccess.get_file_as_string(t.body_scene.resource_path.replace("scenes/props", "assets/forged").replace(".tscn", ".json"))
	var report: Dictionary = JSON.parse_string(text)
	var right: Array = JsonUtil.get_array(JsonUtil.get_dict(report, "eyes_godot"), "eye_r")
	var at: Vector3 = JsonUtil.to_vec3(right)
	at.x = absf(at.x)
	assert_true(at.distance_to(t.eye_offset) < 0.01, "eyes at %s, tuned %s" % [at, t.eye_offset])


func test_an_unseen_wolf_howls_at_most_twice_a_night() -> void:
	var d: MicletDirector = await _yard_director()
	var view: MicletView = d.player_view()
	var forward: Vector3 = -view.eye.basis.z
	var feet: Vector3 = player.global_position + Vector3(forward.x, 0.0, forward.z).normalized() * 50.0
	var howls: int = 0
	for i: int in range(4):
		Audio.last_cue = &""
		d.place(feet, view)
		d.dismiss()
		howls += 1 if Audio.last_cue == d.tuning.howl_cue else 0
	assert_eq(howls, 2)
