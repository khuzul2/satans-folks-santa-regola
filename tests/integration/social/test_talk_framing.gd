extends AiTestBase
## TalkFraming in the arena: the push-in and the key light of a talk, and that every way out gives the field of view back exactly.

const SPEAKER: StringName = &"npc_baker"
const AT: Vector3 = Vector3(0.0, 0.05, -1.8)

var talks: TalkService
var speaker: CombatActor
var _fov: float = 0.0


func _set_up() -> void:
	_fov = Settings.fov
	assert_eq(TalkFixture.load_all(), [] as Array[String])
	await make_world()
	Clock.set_hour(23.0)
	talks = TalkService.new()
	root.add_child(talks)
	var def: ActorDef = Content.actor(SPEAKER).duplicate() as ActorDef
	speaker = def.scene.instantiate() as CombatActor
	speaker.fixed_id = SPEAKER
	speaker.civil = true
	speaker.actor_def = def
	speaker.archetype = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	speaker.variant = 0
	var brain: VillagerBrain = VillagerBrain.new()
	speaker.brain_maker = func() -> Brain: return brain
	arena.add_child(speaker)
	speaker.global_position = AT
	await frames(5)


func after_each() -> void:
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Settings.fov = _fov
	Clock.set_dialogue(false)
	TalkFixture.unload()
	Game.new_game(1)


func _open() -> Talk:
	var t: Talk = talks.open(&"dlg_test", speaker)
	assert_not_null(t, "opened")
	await frames(110)
	return t


func _assert_pushed_in(what: String) -> void:
	var f: StagingTuning = player.framing.tuning
	assert_almost(player.camera.fov, Settings.fov * f.talk_fov_factor, 0.01, what + ": pushed in")


func _assert_back(what: String) -> void:
	await frames(40)
	assert_eq(player.camera.fov, Settings.fov, what + ": the field of view is the setting again")
	assert_null(player.framing.light, what + ": no light")
	assert_eq(player.framing.get_child_count(), 0, what + ": nothing left")


func test_a_talk_pushes_in_and_lights_the_face_from_one_side() -> void:
	await _set_up()
	var lamps: int = tree.get_nodes_in_group(GroupNames.LAMP).size()
	assert_eq(player.camera.fov, Settings.fov)
	var t: Talk = talks.open(&"dlg_test", speaker)
	await frames(30)
	assert_true(player.camera.fov < Settings.fov - 0.5 and player.camera.fov > Settings.fov * 0.85, "slowly: %.1f" % player.camera.fov)
	await frames(80)
	_assert_pushed_in("open")
	var light: SpotLight3D = player.framing.light
	assert_not_null(light)
	assert_true(light.visible and light.light_energy > 0.0)
	assert_false(light.is_in_group(GroupNames.LAMP))
	assert_false(light.shadow_enabled)
	assert_eq(light.light_specular, 0.0)
	assert_eq(tree.get_nodes_in_group(GroupNames.LAMP).size(), lamps)
	var face: Vector3 = talks.speaker_face()
	var off: float = rad_to_deg((player.camera.global_position - face).angle_to(light.global_position - face))
	assert_true(off > 30.0 and off < 65.0, "off the view axis: %.1f" % off)
	Clock.set_hour(12.0)
	await frames(3)
	assert_false(light.visible, "none by day outdoors")
	t.close(&"end")
	await _assert_back("end")


func test_the_light_takes_the_side_and_colour_of_a_lit_lamp() -> void:
	await _set_up()
	for node: Node in tree.get_nodes_in_group(GroupNames.LAMP):
		node.remove_from_group(GroupNames.LAMP)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.6, 0.2)
	lamp.add_to_group(GroupNames.LAMP)
	root.add_child(lamp)
	lamp.global_position = AT + Vector3(2.0, 1.8, 0.0)
	await _open()
	assert_eq(player.framing.light.light_color, lamp.light_color)
	assert_true(player.framing.light.global_position.x > talks.speaker_face().x + 0.2, "the lamp's side")
	talks.close()
	await _assert_back("forced")


func test_every_way_out_gives_the_field_of_view_back() -> void:
	for way: String in ["left", "walked_off", "forced", "speaker_hurt", "speaker_dead", "wounded", "down", "run_ended"]:
		await _set_up()
		var t: Talk = await _open()
		_assert_pushed_in(way)
		match way:
			"left":
				t.close(&"left")
			"walked_off":
				player.global_position = Vector3(0.0, 0.05, 8.0)
			"forced":
				talks.close()
			"speaker_hurt":
				speaker.health -= 5.0
			"speaker_dead":
				speaker.queue_free()
			"wounded":
				player.wounds.hurt(1)
			"down":
				player.request_state(PlayerFsm.Id.DOWN)
			"run_ended":
				Game.end_run(Enums.RunEnd.SURRENDER)
		await _assert_back(way)
		await after_each()


func test_the_setting_changed_in_the_pause_menu_is_the_base() -> void:
	await _set_up()
	await _open()
	Settings.fov = 95.0
	PauseMenu.apply_fov(tree)
	_assert_pushed_in("at once")
	await frames(3)
	_assert_pushed_in("and on")
	talks.close()
	await _assert_back("pause menu")
	assert_eq(player.camera.fov, 95.0)
