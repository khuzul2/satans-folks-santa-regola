extends TestCase
## M1-12: the Dream World. Sleeping loads the real Dream 300 m below the village, the player walks in it, the
## seven places speak, the altar wakes the player; idle and `dream_skip` end it too; the `dream` console
## command enters it and leaves again. Waking is the opening's (tests/integration/meta/test_opening.gd).

const MAIN: String = "res://scenes/main.tscn"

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
	_main.opening.fade_out_s = 0.05
	_main.opening.fade_in_s = 0.05
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame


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


## Falls asleep and waits for the Dream to be up.
func _sleep() -> DreamWorld:
	_main.sleep_spot.interactable.trigger(_main.player)
	await _frames(40)
	return _main.opening.dream_node as DreamWorld


## Stands the player at the place's walkable spot, looks at it and presses interact.
func _use(dream: DreamWorld, id: StringName) -> void:
	await _look_at_place(dream, id)
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await _frames(4)


func _spec(id: StringName) -> DreamPlaces.Spec:
	for spec: DreamPlaces.Spec in DreamPlaces.specs():
		if spec.id == id:
			return spec
	return null


func _look_at_place(dream: DreamWorld, id: StringName) -> void:
	var p: Player = _main.player
	var target: Vector3 = dream.station(id).global_position
	p.velocity = Vector3.ZERO
	p.global_position = dream.global_position + _spec(id).stand + Vector3(0.0, 0.05, 0.0)
	await _frames(3)
	var d: Vector3 = target - p.camera.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(3)


## Every text key the Dream's places and voice use.
func _all_keys() -> Array[StringName]:
	var keys: Array[StringName] = [&"DREAM_WAKE", &"DREAM_ALL_HEARD", &"DREAM_IDLE", &"PROMPT_DREAM_WAKE"]
	keys.append_array(DreamSpeech.line_keys(&"ARRIVAL", DreamWorld.ARRIVAL_LINES))
	for spec: DreamPlaces.Spec in DreamPlaces.specs():
		keys.append(spec.prompt)
		keys.append_array(DreamSpeech.line_keys(spec.id, spec.lines))
	return keys


func test_sleeping_loads_the_real_dream_and_puts_the_player_in_it() -> void:
	var dream: DreamWorld = await _sleep()
	assert_not_null(dream, "the Dream node is up")
	assert_false(_main.opening.used_placeholder, "not the placeholder")
	assert_eq(_main.opening.stage, OpeningDirector.Stage.DREAM)
	assert_true(_main.player.global_position.y < -250.0, "player is in the Dream, y=%s" % _main.player.global_position.y)
	assert_true(dream.global_position.y < -250.0)
	assert_false(_main.player.scripted, "the player has the controls")
	assert_true(Clock.is_held(), "clock held")
	assert_eq(dream.station_count(), 7)
	assert_eq(_count_world_environments(_main), 1, "the Dream brings no WorldEnvironment")
	# PM1-F5: the village is not drawn under the Dream, and the Dream itself is a handful of surfaces
	assert_true(dream.world_hidden())
	assert_false(_main.world.visible, "the overworld is hidden while the Dream is up")
	var surfaces: int = 0
	var stack: Array[Node] = [dream]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			surfaces += (node as MeshInstance3D).mesh.get_surface_count()
		elif node is MultiMeshInstance3D:
			surfaces += (node as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
		stack.append_array(node.get_children())
	assert_true(surfaces <= 210, "the Dream draws at most 210 surfaces, has %d" % surfaces)


func test_the_player_stands_on_the_water() -> void:
	var dream: DreamWorld = await _sleep()
	await _frames(30)
	assert_true(_main.player.is_on_floor(), "on the floor under the water")
	assert_almost(_main.player.global_position.y, dream.global_position.y, 0.15, "at the water level")
	# and can walk: forward is -Z, toward the altar
	var z0: float = _main.player.global_position.z
	_main.player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
	await _frames(60)
	assert_true(_main.player.global_position.z < z0 - 1.0, "walked %s m" % (z0 - _main.player.global_position.z))


func test_the_altar_twice_wakes_the_player_at_the_inn() -> void:
	var dream: DreamWorld = await _sleep()
	dream.outro_delay_s = 0.1
	var done: Array[bool] = [false]
	dream.finished.connect(func() -> void: done[0] = true)
	var seen: Array[int] = []
	dream.station_used.connect(func(i: int) -> void: seen.append(i))
	await _use(dream, &"ALTAR")
	var altar: DreamStation = dream.station(&"ALTAR")
	assert_eq(altar.interactable.prompt_key, &"PROMPT_DREAM_WAKE", "the altar now offers to wake")
	assert_eq(dream.speech.speaking_id(), &"ALTAR")
	assert_eq(dream.subtitle.text, tr(&"DREAM_ALTAR_1"))
	await _frames(60)
	await _use(dream, &"ALTAR")
	assert_true(dream.waking)
	assert_eq(dream.subtitle.text, tr(&"DREAM_WAKE"))
	assert_eq(dream.used, 1, "the altar counts once")
	assert_eq(seen.size(), 1, "station_used only on the first use")
	await _frames(20)
	assert_true(done[0], "finished, with nothing else heard")
	await _frames(40)
	_assert_woke_at_the_inn(dream)


func test_a_double_press_on_the_altar_does_not_wake() -> void:
	var dream: DreamWorld = await _sleep()
	await _use(dream, &"ALTAR")
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await _frames(4)
	assert_false(dream.waking, "a second press at once is ignored")
	assert_eq(dream.subtitle.text, tr(&"DREAM_ALTAR_1"), "and it does not skip the line")
	await _frames(60)
	await _use(dream, &"ALTAR")
	assert_true(dream.waking)


func test_hearing_every_place_does_not_end_the_dream() -> void:
	var dream: DreamWorld = await _sleep()
	var ids: Array[StringName] = [&"PEW", &"BED", &"FONT", &"COFFIN", &"REGISTER", &"DOOR", &"ALTAR"]
	for i: int in range(ids.size()):
		await _use(dream, ids[i])
		assert_eq(dream.used, i + 1, "%s spoke" % ids[i])
		assert_eq(dream.speech.speaking_id(), ids[i])
	# run the altar's speech out
	for n: int in range(_spec(&"ALTAR").lines):
		dream.speech.advance()
	await _frames(60)
	assert_false(dream.is_finished, "every place heard does not end it")
	assert_eq(dream.speech.speaking_id(), &"ALL_HEARD")
	assert_eq(dream.subtitle.text, tr(&"DREAM_ALL_HEARD"))
	# only once
	dream.speech.advance()
	await _frames(60)
	await _use(dream, &"PEW")
	for n: int in range(_spec(&"PEW").lines):
		dream.speech.advance()
	await _frames(60)
	assert_false(dream.speech.is_speaking(), "ALL_HEARD is not said twice")


func test_a_place_advances_and_can_be_heard_again() -> void:
	var dream: DreamWorld = await _sleep()
	var seen: Array[int] = []
	dream.station_used.connect(func(i: int) -> void: seen.append(i))
	await _use(dream, &"BED")
	assert_eq(dream.subtitle.text, tr(&"DREAM_BED_1"))
	for n: int in [2, 3]:
		await _use(dream, &"BED")
		assert_eq(dream.subtitle.text, tr(StringName("DREAM_BED_%d" % n)))
	await _use(dream, &"BED")
	await _frames(60)
	assert_false(dream.speech.is_speaking(), "over after the last line")
	await _use(dream, &"BED")
	assert_eq(dream.subtitle.text, tr(&"DREAM_BED_1"), "heard again from the start")
	assert_eq(dream.used, 1)
	assert_eq(seen.size(), 1)
	assert_false(dream.is_finished)


func test_the_arrival_speech_starts_by_itself() -> void:
	var dream: DreamWorld = await _sleep()
	assert_false(dream.speech.is_speaking(), "not at once")
	await _frames(150)
	assert_eq(dream.speech.speaking_id(), &"ARRIVAL")
	assert_eq(dream.subtitle.text, tr(&"DREAM_ARRIVAL_1"))


func test_every_line_is_translated_and_fits_three_rows() -> void:
	var dream: DreamWorld = await _sleep()
	var font: Font = dream.subtitle.get_theme_font(&"font")
	# the label's width and height in the 1920x1080 reference the UI is laid out in
	var width: float = 1920.0 + dream.subtitle.offset_right - dream.subtitle.offset_left
	var height: float = dream.subtitle.offset_bottom - dream.subtitle.offset_top
	for key: StringName in _all_keys():
		assert_ne(tr(key), String(key), "no text for %s" % key)
		if String(key).begins_with("DREAM_"):
			var size: Vector2 = font.get_multiline_string_size(tr(key), HORIZONTAL_ALIGNMENT_CENTER, width, DreamWorld.SUBTITLE_SIZE)
			var rows: int = roundi(size.y / font.get_height(DreamWorld.SUBTITLE_SIZE))
			assert_true(rows <= 3 and size.y <= height, "%s takes %d rows, %s px of %s" % [key, rows, size.y, height])
	assert_eq(DreamPlaces.specs().size(), 7)


func test_every_place_is_focused_from_a_walkable_spot() -> void:
	var dream: DreamWorld = await _sleep()
	var interactor: PlayerInteractor = _main.player.find_children("*", "PlayerInteractor", true, false)[0] as PlayerInteractor
	for spec: DreamPlaces.Spec in DreamPlaces.specs():
		await _look_at_place(dream, spec.id)
		await _frames(10)
		var at: Vector3 = _main.player.global_position - dream.global_position
		assert_true(Vector2(at.x - spec.stand.x, at.z - spec.stand.z).length() < 0.1, "%s: the spot is free, stood at %s" % [spec.id, at])
		assert_true(_main.player.is_on_floor(), "%s: on the floor" % spec.id)
		assert_true(interactor.focused() == dream.station(spec.id).interactable, "%s is in focus" % spec.id)


func test_the_places_cannot_be_walked_through() -> void:
	var dream: DreamWorld = await _sleep()
	var centres: Dictionary[StringName, Vector3] = {&"BED": DreamPlaces.BED_AT, &"COFFIN": DreamPlaces.COFFIN_AT,
			&"REGISTER": DreamPlaces.BOOK_AT, &"DOOR": DreamPlaces.DOOR_AT}
	for id: StringName in centres:
		await _look_at_place(dream, id)
		var centre: Vector3 = dream.global_position + centres[id]
		var nearest: float = INF
		for i: int in range(150):
			_main.player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
			await _tree.physics_frame
			var p: Vector3 = _main.player.global_position
			nearest = minf(nearest, Vector2(p.x - centre.x, p.z - centre.z).length())
		_main.player.feed(PlayerCommand.new())
		assert_true(nearest > 0.45, "%s stops the player, got to %s m from its middle" % [id, nearest])


## P3-149: nothing of the church hangs into the nave lower than 4.5 m (the furniture stands on the water, the spire's
## point comes down over the altar), and all of it at once, seen from the entrance, stays near the triangles it was given
## (450,000 in view; the capitals further off are drawn by their lighter twin).
func test_the_nave_is_clear_and_the_church_keeps_its_budget() -> void:
	var furniture: Array[StringName] = [&"altar", &"font", &"pew", &"pew_sunk", &"spire"]
	var lowest: float = INF
	var drawn: int = 0
	for piece: DreamChurch.Piece in DreamChurch.layout():
		var mesh: ArrayMesh = DreamChurch.mesh(piece.id) as ArrayMesh
		var seen: ArrayMesh = mesh
		if DreamChurch.FAR.has(piece.id) and absf(piece.at.origin.z - DreamWorld.SPAWN.z) > DreamChurch.FAR[piece.id]:
			seen = DreamChurch.mesh(StringName("%s_far" % piece.id)) as ArrayMesh
		for s: int in range(seen.get_surface_count()):
			drawn += floori(seen.surface_get_array_index_len(s) / 3.0)
		if piece.id in furniture:
			continue
		for s: int in range(mesh.get_surface_count()):
			var points: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for p: Vector3 in points:
				var at: Vector3 = piece.at * p
				if absf(at.x) < 7.0 and at.z > DreamChurch.END_WALL_Z + 1.0:
					lowest = minf(lowest, at.y)
	assert_true(lowest > 4.5, "the lowest stone over the nave is at %s m" % lowest)
	assert_true(drawn < 500000, "the whole church, front to back: %d triangles" % drawn)


## P3-149: from the entrance to the altar's steps there is a way down the middle, round the font, and from it to every place.
func test_the_way_down_the_nave_is_open_and_every_place_is_reached_on_foot() -> void:
	var dream: DreamWorld = await _sleep()
	var p: Player = _main.player
	p.global_position = dream.global_position + DreamWorld.SPAWN
	await _frames(20)
	assert_true(await _walk_to(dream, Vector3(0.0, 0.0, -17.0)), "down the middle to the font, got to %s" % _at(dream))
	assert_true(await _walk_to(dream, Vector3(1.6, 0.0, -20.0)), "past the font, got to %s" % _at(dream))
	assert_true(await _walk_to(dream, _spec(&"ALTAR").stand), "to the altar, got to %s" % _at(dream))
	var middles: Dictionary[StringName, Array] = {&"PEW": [Vector3(0.0, 0.0, -6.4)], &"BED": [Vector3(0.0, 0.0, -11.5)], &"FONT": [],
			&"COFFIN": [Vector3(0.0, 0.0, -17.0), Vector3(3.6, 0.0, -17.0)], &"REGISTER": [Vector3(0.0, 0.0, -24.0)], &"DOOR": [Vector3(0.0, 0.0, -28.0)]}
	for id: StringName in middles:
		p.global_position = dream.global_position + Vector3(0.0, 0.05, -17.0 if id != &"PEW" else -3.0)
		if id == &"REGISTER" or id == &"DOOR":
			p.global_position = dream.global_position + Vector3(0.0, 0.05, -30.0)
		await _frames(3)
		for middle: Vector3 in middles[id]:
			assert_true(await _walk_to(dream, middle), "%s: on the way, got to %s" % [id, _at(dream)])
		assert_true(await _walk_to(dream, _spec(id).stand), "%s: reached, got to %s" % [id, _at(dream)])


func _at(dream: DreamWorld) -> Vector3:
	return _main.player.global_position - dream.global_position


## Walks straight toward `to` (local to the Dream); true once within a hand of it.
func _walk_to(dream: DreamWorld, to: Vector3) -> bool:
	var p: Player = _main.player
	for i: int in range(1500):
		var d: Vector3 = to - _at(dream)
		if Vector2(d.x, d.z).length() < 0.2:
			p.feed(PlayerCommand.new())
			return true
		p.rotation.y = atan2(-d.x, -d.z)
		p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _tree.physics_frame
	p.feed(PlayerCommand.new())
	return false


## P3-149: nobody walks through a column's foot, an arch where it goes into the water, the font, the altar or a pew.
func test_the_church_is_solid() -> void:
	var dream: DreamWorld = await _sleep()
	var column: Vector3 = Vector3(DreamChurch.COLUMN_X, 0.0, DreamChurch.row_z(3))
	var goals: Dictionary[String, Array] = {
		"column": [column + Vector3(-2.5, 0.0, 0.0), column, 0.55],
		"arch foot": [column + Vector3(-2.5, 0.0, -1.6), column + Vector3(0.0, 0.0, -1.6), 0.55],
		"font": [Vector3(0.0, 0.0, -17.5), Vector3(0.0, 0.0, DreamWorld.FONT_Z), 0.95],
		"altar": [Vector3(0.0, 0.0, -31.5), Vector3(0.0, 0.0, DreamWorld.TOWER_Z), 0.7],
		"pew": [Vector3(0.6, 0.0, -5.0), Vector3(DreamChurch.PEW_X, 0.0, -5.0), 1.2],
		"sunk pew": [Vector3(0.6, 0.0, -14.0), DreamChurch.SUNK_PEW, 1.1],
		"aisle wall": [column + Vector3(1.4, 0.0, -3.25), column + Vector3(6.0, 0.0, -3.25), 2.6],
	}
	for what: String in goals:
		var from: Vector3 = goals[what][0]
		var to: Vector3 = goals[what][1]
		var least: float = goals[what][2]
		_main.player.velocity = Vector3.ZERO
		_main.player.global_position = dream.global_position + from + Vector3(0.0, 0.05, 0.0)
		await _frames(3)
		var nearest: float = INF
		for i: int in range(120):
			var d: Vector3 = to - _at(dream)
			nearest = minf(nearest, Vector2(d.x, d.z).length())
			_main.player.rotation.y = atan2(-d.x, -d.z)
			_main.player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
			await _tree.physics_frame
		_main.player.feed(PlayerCommand.new())
		assert_true(nearest > least, "%s stops the player, got to %s m from its middle" % [what, nearest])
		assert_true(nearest < from.distance_to(to) - 0.2, "%s: and it is where it looks to be, stopped at %s m" % [what, nearest])


func test_idle_gives_a_hint_then_ends_the_dream() -> void:
	var dream: DreamWorld = await _sleep()
	var done: Array[bool] = [false]
	dream.finished.connect(func() -> void: done[0] = true)
	dream.idle_s = 0.0
	dream.idle_hint_s = 0.2
	dream.idle_timeout_s = 0.8
	await _frames(20)
	assert_eq(dream.speech.speaking_id(), &"IDLE", "the hint")
	assert_eq(dream.subtitle.text, tr(&"DREAM_IDLE"))
	await _frames(20)
	assert_false(done[0])
	dream.speech.advance()
	await _frames(40)
	assert_false(dream.speech.is_speaking(), "the hint is said once")
	await _frames(40)
	assert_true(done[0], "idle long enough ends it")
	await _frames(40)
	_assert_woke_at_the_inn(dream)


func test_idle_does_not_run_while_speaking() -> void:
	var dream: DreamWorld = await _sleep()
	await _use(dream, &"COFFIN")
	dream.idle_timeout_s = 0.3
	await _frames(120)
	assert_false(dream.is_finished, "no idle end while it speaks")
	assert_almost(dream.idle_s, 0.0, 0.02)
	for n: int in range(_spec(&"COFFIN").lines):
		dream.speech.advance()
	await _frames(100)
	assert_true(dream == null or not is_instance_valid(dream) or dream.is_finished, "then it does")


func test_walking_resets_the_idle_clock() -> void:
	var dream: DreamWorld = await _sleep()
	dream.idle_timeout_s = 0.8
	for k: int in range(5):
		_main.player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _frames(20)
	assert_false(dream.is_finished, "walking for 1.6 s never idles for 0.8 s")


func test_dream_skip_command_ends_the_dream() -> void:
	var dream: DreamWorld = await _sleep()
	var cmds: DebugCommands = DebugCommands.new(_tree)
	var done: Array[bool] = [false]
	dream.finished.connect(func() -> void: done[0] = true)
	var out: Array[String] = cmds.run("dream_skip")
	assert_false(out[0].begins_with("error"), out[0])
	assert_true(done[0], "finished was emitted")
	await _frames(60)
	_assert_woke_at_the_inn(dream)
	assert_true(_main.world.visible, "the overworld is shown again after waking")


func test_dream_command_enters_and_leaves_and_puts_the_player_back() -> void:
	var before: Vector3 = _main.player.global_position
	var cmds: DebugCommands = DebugCommands.new(_tree)
	var out: Array[String] = cmds.run("dream")
	assert_false(out[0].begins_with("error"), out[0])
	await _frames(10)
	var dream: DreamWorld = DreamWorld.active(_tree)
	assert_not_null(dream)
	assert_true(_main.player.global_position.y < -250.0, "in the Dream")
	assert_false(_main.world.visible, "the overworld is hidden in the `dream` command too")
	assert_true(cmds.run("dream")[0].begins_with("error"), "no second Dream")
	assert_false(cmds.run("dream_skip")[0].begins_with("error"))
	await _frames(10)
	assert_null(DreamWorld.active(_tree), "the Dream is gone")
	assert_true(_main.world.visible, "the overworld is shown again")
	assert_true(_main.player.global_position.distance_to(before) < 0.5, "back where they stood: %s" % _main.player.global_position)
	assert_eq(_main.opening.stage, OpeningDirector.Stage.ARRIVAL, "the opening is untouched")
	assert_true(cmds.run("dream_skip")[0].begins_with("error"), "nothing to skip")


func test_the_suns_light_mask_is_restored() -> void:
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	var before: int = ctrl.sun.light_cull_mask
	var dream: DreamWorld = await _sleep()
	assert_eq(ctrl.sun.light_cull_mask & DreamWorld.RENDER_LAYER, 0, "the sun does not light the Dream")
	dream.skip()
	await _frames(60)
	assert_eq(ctrl.sun.light_cull_mask, before, "sun mask restored")


func test_the_look_is_up_while_dreaming_and_gone_on_waking() -> void:
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	var tuning_before: PlayerTuning = _main.player.tuning
	var bob_before: float = tuning_before.stride_walk
	var dream: DreamWorld = await _sleep()
	await _frames(10)
	assert_eq(ctrl.override_depth(), 1, "the Dream's environment is pushed")
	assert_true(ctrl.world_environment.environment == dream.dream_environment, "the Dream's environment is shown")
	assert_not_null(dream.post, "the post-process is up")
	assert_eq(_tree.get_nodes_in_group(DreamPost.GROUP).size(), 1, "one DreamPost")
	assert_not_null(dream.reflection, "the mirror viewport exists")
	assert_almost(_main.player.tuning.stride_walk, bob_before * DreamWorld.DREAM_STRIDE_MUL, 0.0001, "slower footstep cadence")
	assert_almost(tuning_before.stride_walk, bob_before, 0.0001, "the shared tuning resource is untouched")
	dream.skip()
	await _frames(60)
	assert_eq(ctrl.override_depth(), 0, "the environment override is popped on waking")
	assert_true(ctrl.world_environment.environment == ctrl.environment, "the world environment is back")
	assert_eq(_tree.get_nodes_in_group(DreamPost.GROUP).size(), 0, "the post-process is gone")
	assert_true(_main.player.tuning == tuning_before, "the player's tuning is back")


func test_a_dream_of_its_own_leaves_nothing_behind() -> void:
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	var moon_mask: int = ctrl.moon.light_cull_mask
	var connections: int = Settings.graphics_changed.get_connections().size()
	var dream: DreamWorld = (load(DreamWorld.SCENE_PATH) as PackedScene).instantiate() as DreamWorld
	_main.add_child(dream)
	dream.enter(_main.player)
	await _frames(5)
	assert_eq(ctrl.override_depth(), 1, "override up")
	assert_true(dream.light.moon.is_visible_in_tree(), "the Dream's moon")
	assert_eq(ctrl.moon.light_cull_mask & DreamWorld.VILLAGE_LAYER, 0, "the valley's moon keeps off the village overhead")
	assert_eq(dream.light.moon.light_cull_mask & DreamWorld.VILLAGE_LAYER, 0, "and so does the Dream's")
	assert_true(dream.reflection.camera.cull_mask & DreamWorld.VILLAGE_LAYER != 0, "which the mirror still shows")
	dream.leave()
	assert_false(dream.light.moon.is_visible_in_tree(), "the Dream's moon is out on leaving")
	assert_eq(dream.reflection.render_target_update_mode, SubViewport.UPDATE_DISABLED, "the mirror stops")
	dream.queue_free()
	await _frames(5)
	assert_eq(ctrl.override_depth(), 0, "override gone")
	assert_eq(ctrl.moon.light_cull_mask, moon_mask)
	assert_eq(Settings.graphics_changed.get_connections().size(), connections, "no connection left")
	assert_eq(_tree.get_nodes_in_group(DreamPost.GROUP).size(), 0)
	assert_true(_main.world.visible, "overworld shown again")


func test_every_flame_stands_on_its_wick() -> void:
	var dream: DreamWorld = await _sleep()
	var c: DreamCandles = dream.candles
	var bodies: int = c.wax.instance_count
	var places: Array[Vector3] = DreamPlaces.wick_spots()
	assert_eq(c.flames.instance_count, bodies + places.size(), "one flame a candle")
	assert_eq(c.halos.instance_count, c.flames.instance_count)
	# (the headless renderer keeps no instance transforms: what is checked is what `build` writes into them)
	var off: int = 0
	for i: int in range(bodies):
		var candle: DreamCandles.Candle = c.candles[i]
		var wick: Vector3 = candle.wax_transform() * Vector3(0.0, 1.0, 0.0)
		if candle.where == DreamCandles.Where.PLACE or candle.flame_transform().origin.distance_to(wick) > 0.001:
			off += 1
	assert_eq(off, 0, "flames beside their wax")
	for k: int in range(places.size()):
		var candle: DreamCandles.Candle = c.candles[bodies + k]
		assert_true(candle.where == DreamCandles.Where.PLACE and candle.flame_transform().origin.distance_to(places[k]) < 0.001,
				"place candle %d" % k)
	var loose: int = 0
	for node: Node in dream.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).material_override is ShaderMaterial \
				and ((node as MeshInstance3D).material_override as ShaderMaterial).shader.resource_path == DreamCandles.FLAME_SHADER:
			loose += 1
	assert_eq(loose, 0, "no flame outside the candles")


func test_no_candle_stands_in_the_way_or_in_a_place() -> void:
	var tower_z: float = DreamWorld.TOWER_Z
	var afloat: int = 0
	for c: DreamCandles.Candle in DreamCandles.layout():
		if c.where == DreamCandles.Where.WAY or c.where == DreamCandles.Where.WATER:
			afloat += 1
			assert_true(absf(c.at.x) >= 0.8, "in the way: %s" % c.at)
			assert_false(absf(c.at.x) > 1.5 and absf(c.at.x) < 3.9 and c.at.z < -2.0 and c.at.z > -17.0, "in the pews: %s" % c.at)
			assert_true(absf(absf(c.at.x) - 8.2) >= 1.2, "in a column: %s" % c.at)
			for spec: DreamPlaces.Spec in DreamPlaces.specs():
				var local: Vector3 = Basis(Vector3.UP, -spec.yaw) * (c.at - spec.at)
				if spec.radius > 0.0:
					assert_true(Vector2(local.x, local.z).length() >= spec.radius + 0.7, "%s: %s" % [spec.id, c.at])
				else:
					assert_false(absf(local.x) < spec.box.x * 0.5 + 0.7 and absf(local.z) < spec.box.z * 0.5 + 0.7,
							"%s: %s" % [spec.id, c.at])
		elif c.where == DreamCandles.Where.ALTAR:
			assert_true(absf(c.at.x) <= 1.3 and absf(c.at.z - tower_z) <= 0.5, "off the altar top: %s" % c.at)
	assert_true(afloat > 60, "many candles afloat, %d" % afloat)


func test_a_place_that_speaks_puts_out_the_candles_behind() -> void:
	var dream: DreamWorld = await _sleep()
	assert_eq(dream.candles.snuffed(), 0)
	await _use(dream, &"COFFIN")
	var z: float = _spec(&"COFFIN").stand.z
	var behind: int = 0
	for c: DreamCandles.Candle in dream.candles.candles:
		if c.where == DreamCandles.Where.WAY and c.at.z > z + 0.6:
			behind += 1
	assert_true(behind > 0)
	assert_eq(dream.candles.snuffed(), behind, "the way's candles behind the player, no others")
	assert_false(dream.light.shaft.visible, "no shaft before the altar")
	await _frames(90)
	var out: int = 0
	for c: DreamCandles.Candle in dream.candles.candles:
		if c.lit <= 0.0:
			out += 1
	assert_true(out >= 1 and out < behind, "one after another: %d of %d" % [out, behind])
	await _use(dream, &"ALTAR")
	await _frames(30)
	assert_true(dream.light.shaft.visible and dream.light.narrowed > 0.0, "the shaft draws in on the altar")
	assert_true(dream.light.rose.light_energy > DreamLight.ROSE_ENERGY, "the rose window grows")


func test_standing_still_calms_the_water() -> void:
	var dream: DreamWorld = await _sleep()
	await _frames(int((DreamWater.STILL_AFTER_S + 1.0) * 60.0))
	assert_true(dream.water.stillness > 0.0, "calming, %s" % dream.water.stillness)
	for i: int in range(60):
		_main.player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
		await _tree.physics_frame
	assert_almost(dream.water.stillness, 0.0, 0.001, "a step breaks it")


func test_the_graphics_level_sets_the_dreams_cost() -> void:
	var level: int = Settings.graphics_level
	var dream: DreamWorld = await _sleep()
	var t: GraphicsTuning = GraphicsQuality.tuning()
	for l: int in [0, 1, 2]:
		Settings.graphics_level = l
		assert_almost(dream.reflection.scale_factor, t.dream_mirror_scale[l], 0.0001, "mirror %d" % l)
		assert_eq(dream.light.moon.shadow_enabled, l > 0, "moon shadow %d" % l)
		assert_eq(dream.dream_environment.volumetric_fog_enabled, l > 0, "mist %d" % l)
		assert_eq(dream.mist.visible, l > 0)
		assert_eq(dream.dream_environment.ssao_enabled, l > 0, "ssao %d" % l)
	assert_true(t.dream_mirror_scale[0] < t.dream_mirror_scale[1])
	Settings.graphics_level = level


func _assert_woke_at_the_inn(dream: Variant) -> void:
	assert_eq(_main.opening.stage, OpeningDirector.Stage.DONE)
	assert_false(_main.player.scripted, "the player has the controls back")
	assert_false(is_instance_valid(dream), "the Dream is freed")
	assert_eq(Clock.day(), 1)
	assert_almost(Clock.now_hours(), 5.0, 0.1)
	assert_false(Clock.is_held(), "clock released")
	var d: float = Vector2(_main.player.global_position.x - 18.0, _main.player.global_position.z - 92.0).length()
	assert_true(d < 8.0, "at the inn, distance %s" % d)
	assert_true(_main.player.global_position.y > -100.0, "up in the valley again")


func _count_world_environments(node: Node) -> int:
	var n: int = 1 if node is WorldEnvironment else 0
	for c: Node in node.get_children():
		n += _count_world_environments(c)
	return n
