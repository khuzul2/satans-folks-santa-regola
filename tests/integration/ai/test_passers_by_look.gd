extends AiTestBase
## Gaze with a real body, brain and player: a villager you stand before looks at you now and then, and away again.

const SPEAKER: StringName = &"amb_01"


func _villager(at: Vector3) -> CombatActor:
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
	a.global_position = at                         # faces -Z, where the player stands, as its routine has it
	return a


## Seconds of `most` in which `gaze` looks at the player, and how many degrees the head is turned off its clip at most meanwhile.
func _looked(gaze: Gaze, most: float) -> Vector2:
	var looked_s: float = 0.0
	var turned: float = 0.0
	for i: int in range(roundi(most * 60.0)):
		await frames(1)
		if gaze.why == Gaze.Why.PASSING:
			looked_s += 1.0 / 60.0
			turned = maxf(turned, rad_to_deg(absf(gaze.turned.x)))
	return Vector2(looked_s, turned)


func test_who_you_stand_before_looks_at_you_now_and_then() -> void:
	await make_world()
	Clock.set_hour(12.0)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	var person: CombatActor = _villager(Vector3(1.5, 0.05, 3.0))       # 27 degrees off the way they face
	await frames(10)
	var gaze: Gaze = Gaze.of(person)
	assert_not_null(gaze)
	if gaze == null:
		return
	gaze._starer = false
	var seen: Vector2 = await _looked(gaze, 30.0)
	print("[GAZE] of 30 s: %.1f s, head turned by %.1f degrees" % [seen.x, seen.y])
	assert_true(seen.x > 1.0, "looks at who stands there: %.1f s of 30" % seen.x)
	assert_true(seen.x < 25.0, "and looks away again: %.1f s of 30" % seen.x)
	assert_true(seen.y > 12.0, "with the head: %.1f degrees" % seen.y)


## The village builds its people ahead, before they have a name: the light eyes and the resting look still have to be theirs.
func test_a_body_built_ahead_wakes_with_its_own_eyes_and_look() -> void:
	await make_world()
	var tuned: FaceMovesTuning = FaceMovesTuning.load_default()
	for id: StringName in [&"npc_hunter", &"npc_sacristan", &"npc_housekeeper"]:
		var def: ActorDef = Content.actor(id)
		var a: CombatActor = def.scene.instantiate() as CombatActor
		a.fixed_id = id
		a.civil = true
		a.actor_def = def
		a.archetype = Content.get_def(&"arch_villager") as ArchetypeDef
		a.variant = 0
		a.dormant = true
		a.brain_maker = func() -> Brain: return VillagerBrain.new()
		arena.add_child(a)
		a.finish_build()
		a.wake()
		var gaze: Gaze = Gaze.of(a)
		var face: FaceMoves = FaceMoves.of(a)
		assert_true(gaze != null and face != null, "%s has a face" % id)
		if gaze == null or face == null:
			continue
		var light: Vector2 = GazeTuning.load_default().light_of(id)
		assert_eq(gaze._light, light, "%s: the eyes" % id)
		if light != Vector2.ZERO:
			var sent: Vector4 = gaze._skin.get_instance_shader_parameter(Gaze.EYES)
			assert_eq(Vector2(sent.z, sent.w), light, "%s: on the skin" % id)
		if tuned.look_of.has(id):
			assert_eq(face._look, tuned.looks[tuned.look_of[id]], "%s: the resting look" % id)
		assert_eq(gaze._starer, hash(String(id)) % gaze.tuning.starer_every == 0, "%s: who stares" % id)


## So does an enemy that waits for its ambush.
func test_an_enemy_built_ahead_wakes_with_the_eyes_of_its_name() -> void:
	await make_world()
	var light: int = 0
	for i: int in range(18):
		var a: CombatActor = EnemySpawner.prepare(arena, &"en_brigand")
		EnemySpawner.place(a, Vector3(i * 1.5, 0.05, 6.0))
		var gaze: Gaze = Gaze.of(a)
		assert_eq(gaze._light, gaze.tuning.light_of(a.actor_id), "%s" % a.actor_id)
		light += int(gaze._light != Vector2.ZERO)
	assert_true(light > 0, "some of them have light eyes: %d of 18" % light)
