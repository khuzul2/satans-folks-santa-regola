extends TestCase
## M1-12: the Dream World. Sleeping loads the real Dream 300 m below the village, the player walks in it, the
## three stations speak, the third ends it; idle and `dream_skip` end it too; the `dream` console command
## enters it and leaves again. Waking is the opening's (tests/integration/meta/test_opening.gd).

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


## Stands the player 1.8 m in front of the station (toward +Z), looks at it and presses interact.
func _use(dream: DreamWorld, station: DreamStation) -> void:
	var p: Player = _main.player
	var target: Vector3 = station.global_position
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(target.x, dream.global_position.y + 0.1, target.z + 1.8)
	p.rotation.y = 0.0
	await _frames(3)
	var d: Vector3 = target - p.camera.global_position
	p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	p.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await _frames(4)


func test_sleeping_loads_the_real_dream_and_puts_the_player_in_it() -> void:
	var dream: DreamWorld = await _sleep()
	assert_not_null(dream, "the Dream node is up")
	assert_false(_main.opening.used_placeholder, "not the placeholder")
	assert_eq(_main.opening.stage, OpeningDirector.Stage.DREAM)
	assert_true(_main.player.global_position.y < -250.0, "player is in the Dream, y=%s" % _main.player.global_position.y)
	assert_true(dream.global_position.y < -250.0)
	assert_false(_main.player.scripted, "the player has the controls")
	assert_true(Clock.is_held(), "clock held")
	assert_eq(dream.station_count(), 3)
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
		stack.append_array(node.get_children())
	assert_true(surfaces <= 40, "the Dream draws at most 40 surfaces, has %d" % surfaces)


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


func test_three_stations_end_the_dream_and_the_opening_wakes_the_player() -> void:
	var dream: DreamWorld = await _sleep()
	dream.outro_delay_s = 0.1
	var done: Array[bool] = [false]
	dream.finished.connect(func() -> void: done[0] = true)
	var seen: Array[int] = []
	dream.station_used.connect(func(i: int) -> void: seen.append(i))
	for i: int in range(dream.stations.size()):
		assert_false(dream.is_finished, "not finished before station %d" % i)
		await _use(dream, dream.stations[i])
		assert_eq(dream.used, i + 1, "station %d spoke" % i)
	assert_eq(seen.size(), 3)
	assert_true(dream.subtitle.text.length() > 10, "a line is shown")
	assert_false(dream.subtitle.text.begins_with("DREAM_"), "the key is translated: %s" % dream.subtitle.text)
	await _frames(20)
	assert_true(done[0], "finished was emitted after the third station")
	await _frames(40)
	_assert_woke_at_the_inn(dream)


func test_a_used_station_does_nothing_twice() -> void:
	var dream: DreamWorld = await _sleep()
	await _use(dream, dream.stations[0])
	assert_eq(dream.used, 1)
	await _use(dream, dream.stations[0])
	assert_eq(dream.used, 1)
	assert_false(dream.is_finished)


func test_standing_idle_ends_the_dream() -> void:
	var dream: DreamWorld = await _sleep()
	var done: Array[bool] = [false]
	dream.finished.connect(func() -> void: done[0] = true)
	dream.idle_s = 0.0
	dream.idle_timeout_s = 0.5
	await _frames(20)
	assert_false(done[0], "0.33 s is not 0.5 s")
	await _frames(40)
	assert_true(done[0], "idle for 0.5 s ends it")
	await _frames(40)
	_assert_woke_at_the_inn(dream)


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
	var bob_before: float = tuning_before.bob_frequency
	var dream: DreamWorld = await _sleep()
	await _frames(10)
	assert_eq(ctrl.override_depth(), 1, "the Dream's environment is pushed")
	assert_true(ctrl.world_environment.environment == dream.dream_environment, "the Dream's environment is shown")
	assert_not_null(dream.post, "the post-process is up")
	assert_eq(_tree.get_nodes_in_group(DreamPost.GROUP).size(), 1, "one DreamPost")
	assert_not_null(dream.reflection, "the mirror viewport exists")
	assert_almost(_main.player.tuning.bob_frequency, bob_before * DreamWorld.DREAM_BOB_FREQUENCY_MUL, 0.0001, "slower footstep cadence")
	assert_almost(tuning_before.bob_frequency, bob_before, 0.0001, "the shared tuning resource is untouched")
	dream.skip()
	await _frames(60)
	assert_eq(ctrl.override_depth(), 0, "the environment override is popped on waking")
	assert_true(ctrl.world_environment.environment == ctrl.environment, "the world environment is back")
	assert_eq(_tree.get_nodes_in_group(DreamPost.GROUP).size(), 0, "the post-process is gone")
	assert_true(_main.player.tuning == tuning_before, "the player's tuning is back")


func test_both_looks_build_and_leave_nothing_behind() -> void:
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	for kind: DreamLook.Kind in [DreamLook.Kind.MIRROR, DreamLook.Kind.SMOKE]:
		var dream: DreamWorld = (load(DreamWorld.SCENE_PATH) as PackedScene).instantiate() as DreamWorld
		dream.look = kind
		_main.add_child(dream)
		dream.enter(_main.player)
		await _frames(5)
		assert_eq(ctrl.override_depth(), 1, "override up for %s" % DreamLook.kind_name(kind))
		assert_eq(dream.dressing.fragments.size() > 0, kind == DreamLook.Kind.SMOKE, "fragments only in the smoke look")
		dream.leave()
		dream.queue_free()
		await _frames(5)
		assert_eq(ctrl.override_depth(), 0, "override gone after %s" % DreamLook.kind_name(kind))
		assert_true(_main.world.visible, "overworld shown again")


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
