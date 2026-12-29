extends AiTestBase
## LOOK-5: the burial on the arena floor: who stands there, the heads that turn, the flight, and the cross that stays.

const PARENT_AT: Vector3 = Vector3(15.3, 0.0, -11.0)   # puts the first grave at (3.4, -8), its ring inside the arena

var director: BurialDirector


func after_each() -> void:
	BurialRules.forced = -1
	super.after_each()


func _make(kind_id: StringName = &"en_villager#700") -> void:
	await make_world(41)
	Game.kill_npc(kind_id, &"player", 0)
	Clock.set_hour(9.6)
	Game.state.time.day += 1
	var church: Node3D = Node3D.new()
	church.position = PARENT_AT
	arena.add_child(church)
	director = BurialDirector.new()
	director.ground_from_field = false
	church.add_child(director)
	director.refresh(false)
	await frames(10)


func _grave() -> Vector3:
	return PARENT_AT + Vector3(director.grave().x, 0.0, director.grave().y)


func test_villagers_stand_unarmed_and_still_round_the_grave() -> void:
	await _make()
	assert_true(director.active)
	var n: int = director.mourners.size()
	assert_true(n >= 7 and n <= 9, "%d" % n)
	for a: CombatActor in director.mourners:
		assert_true(a.staged)
		assert_null(a.weapon_node, "no pitchfork at a grave")
		assert_true(String(a.animator.current).begins_with("Mourn"), "in a mourning pose: %s" % a.animator.current)
		var gap: float = Vector2(a.global_position.x - _grave().x, a.global_position.z - _grave().z).length()
		assert_true(gap < 5.0, "%.2f" % gap)
		assert_true(absf(BurialDirector.head_angle_deg(a, _grave())) < 10.0, "faces the grave %.1f, at %s, planned %s" % [BurialDirector.head_angle_deg(a, _grave()), a.global_position - PARENT_AT, director._plan[director.mourners.find(a)].spot])
	var before: Vector3 = director.mourners[0].global_position
	await frames(90)
	assert_true(director.mourners[0].global_position.distance_to(before) < 0.1, "stands still with the player in sight")
	assert_eq(director.mourners[0].brain.state, Brain.S.IDLE)


func test_brigands_alone_bring_four_or_five() -> void:
	await _make(&"en_brigand#701")
	assert_true(director.mourners.size() >= 4 and director.mourners.size() <= 5)


func test_heads_turn_one_after_another_and_go_down_again() -> void:
	await _make()
	player.global_position = _grave() + Vector3(2.4, 0.05, 0.0)
	await frames(60)
	for t: MournerHeadTurn in director.head_turns:
		assert_eq(t.weight, 0.0, "not before two seconds")
	await frames(110)
	var turned: int = 0
	for t: MournerHeadTurn in director.head_turns:
		turned += 1 if t.weight > 0.0 else 0
	assert_true(turned > 0 and turned < director.head_turns.size(), "one after another: %d" % turned)
	await frames(240)
	for i: int in range(director.mourners.size()):
		var angle: float = BurialDirector.head_angle_deg(director.mourners[i], player.global_position)
		var t: MournerHeadTurn = director.head_turns[i]
		if BurialRules.turns_at_all(angle):
			assert_almost(t.weight, 1.0, 0.01)
			assert_true(absf(t.yaw_deg) <= 35.01 and absf(t.spine_deg) <= 15.01)
		else:
			assert_eq(t.weight, 0.0, "back to the player: stays")
	player.global_position = Vector3(-7.0, 0.05, 3.0)
	await frames(90)
	for t: MournerHeadTurn in director.head_turns:
		assert_eq(t.weight, 0.0, "they look down again")


func test_one_struck_and_all_flee() -> void:
	await _make()
	var hit: CombatActor = director.mourners[1]
	blow(hit, hit_info(5.0, 5.0, Enums.BodyPart.TORSO))
	await frames(2)
	assert_true(director.fled)
	for a: CombatActor in director.mourners:
		assert_false(a.staged)
		if a.body != CombatActor.Body.DEAD and a.body == CombatActor.Body.LIVE:
			assert_true(a.brain.state == Brain.S.FLEE or a.brain.state == Brain.S.DISABLED, a.brain.state_name())


func test_a_cross_and_a_mound_stay_after_the_morning() -> void:
	await _make()
	var crosses: Node = director.get_node("Crosses")
	assert_eq(crosses.get_child_count(), 0, "an open grave and no cross yet")
	assert_eq(director.get_node("Grave").get_child_count(), 1, "the pit")
	assert_true(director.pit.visible and director.depth == 1.0, "open: one of the three of old")
	Clock.set_hour(11.6)
	director.refresh(false)
	await frames(3)
	assert_false(director.active)
	assert_eq(director.mourners.size(), 0)
	assert_eq(tree.get_nodes_in_group(&"combat_actor").size(), 0)
	assert_eq(director.get_node("Grave").get_child_count(), 0)
	assert_true(crosses.get_child_count() >= 1, "its cross (and a mound, if the model brings none)")
	var stayed: int = crosses.get_child_count()
	Game.state.time.day += 3
	director.refresh(false)
	assert_eq(crosses.get_child_count(), stayed, "for good")


func test_nothing_appears_while_the_player_looks() -> void:
	await make_world(42)
	Game.kill_npc(&"en_villager#702", &"player", 0)
	Clock.set_hour(9.6)
	Game.state.time.day += 1
	var church: Node3D = Node3D.new()
	church.position = PARENT_AT + Vector3(0.0, 0.0, -6.0)      # the grave 15 m ahead, in view
	arena.add_child(church)
	director = BurialDirector.new()
	director.ground_from_field = false
	church.add_child(director)
	await frames(40)
	assert_eq(director.mourners.size(), 0, "nobody appears while looked at")
	assert_false(director.pit.visible, "no pit either")
	player.set_look(PI, 0.0)
	await frames(60)
	assert_true(director.mourners.size() > 0 and director.pit.visible, "set up behind the player's back")


func test_the_console_forces_and_removes_it() -> void:
	await make_world(43)
	Clock.set_hour(14.0)
	var church: Node3D = Node3D.new()
	church.position = PARENT_AT
	arena.add_child(church)
	director = BurialDirector.new()
	director.ground_from_field = false
	church.add_child(director)
	var console: DebugCommands = DebugCommands.new(tree)
	console.run("burial now")
	assert_true(director.active)
	console.run("burial off")
	assert_false(director.active)


func test_the_second_grave_leaves_the_first_where_it_is() -> void:
	await _make()
	Clock.set_hour(11.6)
	director.refresh(false)
	var first: Vector3 = (director.get_node("Crosses").get_child(0) as Node3D).global_position
	Game.kill_npc(&"en_villager#703", &"player", 0)
	Game.state.time.day += 1
	Clock.set_hour(9.6)
	director.refresh(false)
	await frames(5)
	assert_true(director.active)
	assert_eq(director.plot, 1)
	assert_true((director.get_node("Crosses").get_child(0) as Node3D).global_position.distance_to(first) < 0.01, "the first cross stays put")
