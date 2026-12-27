extends TestCase
## The conversation in the real game (studio/talk/plan.md): the innkeeper in the village, the press on his body, the Cede,
## a save and a load in the middle, and a talk of the dream with the clock held and the streamed world standing still.

const MAIN: String = "res://scenes/main.tscn"
const NPC: StringName = &"npc_innkeeper"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_talk_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	Game.new_game(1)


func after_each() -> void:
	await _close()
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
	TalkFixture.unload()
	Game.new_game(1)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int = 2400) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


func _open_game() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play), "the valley is up")
	if _main.opening.stage != OpeningDirector.Stage.DONE:
		_main.opening.stage = OpeningDirector.Stage.DONE


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


func _innkeeper() -> CombatActor:
	var d: VillageDirector = VillageDirector.current()
	return d.body_of(NPC) if d != null else null


## Beside the innkeeper, looking at him.
func _go_to_him() -> CombatActor:
	Clock.set_hour(19.5)
	var d: VillageDirector = VillageDirector.current()
	var p: Player = _main.player
	p.feed(PlayerCommand.new())
	await _frames(10)
	p.global_position = d.rule_position(NPC) + Vector3(0.0, 0.1, 6.0)
	assert_true(await _wait_until(func() -> bool: return _innkeeper() != null and d.may_talk(NPC)), "the innkeeper is there")
	var man: CombatActor = _innkeeper()
	await _frames(60)
	var spot: Node = man.get_node_or_null("TalkSpot")
	assert_not_null(spot, "his body can be spoken to")
	for i: int in range(8):                   # a side of him from which the ray meets him and no furniture
		var side: Vector3 = Vector3(sin(TAU * i / 8.0), 0.0, cos(TAU * i / 8.0)) * 1.3
		p.global_position = man.global_position + side + Vector3(0.0, 0.05, 0.0)
		p.velocity = Vector3.ZERO
		await _frames(20)
		var to: Vector3 = man.global_position + Vector3.UP * 1.2 - p.camera.global_position
		p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
		await _frames(4)
		var interactor: PlayerInteractor = p.find_children("*", "PlayerInteractor", true, false)[0] as PlayerInteractor
		if interactor.focused() == spot and interactor.focused().is_available(p):
			return man
	fail("no side of the innkeeper shows the prompt")
	return man


func _press(action: StringName, slot: int = 0) -> void:
	var cmd: PlayerCommand = PlayerCommand.make(Vector2.ZERO, [], [action] as Array[StringName])
	cmd.slot = slot
	_main.player.feed(cmd)
	await _frames(2)
	_main.player.feed(PlayerCommand.new())
	await _frames(2)


func test_the_innkeeper_is_spoken_to_saved_reloaded_and_made_to_answer() -> void:
	await _open_game()
	var man: CombatActor = await _go_to_him()
	var at: Vector3 = man.global_position
	await _press(InputActions.INTERACT)
	var t: Talk = _main.talks.talk
	assert_not_null(t, "the press opens")
	if t == null:
		return
	assert_eq(t.line.text_key, &"DLG_INNKEEPER_FIRST", "the same press answers nothing")
	await _frames(60)
	assert_true(man.global_position.distance_to(at) < 0.3, "he stands")
	await _press(&"quick_1", 1)
	assert_eq(t.line.text_key, &"DLG_INNKEEPER_GUEST")
	await _press(&"quick_1", 1)
	assert_eq(t.line.text_key, &"DLG_INNKEEPER_REFUSES")
	assert_true(Saves.save_leaving())
	await _close()
	Game.new_game(1)
	await _open_game()
	_main.player.feed(PlayerCommand.new())
	assert_true(await _wait_until(func() -> bool: return _main.talks.talk != null, 900), "taken up after the load")
	t = _main.talks.talk
	if t == null:
		return
	assert_eq(t.line.text_key, &"DLG_INNKEEPER_REFUSES")
	assert_eq(t.line.cede_sin, int(Enums.Sin.PRIDE))
	await _frames(3)
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CEDE] as Array[StringName]))
	await _frames(40)
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 1)
	assert_eq(t.line.text_key, &"DLG_INNKEEPER_BREAKS")
	_main.player.feed(PlayerCommand.new())
	await _frames(2)
	await _press(InputActions.INTERACT)
	assert_eq(t.line.text_key, &"DLG_INNKEEPER_BREAKS_2")
	man = _innkeeper()
	await _press(InputActions.INTERACT)
	assert_null(_main.talks.talk, "over, and the press opens nothing new")
	assert_eq(Game.state.dialogue.npc_id, &"")
	assert_eq(_main.player.state_id, PlayerFsm.Id.FREE)
	await _frames(30)
	assert_false((man.brain as VillagerBrain).routine_paused, "back to his day")


func test_a_talk_of_the_dream_runs_while_the_world_stands() -> void:
	await _open_game()
	assert_eq(TalkFixture.load_all(), [] as Array[String])
	Clock.set_hour(21.0)
	var p: Player = _main.player
	p.feed(PlayerCommand.new())
	p.global_position = _main.sleep_spot.global_position + Vector3(-1.4, -0.55, 0.2)
	await _frames(20)
	assert_eq(_main.visit.start(true), &"")
	assert_true(await _wait_until(func() -> bool: return _main.visit.phase == DreamVisit.Phase.THERE, 900), "there")
	assert_true(Clock.is_held())
	var sleeper: Node3D = Node3D.new()
	_main.visit.town.add_child(sleeper)
	sleeper.global_position = p.global_position + Vector3(0.0, 0.0, -1.5)
	await _frames(20)
	var t: Talk = _main.talks.open(&"dlg_test_dream", sleeper)
	assert_not_null(t)
	if t == null:
		return
	await _frames(3)
	assert_eq(p.state_id, PlayerFsm.Id.DIALOGUE)
	assert_eq(Game.state.dialogue.npc_id, &"", "a dream is not saved")
	await _press(&"quick_1", 1)
	assert_eq(t.line.text_key, &"DLG_TEST_DREAM_B", "numbers reach a talk in a dream")
	await _press(InputActions.ATTACK)
	assert_null(_main.talks.talk)
	assert_eq(p.state_id, PlayerFsm.Id.FREE)
	assert_true(Clock.is_held(), "the clock as it was")
	sleeper.global_position = p.global_position + Vector3(0.0, 0.0, -1.5)
	assert_not_null(_main.talks.open(&"dlg_test_dream", sleeper))
	_main.visit.set_share(0.0)
	assert_true(await _wait_until(func() -> bool: return _main.visit.phase == DreamVisit.Phase.NONE, 1800), "woken")
	assert_null(_main.talks.talk, "the talk ends with the dream")
