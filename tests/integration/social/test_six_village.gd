extends TestCase
## The six of step 3 in the real village (studio/talk/plan.md): each, out on their day, is spoken to in a talk of their own, the
## watch captain and the carter included, and small talk no longer answers for them.

const MAIN: String = "res://scenes/main.tscn"
const HOURS: Dictionary[StringName, float] = {&"npc_sacristan": 7.0, &"npc_baker": 9.0, &"npc_carter": 10.0,
		&"npc_hunter": 12.4, &"npc_captain": 12.5, &"npc_priest": 16.5}

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_six_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	Game.new_game(1)


func after_each() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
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


func test_the_six_open_a_talk_of_their_own() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play), "the valley is up")
	_main.opening.stage = OpeningDirector.Stage.DONE
	var p: Player = _main.player
	p.feed(PlayerCommand.new())
	for npc_id: StringName in HOURS:
		Clock.set_hour(HOURS[npc_id])
		var d: VillageDirector = VillageDirector.current()
		await _frames(10)
		p.global_position = d.rule_position(npc_id) + Vector3(0.0, 0.1, 6.0)
		if not await _wait_until(func() -> bool: return d.body_of(npc_id) != null and d.may_talk(npc_id)):
			fail("%s cannot be spoken to at %.1f" % [npc_id, HOURS[npc_id]])
			continue
		var man: CombatActor = d.body_of(npc_id)
		p.global_position = man.global_position + Vector3(0.0, 0.05, 1.3)
		p.velocity = Vector3.ZERO
		await _frames(5)
		assert_false(SmallTalk.current().can_speak(man), "%s has no small talk now" % npc_id)
		assert_not_null(man.get_node_or_null("TalkSpot"), String(npc_id))
		var t: Talk = _main.talks.open(TalkService.dialogue_for(npc_id), man)
		assert_not_null(t, "%s opens" % npc_id)
		if t == null:
			continue
		assert_eq(t.line.text_key, StringName("%s_FIRST" % String(TalkService.dialogue_for(npc_id)).to_upper()), String(npc_id))
		_main.talks.close(&"left")
		await _frames(5)
