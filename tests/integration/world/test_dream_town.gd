extends TestCase
## The dream village (DreamTown): entering hides the valley and leaving undoes everything, the player has a floor
## everywhere inside the haze, can get to every sleeper, to Mestema and to the well, is brought back to the well's side
## when walking out, hears every line, and the Low graphics level costs less. The whole village sleeps there but the
## watch; the dead stand awake; the far ones cost less.

const MAIN: String = "res://scenes/main.tscn"
const TEXTS: String = "res://content_src/text/dream_town.csv"
const CELL_M: float = 0.5
## Spread over the village: walked to for real.
const WALKED: Array[StringName] = [&"npc_blacksmith", &"npc_innkeeper", &"amb_03", &"amb_30", &"amb_49"]
## Who may stand on dry ground.
const DRY: Array[StringName] = [&"npc_sacristan", &"npc_hunter", &"amb_04", &"amb_07", &"amb_50", &"amb_52"]

var _tree: SceneTree
var _main: GameMain
var _port: SubViewport


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	Game.set_flag(DreamTown.MET_FLAG, false)


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _enter() -> DreamTown:
	var town: DreamTown = (load(DreamTown.SCENE_PATH) as PackedScene).instantiate() as DreamTown
	_main.add_child(town)
	town.enter(_main.player)
	await _frames(10)
	return town


func _at(town: DreamTown) -> Vector3:
	return _main.player.global_position - town.global_position


func _put(town: DreamTown, at: Vector3) -> void:
	_main.player.velocity = Vector3.ZERO
	_main.player.global_position = town.global_position + at
	await _frames(3)


func test_enter_puts_the_player_at_the_well_facing_the_church() -> void:
	var town: DreamTown = await _enter()
	assert_true(town.global_position.y < -500.0, "far below the world")
	assert_true(_at(town).distance_to(DreamTown.SPAWN) < 0.4, "at the well: %s" % _at(town))
	assert_true((-_main.player.global_basis.z).z < -0.9, "facing the church")
	assert_false(_main.world.visible, "the overworld is hidden")
	await _frames(40)
	assert_true(_main.player.is_on_floor(), "on the water")


func test_leave_leaves_nothing_behind() -> void:
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	var sun_mask: int = ctrl.sun.light_cull_mask
	var moon_mask: int = ctrl.moon.light_cull_mask
	var tuning: PlayerTuning = _main.player.tuning
	var depth: int = ctrl.override_depth()
	var connections: int = Settings.graphics_changed.get_connections().size()
	var town: DreamTown = await _enter()
	assert_eq(ctrl.override_depth(), depth + 1, "the look is pushed")
	assert_eq(ctrl.sun.light_cull_mask & DreamPlace.RENDER_LAYER, 0, "the sun stays out")
	town.fade_out_candle(0.1)
	var stood: Vector3 = _main.player.global_position
	town.leave()
	assert_true(_main.player.global_position.distance_to(stood) < 0.01, "leave does not move the player")
	assert_false(town.lights.moon.is_visible_in_tree(), "its moon is out")
	assert_eq(town.reflection.render_target_update_mode, SubViewport.UPDATE_DISABLED, "the mirror stops")
	town.queue_free()
	await _frames(5)
	assert_eq(ctrl.override_depth(), depth, "the look is popped")
	assert_eq(ctrl.sun.light_cull_mask, sun_mask)
	assert_eq(ctrl.moon.light_cull_mask, moon_mask)
	assert_true(_main.player.tuning == tuning, "the player's tuning is back")
	assert_true(_main.world.visible, "the overworld is shown again")
	assert_eq(Settings.graphics_changed.get_connections().size(), connections, "no connection left")
	assert_eq(_tree.get_nodes_in_group(DreamPost.GROUP).size(), 0, "no post-process left")
	assert_eq(_tree.get_nodes_in_group(DreamTown.GROUP).size(), 0, "no town left")


func test_there_is_a_floor_everywhere_within_the_edge() -> void:
	var town: DreamTown = await _enter()
	var space: PhysicsDirectSpaceState3D = town.get_world_3d().direct_space_state
	var holes: Array[Vector2] = []
	var checked: int = 0
	var reach: int = ceili(DreamTown.EDGE_M + DreamTown.EDGE_INN_M)
	for x: int in range(-reach, reach + 1, 2):
		for z: int in range(-reach, reach + 1, 2):
			var p: Vector2 = Vector2(x, z)
			if p.length() > DreamTown.edge_at(p.normalized()):
				continue
			checked += 1
			var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
					town.global_position + Vector3(x, 80.0, z), town.global_position + Vector3(x, -5.0, z), Layers.WORLD)
			var hit: Dictionary = space.intersect_ray(ray)
			var y: float = -INF
			if not hit.is_empty():
				var point: Vector3 = hit["position"]
				y = point.y - town.global_position.y
			if y < DreamTown.FLOOR_Y - 0.02:
				holes.append(p)
	assert_true(checked > 3000, "checked %d places" % checked)
	assert_eq(holes.size(), 0, "no floor at %s" % str(holes.slice(0, 8)))


func test_walking_out_of_the_haze_comes_back_toward_the_well() -> void:
	var town: DreamTown = await _enter()
	var before: int = town.wrapped
	for k: int in range(8):
		var dir: Vector2 = Vector2.from_angle(TAU * float(k) / 8.0 + 0.1)
		var out: Vector2 = dir * (DreamTown.edge_at(dir) + 0.5)
		await _put(town, Vector3(out.x, maxf(town.town.ground_y(out.x, out.y), 0.0) + 0.1, out.y))
		var at: Vector3 = _at(town)
		var flat: Vector2 = Vector2(at.x, at.z)
		assert_true(flat.length() <= DreamTown.edge_at(flat.normalized()), "%d: inside again at %s" % [k, at])
		assert_true(flat.normalized().dot(dir) < -0.5, "%d: on the far side, at %s" % [k, flat])
		var ahead: Vector3 = -_main.player.global_basis.z
		assert_true(Vector2(ahead.x, ahead.z).normalized().dot(-flat.normalized()) > 0.95, "%d: facing the well" % k)
	assert_eq(town.wrapped - before, 8)


func test_every_sleeper_mestema_and_the_well_are_reached_on_foot() -> void:
	var town: DreamTown = await _enter()
	var reached: Dictionary[Vector2i, bool] = _flood(town)
	for one: DreamSleeper in town.sleepers + ([town.mestema] as Array[DreamSleeper]):
		var at: Vector2 = Vector2(one.position.x, one.position.z)
		var near: bool = false
		for x: int in range(-4, 5):
			for z: int in range(-4, 5):
				var cell: Vector2i = Vector2i((at / CELL_M).round()) + Vector2i(x, z)
				near = near or (reached.has(cell) and (Vector2(cell) * CELL_M).distance_to(at) < 1.9)
		assert_true(near, "%s: a way from the well" % one.actor_id)
	var all: Array[DreamSleeper] = [town.mestema]
	for one: DreamSleeper in town.sleepers:
		if WALKED.has(one.actor_id):
			all.append(one)
	assert_eq(all.size(), WALKED.size() + 1)
	for one: DreamSleeper in all:
		var target: Vector2 = Vector2(one.position.x, one.position.z)
		await _put(town, DreamTown.SPAWN)
		var path: PackedVector2Array = _path(town, Vector2(DreamTown.SPAWN.x, DreamTown.SPAWN.z), target, 1.9)
		assert_true(path.size() > 0, "%s: a path from the well" % one.actor_id)
		for step: Vector2 in path:
			if not await _walk_to(town, step):
				break
		var left: float = Vector2(_at(town).x, _at(town).z).distance_to(target)
		assert_true(left < 2.3, "%s: walked to within %.2f m, stopped at %s" % [one.actor_id, left, _at(town)])
	# and back to the well from the last of them
	var back: PackedVector2Array = _path(town, Vector2(_at(town).x, _at(town).z), Vector2.ZERO, 1.8)
	for step: Vector2 in back:
		if not await _walk_to(town, step):
			break
	assert_true(Vector2(_at(town).x, _at(town).z).length() < 2.2, "back at the well: %s" % _at(town))


func test_every_sleeper_has_room_and_stands_in_the_water() -> void:
	var town: DreamTown = await _enter()
	var space: PhysicsDirectSpaceState3D = town.get_world_3d().direct_space_state
	var room: CylinderShape3D = CylinderShape3D.new()
	room.radius = 0.9
	room.height = 1.0
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = room
	query.collision_mask = Layers.WORLD
	var bodies: Array[RID] = []
	for one: DreamSleeper in town.sleepers + ([town.mestema] as Array[DreamSleeper]):
		bodies.append((one.get_node("Body") as StaticBody3D).get_rid())
	query.exclude = bodies
	var stalls: TriangleMesh = town.town.house(&"poi_square").mesh.generate_triangle_mesh()
	for i: int in range(town.roster.size()):
		var e: DreamRoster.Entry = town.roster[i]
		var y: float = town.town.ground_y(e.at.x, e.at.y)
		query.transform = Transform3D(Basis.IDENTITY, town.global_position + Vector3(e.at.x, maxf(y, 0.0) + 1.0, e.at.y))
		assert_true(space.intersect_shape(query, 1).is_empty(), "%s: clear of the walls" % e.who)
		# the square's stalls and posts are not all solid: feel round for them
		for k: int in range(48):
			var spoke: Vector3 = Vector3(0.7, 0.0, 0.0).rotated(Vector3.UP, TAU * float(k % 16) / 16.0)
			var from: Vector3 = Vector3(e.at.x, maxf(y, 0.0) + 0.5 + 0.6 * float(k / 16), e.at.y)
			assert_true(stalls.intersect_segment(from, from + spoke).is_empty(), "%s: clear of the stalls" % e.who)
		assert_true(e.at.length() <= DreamTown.edge_at(e.at.normalized()) - 12.0, "%s: this side of the haze" % e.who)
		assert_true(y <= 0.05 or DRY.has(e.who), "%s: in the water" % e.who)
		for k: int in range(i):
			assert_true(e.at.distance_to(town.roster[k].at) >= 2.4, "%s and %s apart" % [e.who, town.roster[k].who])


func test_every_sleeper_speaks_and_holds_a_candle() -> void:
	Clock.set_hour(22.0)
	await _frames(3)
	var town: DreamTown = await _enter()
	for one: DreamSleeper in town.sleepers:
		assert_ne(one.body_path, "", "%s has a body" % one.actor_id)
		assert_true(one.position.y >= -0.15, "%s stands" % one.actor_id)
		assert_eq(one.interactable.prompt_key, &"PROMPT_DREAM_TOWN_SLEEPER")
		assert_true(one.candle_index >= 0, "%s holds a candle" % one.actor_id)
		assert_true(one.lines >= 1, "%s has a line" % one.actor_id)
		var flame: Vector3 = town.lights.candles.candles[one.candle_index].wick()
		assert_true(Vector2(flame.x - one.position.x, flame.z - one.position.z).length() < 1.2,
				"%s: the flame is in the hand, at %s" % [one.actor_id, flame])
		one.interactable.trigger(_main.player)
		await _frames(2)
		assert_eq(town.subtitle.text, tr(one.line_keys()[0]), String(one.actor_id))
	assert_eq(town.mestema.interactable.prompt_key, &"PROMPT_DREAM_TOWN_MESTEMA")
	town.mestema.interactable.trigger(_main.player)
	await _frames(2)
	assert_eq(town.subtitle.text, tr(&"DREAM_TOWN_MESTEMA_1"))
	assert_false(Game.flag(DreamTown.MET_FLAG), "his story is not heard yet")


func test_the_whole_village_is_there_but_the_watch() -> void:
	Clock.set_hour(19.5)
	await _frames(3)
	var town: DreamTown = await _enter()
	assert_eq(town.roster.size(), 65)
	var gone: Array[StringName] = []
	for e: DreamRoster.Entry in town.roster:
		if not town.sleepers.any(func(one: DreamSleeper) -> bool: return one.actor_id == e.who):
			gone.append(e.who)
	assert_eq(town.sleepers.size() + gone.size(), 65)
	# the posts of the evening: the captain, two of the first night watch, and the church and inn
	assert_eq(gone.size(), 5, str(gone))
	assert_true(gone.has(&"npc_captain"))
	for who: StringName in gone:
		assert_eq((Content.get_def(who) as ActorDef).combat_profile, &"en_watchman", String(who))


func test_the_dead_stand_awake_and_say_nothing() -> void:
	Game.kill_npc(&"amb_02", &"", 0)
	await _frames(3)
	var town: DreamTown = await _enter()
	var dead: DreamSleeper = null
	for one: DreamSleeper in town.sleepers:
		if one.actor_id == &"amb_02":
			dead = one
		else:
			assert_false(one.awake, String(one.actor_id))
	assert_not_null(dead, "there all the same")
	if dead == null:
		return
	assert_true(dead.awake)
	assert_eq(dead.pose.act, DreamSleeperPose.Act.AWAKE)
	assert_null(dead.interactable, "nothing to use")
	assert_eq(dead.candle_index, -1, "no candle")
	assert_null(dead.get_node_or_null("CandleWax"))
	for mi: Node in dead.find_children("*", "MeshInstance3D", true, false):
		var skin: ShaderMaterial = (mi as MeshInstance3D).get_active_material(0) as ShaderMaterial
		assert_true(skin == null or skin.shader.resource_path != DreamSleeper.SHADER, "eyes open")
	# the head follows from 12 m, not looked at
	var from: Vector3 = dead.to_global(Vector3(8.0, 0.0, 9.0))
	dead.watch(from, false, 10.0)
	assert_true(dead.pose.turn > 0.5, "turned to the player: %s" % dead.pose.turn)


func test_everybody_wears_what_they_wear_by_day() -> void:
	var town: DreamTown = await _enter()
	var village: VillageDirector = VillageDirector.current()
	assert_not_null(village)
	for s: DreamSleeper in town.sleepers:
		var by_day: VillageLooks.Look = village.wear_of(s.actor_id)
		assert_eq(s.body_path.get_file().get_basename(), String(by_day.body), String(s.actor_id))
		if by_day.dye != &"":
			var worn: ShaderMaterial = (s.skeleton.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D) \
					.get_active_material(0) as ShaderMaterial
			assert_eq(worn.get_shader_parameter(&"cloth_a"),
					(by_day.material() as ShaderMaterial).get_shader_parameter(&"cloth_a"), "the dye of %s" % s.actor_id)


func test_the_far_cost_less_and_never_show_the_bare_pose() -> void:
	var town: DreamTown = await _enter()
	var one: DreamSleeper = town.sleepers[0]           # the smith, out by his forge
	var bare: Array[int] = [0]
	var moves: Array[int] = [0]
	for s: DreamSleeper in town.sleepers:
		var sk: Skeleton3D = s.skeleton
		var pose: DreamSleeperPose = s.pose
		sk.skeleton_updated.connect(func() -> void:
			if sk.get_bone_global_pose(sk.find_bone("hand_l")).origin.distance_to(pose.hand_l) > 0.25:      # hanging, not at the candle
				bare[0] += 1)
	one.pose.modification_processed.connect(func() -> void: moves[0] += 1)
	var mesh: MeshInstance3D = one.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var model: Node = (load(one.body_path) as PackedScene).instantiate()
	var detailed: Mesh = (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	# near, middling, far, near again; facing him all along
	var counted: PackedInt32Array = []
	for distance: float in [3.0, 22.0, 45.0, 3.0]:
		var at: Vector3 = one.position + Vector3(-one.position.x, 0.0, -one.position.z).normalized() * distance
		await _put(town, Vector3(at.x, maxf(town.town.ground_y(at.x, at.z), 0.0) + 0.1, at.z))
		var to: Vector3 = one.global_position - _main.player.global_position
		_main.player.set_look(atan2(-to.x, -to.z), 0.0)
		await _frames(30)
		moves[0] = 0
		await _frames(60)
		counted.append(moves[0])
		var far: bool = distance > 16.0
		assert_eq(mesh.layers, DreamCrowd.FAR_LAYERS if far else DreamCrowd.NEAR_LAYERS, "mirror at %s m" % distance)
		assert_eq(mesh.mesh != detailed, distance > 7.0, "the light mesh at %s m" % distance)
		var skin: ShaderMaterial = mesh.get_surface_override_material(0) as ShaderMaterial
		assert_true(skin != null and skin.shader.resource_path == DreamSleeper.SHADER, "eyes shut at %s m" % distance)
	assert_true(counted[0] >= 58 and counted[3] >= 58, "every frame near: %s" % str(counted))
	assert_true(counted[1] >= 10 and counted[1] <= 14, "about 12 a second: %s" % str(counted))
	assert_true(counted[2] >= 3 and counted[2] <= 6, "about 4 a second: %s" % str(counted))
	# his back to him: not at all
	await _put(town, Vector3(0.0, 0.1, 4.4))
	var away: Vector3 = _main.player.global_position - one.global_position
	_main.player.set_look(atan2(-away.x, -away.z), 0.0)
	await _frames(10)
	moves[0] = 0
	await _frames(60)
	assert_eq(moves[0], 0, "behind the camera")
	assert_eq(bare[0], 0, "clip without the pose")
	assert_true(town.lights.lamps[0].light_cull_mask & DreamTown.FAR_LAYER != 0, "the lamps still light the far")


func s_trigger(s: DreamSleeper) -> void:
	s.interactable.trigger(_main.player)


func test_mestemas_story_counts_only_when_told_to_the_end() -> void:
	var town: DreamTown = await _enter()
	var q: DreamSleeper = town.mestema
	s_trigger(q)
	await _frames(2)
	s_trigger(q)
	s_trigger(q)
	await _frames(2)
	assert_eq(town.subtitle.text, tr(&"DREAM_TOWN_MESTEMA_3"))
	s_trigger(town.sleepers[0])                      # cut off
	await _frames(2)
	assert_false(Game.flag(DreamTown.MET_FLAG))
	s_trigger(q)
	await _frames(2)
	assert_eq(town.subtitle.text, tr(&"DREAM_TOWN_MESTEMA_3"), "on from the line he was cut off at")
	for i: int in range(DreamTown.MESTEMA_LINES - 3):
		assert_false(Game.flag(DreamTown.MET_FLAG), "not before the last line")
		s_trigger(q)
		await _frames(2)
	assert_true(Game.flag(DreamTown.MET_FLAG), "the last line has begun")
	s_trigger(town.sleepers[0])
	await _frames(2)
	s_trigger(q)
	await _frames(2)
	assert_eq(town.subtitle.text, tr(&"DREAM_TOWN_MESTEMA_AGAIN"), "the second time he says less")


func test_the_well_ends_the_visit_once() -> void:
	var town: DreamTown = await _enter()
	var done: Array[int] = [0]
	town.finished.connect(func() -> void: done[0] += 1)
	assert_eq(town.well.prompt_key, &"PROMPT_DREAM_TOWN_WELL")
	# from the spawn, looking down at the water of the well, the player's own eye finds it
	var d: Vector3 = town.well.global_position - _main.player.camera.global_position
	_main.player.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	await _frames(5)
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await _frames(5)
	town.well.trigger(_main.player)
	assert_eq(done[0], 1, "finished once")


func test_the_texts_are_translated() -> void:
	var file: FileAccess = FileAccess.open(TEXTS, FileAccess.READ)
	assert_not_null(file)
	file.get_csv_line()
	var n: int = 0
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() < 2:
			continue
		n += 1
		assert_eq(tr(StringName(row[0])), row[1], row[0])
	assert_true(n >= 25, "the texts were read")


func test_the_loud_house_and_the_candle_that_burns_down() -> void:
	var town: DreamTown = await _enter()
	town.set_loud_house(&"house_4")
	assert_eq(town.lights.loud, &"poi_house_4")
	var far: float = town.dream_environment.fog_depth_end
	town.fade_out_candle(0.5)
	await _frames(3)
	assert_almost(town.dream_environment.fog_depth_end, far, 0.01, "nothing changes above a quarter")
	town.fade_out_candle(0.0)
	await _frames(3)
	assert_true(town.dream_environment.fog_depth_end < far * 0.5, "the haze closes in")
	for lamp: OmniLight3D in town.lights.lamps:
		if is_instance_valid(lamp) and not lamp.is_queued_for_deletion():
			assert_almost(lamp.light_energy, 0.0, 0.01, "the lamps are out")


func test_the_low_level_costs_less() -> void:
	var level: int = Settings.graphics_level
	var town: DreamTown = await _enter()
	var t: GraphicsTuning = GraphicsQuality.tuning()
	for l: int in [0, 1, 2]:
		Settings.graphics_level = l
		assert_almost(town.reflection.scale_factor, t.dream_mirror_scale[l], 0.0001, "mirror %d" % l)
		assert_eq(town.lights.moon.shadow_enabled, l > 0, "moon shadow %d" % l)
		assert_eq(town.dream_environment.volumetric_fog_enabled, l > 0, "mist %d" % l)
		for fog: FogVolume in town.lights.mist:
			assert_eq(fog.visible, l > 0)
	Settings.graphics_level = level


func test_prewarming_leaves_nothing_behind() -> void:
	var before: int = _main.get_child_count()
	var whole: DreamTownBuild.Town = DreamTownBuild.town()
	DreamTown._prewarmed = false              # the game's own loading has prewarmed already
	DreamTownBuild._town = null
	var shares: Array[float] = []
	var at_frame: Array[int] = []
	await DreamTown.prewarm(_main, func(share: float) -> void:
		shares.append(share)
		at_frame.append(Engine.get_process_frames()))
	await _frames(3)
	var spread: DreamTownBuild.Town = DreamTownBuild.town()
	assert_eq(spread.houses.size(), whole.houses.size(), "the same village, built in steps")
	assert_eq(spread.windows.size(), whole.windows.size())
	assert_eq(shares.size(), spread.houses.size() + 1, "a step a place, and the ground")
	assert_almost(shares[shares.size() - 1], 1.0, 0.001)
	for i: int in range(1, at_frame.size()):
		assert_true(at_frame[i] > at_frame[i - 1], "a frame between places")
	assert_eq(_main.get_child_count(), before)
	assert_eq(_tree.get_nodes_in_group(DreamTown.GROUP).size(), 0)
	assert_true(_main.world.visible)


func test_the_village_is_a_dream_to_the_ears() -> void:
	Clock.set_hour(22.0)
	var music: MusicWorld = MusicWorld.new(_tree)
	var beds: AmbienceDirector = AmbienceDirector.new()
	beds.setup(Audio.tuning, Audio.pool)
	_main.add_child(beds)
	beds.refresh()
	beds.advance(30.0)
	assert_false(music.dreaming())
	assert_true(beds.active_layers().has(&"cue_bed_wind"))
	assert_true(beds.active_layers().has(&"cue_bed_night_crickets"))
	var town: DreamTown = await _enter()
	assert_true(music.dreaming(), "the music knows: its Shadow bed and village cues are silent")
	beds.advance(30.0)
	beds.refresh()                                   # a change of weather or hour inside changes nothing
	beds.advance(30.0)
	assert_eq(beds.active_layers(), [] as Array[StringName], "no wind, no crickets, no drone")
	assert_false(beds.is_playing(&"cue_bed_wind"))
	var accents: int = beds.accents_played
	beds.advance(100000.0)
	assert_eq(beds.accents_played, accents, "no dog")
	town.leave()
	beds.advance(30.0)
	assert_false(music.dreaming())
	assert_true(beds.active_layers().has(&"cue_bed_wind"), "the night is back")
	town.queue_free()
	beds.queue_free()


func test_the_console_commands_enter_and_come_back() -> void:
	var before: Vector3 = _main.player.global_position
	var cmds: DebugCommands = DebugCommands.new(_tree)
	var out: Array[String] = cmds.run("dream_town")
	assert_false(out[0].begins_with("error"), out[0])
	await _frames(10)
	assert_not_null(DreamTown.active(_tree))
	assert_true(cmds.run("dream_town")[0].begins_with("error"), "not twice")
	assert_false(cmds.run("dream_town_skip")[0].begins_with("error"))
	await _frames(10)
	assert_null(DreamTown.active(_tree), "gone")
	assert_true(_main.player.global_position.distance_to(before) < 0.5, "back where they stood")
	assert_true(cmds.run("dream_town_skip")[0].begins_with("error"), "nothing to skip")


## Every cell of the floor that can be walked to from the well, with the player's width.
func _flood(town: DreamTown) -> Dictionary[Vector2i, bool]:
	var space: PhysicsDirectSpaceState3D = town.get_world_3d().direct_space_state
	var query: PhysicsShapeQueryParameters3D = _walker()
	var start: Vector2i = Vector2i((Vector2(DreamTown.SPAWN.x, DreamTown.SPAWN.z) / CELL_M).round())
	var reached: Dictionary[Vector2i, bool] = {start: true}
	var open: Array[Vector2i] = [start]
	var head: int = 0
	while head < open.size():
		var cell: Vector2i = open[head]
		head += 1
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)] as Array[Vector2i]:
			var next: Vector2i = cell + step
			if not reached.has(next) and _free(town, space, query, Vector2(next) * CELL_M):
				reached[next] = true
				open.append(next)
	return reached


func _walker() -> PhysicsShapeQueryParameters3D:
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.2
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = Layers.WORLD
	return query


## Inside the haze, above the ground there, with room for the player's step.
func _free(town: DreamTown, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, p: Vector2) -> bool:
	if p.length() > DreamTown.edge_at(p.normalized()) - 1.0:
		return false
	var y: float = maxf(town.town.ground_y(p.x, p.y), 0.0) + 1.0
	query.transform = Transform3D(Basis.IDENTITY, town.global_position + Vector3(p.x, y, p.y))
	return space.intersect_shape(query, 1).is_empty()


## A way over the floor from `from` to within `near` of `to` (town xz), found with the player's own width.
func _path(town: DreamTown, from: Vector2, to: Vector2, near: float) -> PackedVector2Array:
	var space: PhysicsDirectSpaceState3D = town.get_world_3d().direct_space_state
	var query: PhysicsShapeQueryParameters3D = _walker()
	var start: Vector2i = Vector2i((from/ CELL_M).round())
	var came: Dictionary[Vector2i, Vector2i] = {start: start}
	var open: Array[Vector2i] = [start]
	var head: int = 0
	while head < open.size() and open.size() < 80000:
		var cell: Vector2i = open[head]
		head += 1
		if (Vector2(cell) * CELL_M).distance_to(to) < near:
			var path: PackedVector2Array = PackedVector2Array()
			while cell != start:
				path.append(Vector2(cell) * CELL_M)
				cell = came[cell]
			path.reverse()
			return path
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)] as Array[Vector2i]:
			var next: Vector2i = cell + step
			if came.has(next):
				continue
			if not _free(town, space, query, Vector2(next) * CELL_M):
				continue
			came[next] = cell
			open.append(next)
	return PackedVector2Array()


## Walks straight toward `to` (town xz); true once close.
func _walk_to(town: DreamTown, to: Vector2) -> bool:
	var p: Player = _main.player
	for i: int in range(240):
		var d: Vector2 = to - Vector2(_at(town).x, _at(town).z)
		if d.length() < 0.3:
			p.feed(PlayerCommand.new())
			return true
		p.rotation.y = atan2(-d.x, -d.y)
		p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _tree.physics_frame
	p.feed(PlayerCommand.new())
	return false
