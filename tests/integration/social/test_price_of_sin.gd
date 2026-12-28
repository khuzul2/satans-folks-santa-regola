extends AiTestBase
## The price of sin in play (game-design.md 4; studio/talk/plan.md), with the real player and real bodies in the arena: the
## needle and the single press, the Avarice prompt and what it opens and shows, the provocations, and the lines of the bell.

const SPEAKER: StringName = &"npc_baker"

var talks: TalkService
var fallout: Fallout
var provocations: FalloutProvocations
var said: Array[StringName] = []
var passes: Array[bool] = []
var offers: Array[int] = []
var _could_lust: bool = false


func _set_up() -> void:
	said.clear()
	passes.clear()
	offers.clear()
	assert_eq(TalkFixture.load_all(), [] as Array[String])
	await make_world()
	_could_lust = Content.actor(SPEAKER).can_lust
	Content.actor(SPEAKER).can_lust = true              # no actor of the content is flagged yet
	Clock.set_hour(10.0)
	talks = TalkService.new()
	root.add_child(talks)
	fallout = Fallout.new()
	root.add_child(fallout)
	provocations = FalloutProvocations.new()
	root.add_child(provocations)
	provocations.watch_talks(talks)
	Bus.line_said.connect(_on_said)
	Bus.temptation_ended.connect(_on_ended)
	Bus.cede_offered.connect(_on_offered)


func after_each() -> void:
	if Bus.line_said.is_connected(_on_said):
		Bus.line_said.disconnect(_on_said)
		Bus.temptation_ended.disconnect(_on_ended)
		Bus.cede_offered.disconnect(_on_offered)
	Settings.temptation_single_press = false
	Content.actor(SPEAKER).can_lust = _could_lust
	Soul.cancel_temptation()
	Soul.withdraw_cede()
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Clock.set_dialogue(false)
	TalkFixture.unload()
	Game.new_game(1)


func _on_said(_npc: StringName, key: StringName) -> void:
	said.append(key)


func _on_ended(_sin: Enums.Sin, passed: bool) -> void:
	passes.append(passed)


func _on_offered(sin_id: Enums.Sin, _brink: bool) -> void:
	offers.append(int(sin_id))


func _body(id: StringName, at: Vector3) -> CombatActor:
	var def: ActorDef = Content.actor(id).duplicate() as ActorDef
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.actor_def = def
	a.archetype = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	a.variant = 0
	var brain: VillagerBrain = VillagerBrain.new()
	a.brain_maker = func() -> Brain: return brain
	arena.add_child(a)
	a.global_position = at
	await frames(3)
	return a


func _may_be_tempted() -> void:
	Soul.debug_set_shadow(3)
	for sin_id: int in range(4):
		Soul.debug_set_sin(sin_id as Enums.Sin, 2)


func _combat_ctx() -> CedeContext:
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.COMBAT
	return ctx


func _thing(at: Vector3) -> Node3D:
	var n: Node3D = Node3D.new()
	n.add_to_group(PlayerAvarice.VALUABLE)
	arena.add_child(n)
	n.global_position = at
	return n


func _hold_cede(n: int) -> void:
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CEDE]))
	await frames(n)


# --- the needle ---------------------------------------------------------------------------------------------------

func test_needle_left_alone_fails_and_cedes() -> void:
	await _set_up()
	_may_be_tempted()
	assert_true(Soul.begin_temptation(Enums.Sin.PRIDE, _combat_ctx()))
	await frames(200)
	assert_eq(passes, [false] as Array[bool])
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 3, "an involuntary Cede")


func test_needle_held_in_the_band_passes_while_the_player_walks() -> void:
	await _set_up()
	_may_be_tempted()
	var from: Vector3 = player.global_position
	assert_true(Soul.begin_temptation(Enums.Sin.PRIDE, _combat_ctx()))
	for i: int in range(200):
		var x: float = player.temptation.needle
		var side: float = -signf(x) if absf(x) > 0.2 and Soul.temptation_active() else 0.0     # over: A and D walk again
		player.feed(PlayerCommand.make(Vector2(side, 1.0)))
		await frames(1)
	assert_eq(passes, [true] as Array[bool])
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 2)
	assert_true(from.z - player.global_position.z > 1.0, "walked on")
	assert_true(absf(player.global_position.x - from.x) < 0.1, "A and D steered the needle, not the legs")


func test_single_press_in_the_band_passes() -> void:
	await _set_up()
	_may_be_tempted()
	Settings.temptation_single_press = true
	assert_true(Soul.begin_temptation(Enums.Sin.PRIDE, _combat_ctx()))
	await frames(2)
	assert_true(player.temptation.single)
	for i: int in range(150):
		if absf(player.temptation.needle) < 0.1:
			break
		await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await frames(2)
	assert_eq(passes, [true] as Array[bool])


func test_single_press_outside_or_never_fails() -> void:
	await _set_up()
	_may_be_tempted()
	Settings.temptation_single_press = true
	assert_true(Soul.begin_temptation(Enums.Sin.PRIDE, _combat_ctx()))
	await frames(2)
	for i: int in range(150):
		if absf(player.temptation.needle) > 0.8:
			break
		await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await frames(2)
	assert_eq(passes, [false] as Array[bool], "pressed outside")
	Game.state.run.temptation_ready_at = 0.0
	assert_true(Soul.begin_temptation(Enums.Sin.LUST, _combat_ctx()))
	await frames(200)
	assert_eq(passes, [false, false] as Array[bool], "never pressed")


func test_no_check_in_a_talk() -> void:
	await _set_up()
	_may_be_tempted()
	var man: CombatActor = await _body(SPEAKER, Vector3(0.0, 0.05, -1.8))
	assert_not_null(talks.open(&"dlg_test", man))
	await frames(2)
	assert_false(Soul.begin_temptation(Enums.Sin.IRE, _combat_ctx()), "waits")
	await frames(30)
	assert_false(Soul.temptation_active())
	assert_false(player.temptation.active)
	talks.close()
	assert_true(Soul.temptation_active(), "begins when the talk ends")


# --- the Avarice prompt ---------------------------------------------------------------------------------------------

func test_avarice_prompt_only_where_it_would_do_something() -> void:
	await _set_up()
	await frames(5)
	assert_false(player.avarice.offered, "nothing near")
	var far: Node3D = _thing(Vector3(0.0, 0.0, -4.0))
	await frames(5)
	assert_false(player.avarice.offered, "4 m is too far, though it would glow")
	far.global_position = Vector3(0.0, 0.0, -2.5)
	await frames(5)
	assert_true(player.avarice.offered)
	assert_eq(offers, [int(Enums.Sin.AVARICE)] as Array[int])
	await _hold_cede(40)
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 1)
	assert_true(Soul.is_effect_active(CedeRules.AVARICE_SURGE))
	assert_false(player.avarice.offered, "not again while it runs")
	for e: Dictionary in Game.state.run.effects:
		assert_ne(str(e["id"]), Soul.PENDING_THEFT, "the Cede itself robs nobody")


func test_avarice_prompt_at_a_locked_door_and_the_lock_opens_at_once() -> void:
	await _set_up()
	var door: Door = (load(VillageFixture.DOOR_SCENE) as PackedScene).instantiate() as Door
	door.door_id = &"door_t_sin"
	door.locked = true
	arena.add_child(door)
	door.global_position = Vector3(-0.5, 0.0, -1.4)
	await frames(10)
	assert_eq(door.interactable.prompt_key, &"PROMPT_PICK")
	assert_true(player.avarice.offered, "looked at a locked door")
	await _hold_cede(40)
	assert_almost(door.interactable.hold_time, 0.0)
	assert_almost(door.interactable.hold_noise_radius, 0.0)
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await frames(3)
	assert_eq(door.state(), Enums.DoorState.OPEN)


func test_avarice_lock_time_comes_back_after_20_s() -> void:
	await _set_up()
	var door: Door = (load(VillageFixture.DOOR_SCENE) as PackedScene).instantiate() as Door
	door.door_id = &"door_t_sin2"
	door.locked = true
	arena.add_child(door)
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.EXPLORE
	assert_true(Soul.cede(Enums.Sin.AVARICE, ctx).ok)
	assert_almost(door.interactable.hold_time, 0.0)
	Clock.hold(CombatArena.HOLD, false)                  # the yard holds the clock
	Clock.advance(21.0)
	Soul.update_effects()
	assert_true(door.interactable.hold_time > 1.0)


func test_avarice_glow_marks_valuables_within_12_m_and_lights_nothing() -> void:
	await _set_up()
	var glints: ValuableGlints = ValuableGlints.new()
	root.add_child(glints)
	var near: Node3D = _thing(Vector3(0.0, 0.0, -11.0))
	_thing(Vector3(0.0, 0.0, -13.0))
	await frames(3)
	await tree.process_frame
	assert_eq(glints.marked.size(), 0, "not without the Cede")
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.EXPLORE
	Soul.cede(Enums.Sin.AVARICE, ctx)
	await tree.process_frame
	await tree.process_frame
	assert_eq(glints.marked, [near] as Array[Node3D])
	assert_eq(glints.find_children("*", "Light3D", true, false).size() + near.get_child_count(), 0)


func test_avarice_blow_from_behind_is_marked() -> void:
	await _set_up()
	var h: HitInfo = HitInfo.new()
	HitBuilder.mark_avarice(h)
	assert_eq(h.tags & CombatRules.TAG_AVARICE, 0)
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.EXPLORE
	Soul.cede(Enums.Sin.AVARICE, ctx)
	HitBuilder.mark_avarice(h)
	assert_eq(h.tags & CombatRules.TAG_AVARICE, CombatRules.TAG_AVARICE)


func test_a_fight_always_wins_over_avarice() -> void:
	await _set_up()
	_thing(Vector3(0.0, 0.0, -2.5))
	await frames(5)
	assert_true(player.avarice.offered)
	player.avarice.hold_s = 0.0
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CEDE]))
	await frames(5)
	Game.state.player.wound_points = player.wounds.tuning.ire_offer_from_points
	player.wounds.since_combat_s = 0.0
	await frames(40)
	assert_false(player.avarice.offered)
	assert_true(player.ire.offered)
	assert_eq(offers, [int(Enums.Sin.AVARICE), int(Enums.Sin.IRE)] as Array[int], "the plate is shown anew")
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 0, "a key already down does not cede Ire")
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 0)


# --- provocations ------------------------------------------------------------------------------------------------------

func test_lust_is_provoked_within_2_m_of_the_obsessed() -> void:
	await _set_up()
	_may_be_tempted()
	Game.npc(SPEAKER).obsessed_stage = 1
	var man: CombatActor = await _body(SPEAKER, Vector3(0.0, 0.05, -3.0))
	await frames(30)
	assert_false(Soul.temptation_active(), "3 m")
	man.global_position = Vector3(0.0, 0.05, -1.5)
	await frames(30)
	assert_true(Soul.temptation_active())


## GD 12.3: nobody under 17, whatever the save says and whatever the settings.
func test_nobody_under_17_provokes_lust_or_is_obsessed() -> void:
	await _set_up()
	_may_be_tempted()
	var was: bool = Settings.children_can_be_harmed
	Settings.children_can_be_harmed = true
	var young: ActorDef = Content.actor(SPEAKER).duplicate() as ActorDef
	young.id = &"amb_t_young"
	young.age_group = Enums.AgeGroup.CHILD
	young.age_years = 16
	young.can_lust = true                               # even flagged by mistake
	assert_false(CedeRules.lust_target_allowed(young))
	Content.load_dir("res://tests/fixtures/soul", false)
	var kid: StringName = &"amb_fix_girl"
	assert_false(CedeRules.lust_target_allowed(Content.actor(kid)))
	Game.npc(kid).obsessed_stage = 3
	Game.npc(&"npc_fix_baker").obsessed_stage = 3
	var obsession: FalloutObsession = FalloutObsession.new()
	root.add_child(obsession)
	assert_eq(obsession.obsessed(), [&"npc_fix_baker"] as Array[StringName])
	assert_eq(Soul.obsession_event(kid), 0)
	var child: CombatActor = await _body(SPEAKER, Vector3(0.0, 0.05, -1.2))
	child.actor_id = kid                                 # an adult's body, a child's name: the name's age decides
	await frames(30)
	assert_false(Soul.temptation_active())
	assert_false(fallout.say(&"amb_nobody", &"FALLOUT_DOOR"))
	Settings.children_can_be_harmed = was


func test_avarice_is_provoked_by_unguarded_valuables_only() -> void:
	await _set_up()
	_may_be_tempted()
	var man: CombatActor = await _body(SPEAKER, Vector3(3.0, 0.05, -1.5))
	_thing(Vector3(0.0, 0.0, -1.5))
	await frames(30)
	assert_false(Soul.temptation_active(), "somebody stands by it")
	man.global_position = Vector3(20.0, 0.05, 20.0)
	await frames(30)
	assert_true(Soul.temptation_active())


func test_pride_is_provoked_by_a_refusal_left_standing() -> void:
	await _set_up()
	_may_be_tempted()
	var man: CombatActor = await _body(SPEAKER, Vector3(0.0, 0.05, -1.8))
	var talk: Talk = talks.open(&"dlg_test", man)
	await frames(2)
	for i: int in range(12):
		if talk.line == null or talk.line.cede_sin == int(Enums.Sin.PRIDE):
			break
		talk.confirm()
		await frames(1)
	assert_true(talk.line != null and talk.line.cede_sin == int(Enums.Sin.PRIDE), "the fixture has a refusal")
	assert_false(Soul.temptation_active(), "never in the talk")
	talks.close(&"end")
	await frames(2)
	assert_true(Soul.temptation_active())


# --- the lines of the bell ------------------------------------------------------------------------------------------------

func _complaint(at: Vector3) -> void:
	await _body(SPEAKER, at)
	(Content.get_def(&"dlg_test") as DialogueDef).fallout = {int(Enums.Sin.PRIDE): &"FALLOUT_DOOR",
			int(Enums.Sin.AVARICE): &"FALLOUT_FOLLOW"}
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.DIALOGUE
	ctx.target_id = SPEAKER
	assert_true(Soul.cede(Enums.Sin.PRIDE, ctx).ok)
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	await frames(2)


func test_fallout_line_is_heard_near() -> void:
	await _set_up()
	await _complaint(Vector3(0.0, 0.05, -6.0))
	assert_eq(said, [&"FALLOUT_DOOR"] as Array[StringName])


func test_fallout_line_is_not_heard_far() -> void:
	await _set_up()
	await _complaint(Vector3(0.0, 0.05, -14.0))
	assert_eq(said, [] as Array[StringName])


func test_the_robbed_are_heard_once() -> void:
	await _set_up()
	await _body(SPEAKER, Vector3(0.0, 0.05, -3.0))
	(Content.get_def(&"dlg_test") as DialogueDef).fallout = {int(Enums.Sin.AVARICE): &"FALLOUT_DOOR",
			DialogueDef.ROBBED: &"FALLOUT_FOLLOW"}
	Game.set_flag(&"robbed_baker")
	Bus.bell_rang.emit(Enums.Bell.SEXT)
	await frames(2)
	Bus.bell_rang.emit(Enums.Bell.VESPERS)
	await frames(2)
	assert_eq(said, [&"FALLOUT_FOLLOW"] as Array[StringName])
