extends AiTestBase
## The herbalist's healing in the game (studio/talk/plan.md): the talk holds the player for 15 real seconds, then Unhurt and
## paid; left early, nothing is paid.

const SPEAKER: StringName = &"npc_herbalist"

var talks: TalkService
var speaker: CombatActor


func _set_up() -> void:
	assert_eq(TalkFixture.load_all(), [] as Array[String])
	await make_world()
	talks = TalkService.new()
	root.add_child(talks)
	var def: ActorDef = Content.actor(SPEAKER).duplicate() as ActorDef
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.fixed_id = SPEAKER
	a.civil = true
	a.actor_def = def
	a.archetype = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	a.variant = 0
	var brain: VillagerBrain = VillagerBrain.new()
	a.brain_maker = func() -> Brain: return brain
	arena.add_child(a)
	a.global_position = Vector3(0.0, 0.05, -1.8)
	speaker = a
	await frames(5)


func after_each() -> void:
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Clock.set_dialogue(false)
	TalkFixture.unload()
	Game.new_game(1)


func _heal() -> Talk:
	player.wounds.hurt(3)
	player.wounds.since_combat_s = 999.0
	await frames(30)
	var t: Talk = talks.open(&"dlg_test_herbalist", speaker)
	assert_not_null(t, "opened")
	await frames(2)
	t.choose(t.line.choice_keys.find(&"SHOP_HEALING"))
	assert_true(talks.holds_player())
	return t


func test_the_healing_holds_the_player_and_leaves_them_unhurt() -> void:
	await _set_up()
	var t: Talk = await _heal()
	var from: Vector3 = player.global_position
	player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
	await frames(60)
	assert_true(player.global_position.distance_to(from) < 0.05, "held")
	player.feed(PlayerCommand.new())
	await frames(int(14.0 * 60.0) - 70)
	assert_eq(Game.state.player.pennies, 12, "not yet")
	assert_true(talks.service_fraction() > 0.8)
	await frames(150)
	assert_eq(Game.state.player.wound_points, 0, "Unhurt")
	assert_eq(Game.state.player.pennies, 6)
	assert_false(talks.holds_player())
	assert_true(talks.talk == t, "the counter stays open")
	player.wounds.hurt(1)
	await frames(3)
	assert_null(talks.talk, "a new small wound still ends the talk")


func test_stopping_early_keeps_the_money_and_the_wound() -> void:
	await _set_up()
	await _heal()
	var points: int = Game.state.player.wound_points
	await frames(120)
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))
	await frames(2)
	player.feed(PlayerCommand.new())
	assert_false(talks.holds_player())
	await frames(int(15.0 * 60.0))
	assert_eq(Game.state.player.pennies, 12)
	assert_eq(Game.state.player.wound_points, points)
