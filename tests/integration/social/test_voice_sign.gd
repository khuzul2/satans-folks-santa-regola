extends TestCase
## Satan through a mouth in the real game, and his sign (studio/talk/plan.md step 2): the three subtitles in their times, the
## eyes, the flames that lean to the speaker and come back. The sentences are made here.

const MAIN: String = "res://scenes/main.tscn"
const PLACE: String = "test://voice_candles"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String
var _said: Array[StringName] = []
var _lines: Array[VoiceMouthLine] = []
var _chance: float = 0.0
var _tuning: VoiceTuning                  # held: the game reads this very resource


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_voice_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_said.clear()
	Game.new_game(1)
	var def: VoiceDef = Content.get_def(VoiceDef.ID) as VoiceDef
	_lines = def.lines
	var made: Array[VoiceMouthLine] = []
	for who: StringName in [&"folk", &"child"]:
		var line: VoiceMouthLine = VoiceMouthLine.new()
		line.who = [who] as Array[StringName]
		var key: String = "VOICE_TEST_" + String(who).to_upper()
		line.before_key = StringName(key + "_B")
		line.say_key = StringName(key + "_S")
		line.after_key = StringName(key + "_A")
		made.append(line)
	def.lines = made
	_tuning = load(VoiceTuning.PATH) as VoiceTuning
	_chance = _tuning.mouth_chance
	_tuning.mouth_chance = 1.0


func after_each() -> void:
	if Bus.line_said.is_connected(_on_line):
		Bus.line_said.disconnect(_on_line)
	await _close()
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
	(Content.get_def(VoiceDef.ID) as VoiceDef).lines = _lines
	_tuning.mouth_chance = _chance
	FlameMotion.draw_to(Vector3.ZERO, 0.0)
	Game.new_game(1)


func _on_line(_id: StringName, key: StringName) -> void:
	_said.append(key)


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
	_main.opening.stage = OpeningDirector.Stage.DONE
	_main.player.feed(PlayerCommand.new())


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


## The interact press on an ambient grown villager who stands about, from whichever side shows the prompt.
func _stand_before_somebody() -> CombatActor:
	Clock.set_hour(12.2)
	var d: VillageDirector = VillageDirector.current()
	var p: Player = _main.player
	await _frames(10)
	var tried: int = 0
	for id: StringName in d.people():
		if not String(id).begins_with("amb_") or Content.actor(id).age_group != Enums.AgeGroup.ADULT:
			continue
		var slot: PlaceSlot = d.slot_of(id)
		if slot == null or slot.from_place != slot.to_place or d.is_indoors(id) or tried >= 8:
			continue
		tried += 1
		p.global_position = d.rule_position(id) + Vector3(0.0, 0.1, 5.0)
		p.velocity = Vector3.ZERO
		if not await _wait_until(func() -> bool: return d.body_of(id) != null and d.may_talk(id), 300):
			continue
		var man: CombatActor = d.body_of(id)
		var spot: Node = man.get_node_or_null("TalkSpot")
		assert_not_null(spot, "an ambient body can be spoken to")
		var interactor: PlayerInteractor = p.find_children("*", "PlayerInteractor", true, false)[0] as PlayerInteractor
		for i: int in range(8):
			var side: Vector3 = Vector3(sin(TAU * i / 8.0), 0.0, cos(TAU * i / 8.0)) * 1.3
			p.global_position = man.global_position + side + Vector3(0.0, 0.05, 0.0)
			p.velocity = Vector3.ZERO
			await _frames(20)
			var to: Vector3 = man.global_position + Vector3.UP * 1.2 - p.camera.global_position
			p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
			await _frames(4)
			if interactor.focused() == spot and interactor.focused().is_available(p):
				return man
	fail("no ambient villager shows the prompt")
	return null


func _press() -> void:
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT] as Array[StringName]))
	await _frames(3)
	_main.player.feed(PlayerCommand.new())


func test_a_mouth_takes_the_small_talks_place_and_the_sign_runs_with_his_sentence() -> void:
	await _open_game()
	var man: CombatActor = await _stand_before_somebody()
	if man == null:
		return
	Soul.debug_set_shadow(4)
	Bus.line_said.connect(_on_line)
	var voice: SatanVoice = SatanVoice.current()
	await _press()
	assert_eq(_said, [&"VOICE_TEST_FOLK_B"] as Array[StringName], "his turn, not small talk")
	assert_null(voice.sign_now, "no sign before his sentence")
	assert_eq(FlameMotion.drawn_now(), 0.0)
	var brain: VillagerBrain = man.brain as VillagerBrain
	assert_true(brain.heed_left_s > 6.0, "stands through it")
	await _frames(80)                                   # 1.4 s
	assert_eq(_said.size(), 1)
	assert_false(SmallTalk.current().can_speak(man), "nothing else is got out of them meanwhile")
	await _frames(20)                                   # 1.7 s: 0.1 s into his sentence
	assert_eq(_said, [&"VOICE_TEST_FOLK_B", &"VOICE_TEST_FOLK_S"] as Array[StringName])
	assert_not_null(voice.sign_now)
	if voice.sign_now == null:
		return
	var sign_node: VoiceSign = voice.sign_now
	assert_eq(sign_node.dots.size(), 2)
	assert_true(sign_node.eye_level > 0.5, "the eyes are up: %f" % sign_node.eye_level)
	await _frames(36)                                   # 0.7 s in
	assert_eq(sign_node.eye_level, 0.0, "gone after half a second")
	assert_false(sign_node.dots[0].visible)
	assert_eq(FlameMotion.drawn_now(), 1.0, "the flames lean as long as it stands")
	var way: Vector3 = FlameMotion.towards(man.global_position + Vector3(3.0, 1.5, 0.0))
	assert_true(way.x < -0.99, "towards the speaker: %s" % way)
	assert_eq(FlameMotion.towards(man.global_position + Vector3(9.0, 1.5, 0.0)), Vector3.ZERO, "not from far off")
	await _frames(150)                                  # 3.2 s in: the sentence is over
	assert_eq(_said.back(), &"VOICE_TEST_FOLK_A")
	assert_null(voice.sign_now if is_instance_valid(voice.sign_now) else null)
	assert_eq(FlameMotion.drawn_now(), 0.0, "they come back")
	await _frames(180)                                  # past the three, within thirty seconds
	assert_eq(Game.state.run.voice_count, 1)
	_said.clear()
	assert_true(SmallTalk.current().speak(man))
	await _frames(150)
	assert_eq(_said, [&"VOICE_TEST_FOLK_B", &"VOICE_TEST_FOLK_A"] as Array[StringName], "they repeat what they think they said")
	assert_eq(FlameMotion.drawn_now(), 0.0, "and there is no sign")
	assert_eq(Game.state.run.voice_count, 1)
	voice._now_s += 30.0                                # thirty seconds on
	await _frames(150)                                  # and past the few seconds between two presses
	assert_true(is_instance_valid(man) and SmallTalk.current().can_speak(man), "still there to be asked")
	if not is_instance_valid(man):
		return
	_said.clear()
	assert_true(SmallTalk.current().speak(man))
	assert_true(_said.size() == 1 and SmallTalkRules.is_small_talk(_said[0]), "heard once: their own words again %s" % [_said])


func test_candles_lamps_and_the_held_flame_lean_to_him_and_come_back() -> void:
	var root: Node3D = Node3D.new()
	_tree.root.add_child(root)
	var flames: LivingFlames = LivingFlames.new()
	flames.tuning = (load(LivingFlameTuning.PATH) as LivingFlameTuning).duplicate() as LivingFlameTuning
	flames.tuning.candles = flames.tuning.candles.duplicate()
	flames.tuning.candles[PLACE] = PackedVector3Array([Vector3(0.0, 1.0, 0.0)])
	flames.set_process(false)
	root.add_child(flames)
	var place: Node3D = Node3D.new()
	place.scene_file_path = PLACE
	place.rotation.y = PI * 0.5
	root.add_child(place)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = str(flames.tuning.lamps.keys()[0])
	lamp.light_energy = 1.0
	lamp.position = Vector3(0.0, 2.0, 0.0)
	place.add_child(lamp)
	var held: HeldFlame = HeldFlame.new()
	held.base_energy = 1.0
	held.position = Vector3(1.0, 1.0, 0.0)
	place.add_child(held)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	await _tree.process_frame
	await _tree.process_frame
	var frozen: bool = FlameMotion.frozen()
	FlameMotion.set_frozen(true)                        # no draught of their own: what moves is his
	flames.set_process(false)
	held.set_process(false)
	flames.update(1.0)
	held._process(0.016)
	var card: MeshInstance3D = place.find_child("CandleFlame*", false, false) as MeshInstance3D
	assert_not_null(card, "a candle")
	var home: Vector3 = lamp.position
	var held_home: Vector3 = held.position
	var to: Vector3 = Vector3(5.0, 1.5, 0.0)
	FlameMotion.draw_to(to, 1.0, 8.0, 0.9, 0.06)
	flames.update(1.0)
	held._process(0.016)
	var lean: Vector2 = card.get_instance_shader_parameter(&"flame_lean")
	assert_true(lean.distance_to(Vector2(0.9, 0.0)) < 0.01, "the candle: %s" % lean)
	for pair: Array in [[lamp, home], [held, held_home]]:
		var light: Node3D = pair[0]
		var was: Vector3 = pair[1]
		var moved: Vector3 = place.global_basis * (light.position - was)
		var from: Vector3 = place.global_transform * was
		var want: Vector3 = Vector3(to.x - from.x, 0.0, to.z - from.z).normalized() * 0.06
		assert_true(moved.distance_to(want) < 0.001, "%s went towards him: %s for %s" % [light.name, moved, want])
	assert_true(held.drawn.lean.x > 0.8, "and the seen flame")
	FlameMotion.draw_to(to, 0.0)
	flames.update(1.0)
	held._process(0.016)
	lean = card.get_instance_shader_parameter(&"flame_lean")
	assert_eq(lean, Vector2.ZERO)
	assert_true(lamp.position.is_equal_approx(home) and held.position.is_equal_approx(held_home), "back")
	FlameMotion.set_frozen(frozen)
	root.queue_free()
	await _tree.process_frame
