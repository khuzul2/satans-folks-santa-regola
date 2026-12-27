extends AiTestBase
## The fighting stance: a body whose clips name `guard` stands in it in a fight, reels to the side a blow throws it, and steps into its
## blows from a little beyond its engage range. A body without the clips plays idle.


## Gives `a` a copy of its archetype with `extra` clips added (clips it has loaded already, under new logical names).
func _with_clips(a: CombatActor, extra: Dictionary[StringName, StringName]) -> void:
	var fake: ArchetypeDef = a.archetype.duplicate() as ArchetypeDef
	var clips: Dictionary[StringName, StringName] = a.archetype.clips.duplicate()
	clips.merge(extra, true)
	fake.clips = clips
	a.archetype = fake
	a.brain.arch = fake


## Gives `a` a copy of its archetype without the clips of the logical names `gone`.
func _strip_clips(a: CombatActor, gone: Array[StringName]) -> void:
	_with_clips(a, {})
	for logical: StringName in gone:
		a.archetype.clips.erase(logical)


## How far a blow that staggers and shoves it `metres` away from the player takes it in all.
func _driven_back(a: CombatActor, metres: float) -> float:
	await frames(60)
	a.global_position = Vector3(0.0, 0.05, -4.0)
	a.velocity = Vector3.ZERO
	await frames(10)
	var info: HitInfo = hit_info(4.0, 0.0, Enums.BodyPart.TORSO)
	info.direction = Vector3.FORWARD
	a.last_info = info
	a.last_hit_age_s = 0.0
	a.global_position = Vector3(0.0, 0.05, -1.1)
	await frames(2)
	a.last_hit_age_s = 0.0
	var from: Vector3 = a.global_position
	a.apply_stagger(0.6)
	a.apply_knockback(info.direction, metres)
	await frames(36)
	var moved: Vector3 = a.global_position - from
	moved.y = 0.0
	return moved.length()


func _still(a: CombatActor) -> void:
	a.staged = true                            # no brain ticks over the body: only what the test asks of it


func test_a_fighting_body_stands_in_its_guard_and_each_at_a_place_of_its_own() -> void:
	await make_world(51)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -4.0), true)
	var b: CombatActor = spawn(&"en_brigand", Vector3(2.0, 0.05, -4.0), true)
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.ALERT, 120) >= 0, "alerted")
	await frames(2)
	assert_eq(a.animator.current, &"Brigand_Guard", "alert: the stance")
	_still(a)
	_still(b)
	a.velocity = Vector3.ZERO
	a.play_locomotion()
	assert_eq(a.animator.current, &"Brigand_Guard", "standing in a fight: the stance")
	var clip: StringName = a.clip_of(&"guard")
	var apart: float = absf(a.animator.start_s[clip] - b.animator.start_s[clip])
	assert_true(minf(apart, a.animator.length_of(clip) - apart) > 0.1, "two of them are not in step (%.2f s apart)" % apart)
	a.global_position = Vector3(0.0, 0.05, -9.0)
	a.play_locomotion()
	assert_eq(a.animator.current, &"Brigand_Idle", "beyond guard_from_m: idle")


func test_an_archetype_without_the_clips_plays_idle() -> void:
	await make_world(52)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0), true)
	_strip_clips(a, [&"guard", &"advance", &"stagger_l", &"stagger_r"])
	await frames(2)
	_still(a)
	assert_false(a.archetype.clips.has(&"guard"), "a body with no stance clip")
	assert_eq(a.standing_clip(), &"idle")
	a.velocity = Vector3.ZERO
	a.play_locomotion()
	assert_eq(a.animator.current, a.clip_of(&"idle"), "idle, as before")
	a.apply_stagger(0.5)
	await frames(60)
	assert_eq(a.animator.current, a.clip_of(&"idle"), "and back to idle after a stagger")


func test_a_fighting_body_walks_forward_in_its_advance_clip() -> void:
	await make_world(53)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -4.0), true)
	await frames(60)
	_still(a)
	_with_clips(a, {&"advance": &"Brigand_Parry"})
	a.archetype.gait_speeds = {&"advance": 1.2}
	a.velocity = a.forward() * 1.5
	a.play_locomotion()
	assert_eq(a.animator.current, &"Brigand_Parry", "the advance, not the walk")
	assert_true(absf(a.animator.speed - 1.25 / a.legs) < 0.01, "at the pace of its feet (%.2f, legs %.2f)" % [a.animator.speed, a.legs])
	a.velocity = a.forward() * 3.4
	a.play_locomotion()
	assert_eq(a.animator.current, a.clip_of(&"run"), "running is running")


func test_a_blow_throws_it_to_the_side_it_pushes_and_drives_it_back() -> void:
	await make_world(54)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -4.0), true)
	await frames(90)
	_still(a)
	_with_clips(a, {&"stagger_l": &"Brigand_Parry", &"stagger_r": &"Brigand_Backhand"})
	player.combat.equip_slot(1)                       # the pitchfork: it is not driven further than that weapon reaches
	for side: float in [1.0, -1.0]:
		await frames(60)
		a.global_position = Vector3(0.0, 0.05, -1.1)
		await frames(2)
		var info: HitInfo = hit_info(4.0, 0.0, Enums.BodyPart.TORSO)
		info.direction = (a.global_transform.basis.x * side + a.global_transform.basis.z * 0.5).normalized()
		a.last_info = info
		a.last_hit_age_s = 0.0
		var from: Vector3 = a.global_position
		a.apply_stagger(0.6, side > 0.0)
		assert_eq(a.animator.current, &"Brigand_Backhand" if side > 0.0 else &"Brigand_Parry", "thrown to its own %s" % ("right" if side > 0.0 else "left"))
		var rate: float = clampf(a.animator.length_of(a.animator.current) / 0.6, 0.8, 1.5)
		assert_true(absf(a.animator.speed - rate) < 0.01, "stretched over the stagger (%.2f)" % a.animator.speed)
		await frames(24)
		var moved: Vector3 = a.global_position - from
		moved.y = 0.0
		assert_true(absf(moved.length() - a.archetype.stagger_step_m) < 0.05, "driven back %.2f m" % moved.length())
		assert_true(moved.normalized().dot(info.direction) > 0.95, "along the blow")
	var step: float = a.archetype.stagger_step_m
	var light: float = await _driven_back(a, 0.2)
	assert_true(absf(light - step) < 0.1, "a light knock-back leaves the step (%.2f m, step %.2f)" % [light, step])
	var heavy_m: float = CombatActor.REEL_UNDER_M + 0.6
	assert_true(heavy_m < a.archetype.shove_knockdown_m, "a shove that leaves it on its feet")
	var heavy: float = await _driven_back(a, heavy_m)
	a.archetype.stagger_step_m = 0.0                        # the same shove with no step to add
	var alone: float = await _driven_back(a, heavy_m)
	a.archetype.stagger_step_m = step
	print("[AI] driven back: light %.2f m, heavy %.2f m, the same with no step %.2f m" % [light, heavy, alone])
	assert_true(absf(heavy - alone) < 0.05 and heavy > 0.3, "a longer knock-back takes the place of the step (%.2f m, alone %.2f m)" % [heavy, alone])


func test_it_begins_its_blow_beyond_its_engage_range_and_steps_in() -> void:
	await make_world(55)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -4.0), true)
	a.manner = null
	a.brain.manner = null
	var floor_m: float = maxf(a.archetype.standoff_m, player.tuning.radius + a.capsule_radius)
	var blows: int = 0
	var nearest: float = INF
	var began: float = 0.0
	var was: int = a.brain.state
	for f: int in range(60 * 25):
		await frames(1)
		if Game.state.player.wound_points >= 3:
			Game.set_wounds(0, 0.0)
		nearest = minf(nearest, a.distance_to_target())
		if a.brain.state == Brain.S.WINDUP and was != Brain.S.WINDUP:
			began = a.distance_to_target()
		if a.brain.state == Brain.S.RECOVER and was == Brain.S.ACTIVE:
			var range_m: float = a.engage_range_m(a.brain.attack)
			print("[AI] step-in: %s begun at %.2f m (engage %.2f), ends at %.2f m, landed %d of %d" % [a.brain.attack.id, began, range_m, a.distance_to_target(), a.attacks_landed, blows + 1])
			blows += 1
			assert_true(a.distance_to_target() <= a.blow_reach_m(a.brain.attack), "it arrives within reach")
		was = a.brain.state
		if blows >= 4:
			break
	assert_true(blows >= 4, "it strikes (%d)" % blows)
	assert_eq(a.attacks_landed, blows, "every blow lands on a player who stands still")
	assert_true(nearest >= floor_m - 0.02, "never nearer than its standoff (%.2f, floor %.2f m)" % [nearest, floor_m])


func test_the_windup_starts_from_beyond_the_engage_range() -> void:
	await make_world(56)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -5.0), true)
	a.manner = null
	a.brain.manner = null
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.WINDUP, 60 * 15) >= 0, "it winds up")
	var from: float = a.distance_to_target()
	var range_m: float = a.engage_range_m(a.brain.attack)
	assert_true(from > range_m + 0.2 and from <= range_m + a.archetype.step_in_m, "begun at %.2f m, engage %.2f" % [from, range_m])
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.ACTIVE, 120) >= 0, "it strikes")
	assert_true(a.distance_to_target() < from - 0.2, "having stepped in to %.2f m" % a.distance_to_target())
	await frames(2)
	assert_eq(a.attacks_landed, 1, "and the blow lands")


func test_a_stagger_never_takes_it_out_of_a_knifes_reach() -> void:
	await make_world(57)
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -4.0), true)
	await frames(60)
	_still(a)
	player.combat.equip_slot(0)
	await frames(30)
	var reach: float = player.combat.weapon.reach
	assert_true(reach < 1.0, "the knife (%.2f m)" % reach)
	var most: float = reach + a.space.step_back_past_reach_m
	a.global_position = Vector3(0.0, 0.05, -(most - 0.2))
	a.velocity = Vector3.ZERO
	for i: int in range(3):
		await frames(2)
		var info: HitInfo = hit_info(1.0, 0.0, Enums.BodyPart.TORSO)
		info.direction = Vector3.FORWARD
		a.last_info = info
		a.last_hit_age_s = 0.0
		a.apply_stagger(0.4)
		await frames(40)
		assert_true(a.distance_to_target() <= most + 0.02, "after blow %d at %.2f m, knife and step %.2f" % [i + 1, a.distance_to_target(), most])


func test_a_reel_stops_at_a_ledge() -> void:
	await make_world(58)
	var block: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(2.0, 2.0, 2.0)
	shape.shape = box
	block.add_child(shape)
	block.collision_layer = Layers.WORLD
	root.add_child(block)
	block.global_position = Vector3(6.0, 1.0, 0.0)
	var a: CombatActor = spawn(&"en_brigand", Vector3(6.0, 2.05, -0.5), false)
	_still(a)
	await frames(20)
	assert_true(a.is_on_floor() and a.global_position.y > 1.9, "it stands on the block")
	a.apply_stagger(0.6)
	a._reel_m = 1.5                                 # a step that would carry it well over the edge at z = -1
	a._reel_dir = Vector3.FORWARD
	a._reel_t = 0.0
	await frames(40)
	assert_true(a.global_position.y > 1.9 and a.global_position.z > -1.0, "it stays on the block (%s)" % a.global_position)


func test_with_nothing_in_hand_it_drops_the_stance() -> void:
	await make_world(59)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -3.0), true)
	await frames(30)
	_still(a)
	assert_eq(a.standing_clip(), &"guard")
	a.disarm(Vector3.FORWARD)
	assert_eq(a.standing_clip(), &"idle")
	a.velocity = a.forward() * 1.5
	a.play_locomotion()
	assert_eq(a.animator.current, a.clip_of(&"walk"), "and walks, with no advance")


func test_a_feint_that_must_be_struck_steps_in() -> void:
	await make_world(60)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -5.0), true)
	a.manner = null
	a.brain.manner = null
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.WINDUP, 60 * 15) >= 0, "it winds up")
	var brain: HumanoidBrain = a.brain as HumanoidBrain
	brain._feint_next = true
	brain._step_left_m = 0.0                         # as a windup meant as a feint begins
	brain.falter(2.0)
	assert_true(brain._step_left_m > 0.0, "the real blow has its step")
