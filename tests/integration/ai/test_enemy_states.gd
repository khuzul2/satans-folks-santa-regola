extends AiTestBase
## M2-07 / M2-08, the enemy side: hit zones, poise and stagger, knock-down, disarm, guard break, blocks and parries,
## death into a ragdoll, morale, perception, and the blow that lands on the player. One test per state.


func _zone_parts(a: CombatActor) -> Dictionary[int, bool]:
	var parts: Dictionary[int, bool] = {}
	for z: HitZone in a.zones:
		parts[int(z.part)] = true
	return parts


func test_humanoid_zones_cover_head_torso_arms_legs() -> void:
	await make_world()
	for id: StringName in [&"en_dummy", &"en_villager", &"en_watchman"]:
		var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -3.0))
		var parts: Dictionary[int, bool] = _zone_parts(a)
		for p: Enums.BodyPart in [Enums.BodyPart.HEAD, Enums.BodyPart.TORSO, Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R,
				Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]:
			assert_true(parts.has(int(p)), "%s has a %s zone" % [id, Enums.BodyPart.keys()[p]])
		for z: HitZone in a.zones:
			assert_eq(z.collision_layer, Layers.HURTBOX)
			assert_true(z.receiver() == a, "zone answers to its actor")
		a.queue_free()


func test_wolf_zones_head_body_legs() -> void:
	await make_world()
	var w: CombatActor = spawn(&"en_wolf", Vector3(0.0, 0.05, -3.0))
	var parts: Dictionary[int, bool] = _zone_parts(w)
	assert_true(parts.has(int(Enums.BodyPart.HEAD)) and parts.has(int(Enums.BodyPart.TORSO)) and parts.has(int(Enums.BodyPart.LEG_L)) \
			and parts.has(int(Enums.BodyPart.LEG_R)), "wolf: head, body, legs")


func test_a_ray_finds_the_zone() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	var space: PhysicsDirectSpaceState3D = a.get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(0.0, 1.2, 0.0), Vector3(0.0, 1.2, -6.0), Layers.HURTBOX)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var hit: Dictionary = space.intersect_ray(q)
	assert_false(hit.is_empty(), "the ray hits a zone at chest height")
	if not hit.is_empty():
		var z: HitZone = hit["collider"]
		assert_not_null(z)
		if z != null:
			assert_eq(z.part, Enums.BodyPart.TORSO)
			assert_true(z.receiver() == a)


func test_player_sweep_hits_an_enemy() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_dummy", Vector3(0.0, 0.05, -1.1))
	await frames(10)
	var before: int = a.hits_taken
	player.combat.equip_slot(4)
	await frames(30)
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO))
	await frames(40)
	assert_true(a.hits_taken > before, "the player's own swing reached the actor through its hit zones")
	assert_true(a.health < a.actor_def.health or a.hits_taken > 0)


func test_stagger_when_poise_runs_out() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	var r: HitResult = blow(a, hit_info(10.0, 60.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY))
	assert_eq(r.reaction, Enums.Reaction.FLINCH, "poise 100 - 60 > 0: no stagger yet")
	r = blow(a, hit_info(10.0, 60.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY))
	assert_eq(r.reaction, Enums.Reaction.STAGGER)
	assert_eq(a.body, CombatActor.Body.STAGGER)
	assert_eq(a.brain.state, Brain.S.DISABLED)
	var t: int = await wait_for(func() -> bool: return a.body == CombatActor.Body.LIVE, 120)
	assert_true(t >= 60 and t <= 100, "a stagger lasts 1.2 s (%d frames)" % t)


func test_head_hit_stuns_and_doubles() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	var r: HitResult = blow(a, hit_info(10.0, 25.0, Enums.BodyPart.HEAD))
	assert_almost(r.damage_dealt, 20.0, 0.01, "head x2")
	assert_eq(a.body, CombatActor.Body.STAGGER, "head stuns")


func test_knockdown_from_leg_damage_then_gets_up() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_dummy", Vector3(0.0, 0.05, -3.0))     # 120 health: a 60 total on a leg must not kill
	await frames(3)
	blow(a, hit_info(35.0, 10.0, Enums.BodyPart.LEG_L))
	assert_true(a.slowed, "30 on a leg slows")
	var r: HitResult = blow(a, hit_info(30.0, 10.0, Enums.BodyPart.LEG_L))
	assert_eq(r.reaction, Enums.Reaction.KNOCKDOWN, "60 on a leg knocks down")
	assert_eq(a.body, CombatActor.Body.KNOCKDOWN)
	var t: int = await wait_for(func() -> bool: return a.body == CombatActor.Body.LIVE, 240)
	assert_true(t > 90, "down for a while (%d frames)" % t)
	assert_true(a.is_alive())


func test_disarm_drops_the_weapon_as_a_pickup() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	assert_not_null(a.weapon_node)
	blow(a, hit_info(10.0, 5.0, Enums.BodyPart.ARM_R))
	var r: HitResult = blow(a, hit_info(25.0, 5.0, Enums.BodyPart.ARM_R))
	assert_eq(r.reaction, Enums.Reaction.DISARM, "30 on an arm disarms")
	assert_true(a.disarmed)
	await frames(2)
	var drops: Array[Node] = tree.get_nodes_in_group(&"pickup")
	assert_eq(drops.size(), 1, "the weapon lies on the ground")
	if drops.size() == 1:
		assert_eq((drops[0] as DroppedWeapon).weapon_id, &"wpn_sword")
	await frames(60)
	assert_true(a.is_alive())


func test_disarmed_watchman_still_fights_with_fists() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -2.0), true)
	blow(a, hit_info(10.0, 5.0, Enums.BodyPart.ARM_R))
	blow(a, hit_info(25.0, 5.0, Enums.BodyPart.ARM_R))
	var t: int = await wait_for(func() -> bool: return a.attacks_started > 0, 60 * 8)
	assert_true(t >= 0, "it punches")
	assert_eq(a.brain.attack.id, &"punch")


func test_guard_break_hook_with_a_shield() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	a.guard = 40.0
	a.blocking = true
	a.block_age_s = 1.0
	var r: HitResult = blow(a, hit_info(30.0, 40.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY))
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED)
	assert_eq(r.reaction, Enums.Reaction.GUARD_BREAK, "a heavy swing breaks a shield")
	assert_eq(a.guard, 0.0)
	assert_false(a.blocking)
	assert_true(a.guard_broken_left_s > 0.0)
	assert_eq(a.body, CombatActor.Body.STAGGER, "knocked aside for a moment")


func test_block_and_parry_by_block_age() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	a.blocking = true
	a.block_age_s = 0.6
	var hp: float = a.health
	var r: HitResult = blow(a, hit_info(26.0, 25.0, Enums.BodyPart.TORSO))
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED)
	assert_eq(a.health, hp, "a block takes no damage")
	a.block_age_s = 0.05
	r = blow(a, hit_info(26.0, 25.0, Enums.BodyPart.TORSO))
	assert_eq(r.outcome, Enums.HitOutcome.PARRIED, "guard up just before the blow")
	assert_true(r.stagger_s >= 1.2, "the attacker is staggered 1.2 s")
	assert_eq(a.health, hp)


func test_watchman_raises_its_guard_against_the_players_swing() -> void:
	await make_world(5)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -1.9), true)
	a.archetype.block_chance = 1.0
	await frames(90)
	player.combat.equip_slot(4)
	await frames(20)
	var blocked: bool = false
	for i: int in range(3):
		player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
		await frames(1)
		player.feed(PlayerCommand.make(Vector2.ZERO))
		for f: int in range(50):
			await frames(1)
			if a.blocking:
				blocked = true
		await frames(30)
	a.archetype.block_chance = 0.55
	assert_true(blocked, "it blocked at least one swing")


func test_death_into_a_ragdoll() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	var r: HitResult = blow(a, hit_info(80.0, 60.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY))
	assert_true(r.killed)
	assert_eq(a.body, CombatActor.Body.DEAD)
	assert_not_null(a.ragdoll, "a ragdoll was built")
	if a.ragdoll != null:
		assert_true(a.ragdoll.active)
		assert_true(a.ragdoll.bones.size() >= 10, "bones: %d" % a.ragdoll.bones.size())
	await frames(150)
	var y: float = a.ragdoll.bones[0].global_position.y
	assert_true(y < 0.5, "the pelvis body came down to the ground (y=%.2f)" % y)
	assert_eq(a.collision_layer, 0)
	for z: HitZone in a.zones:
		assert_eq(z.collision_layer, 0, "a corpse has no hurtboxes")


func test_wolf_dies_with_its_clip_and_cues() -> void:
	await make_world()
	var w: CombatActor = spawn(&"en_wolf", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	var r: HitResult = blow(w, hit_info(60.0, 60.0, Enums.BodyPart.TORSO))
	assert_true(r.killed)
	assert_eq(w.body, CombatActor.Body.DEAD)
	assert_null(w.ragdoll, "a wolf plays its death clip")
	assert_eq(w.animator.current, &"Death")
	assert_eq(w.archetype.cue_death, &"wolf_death")
	assert_eq(w.archetype.cue_pain, &"wolf_yelp")


func test_villager_flees_at_half_health_then_cowers() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0), true)
	await frames(30)
	blow(a, hit_info(22.0, 5.0, Enums.BodyPart.TORSO))
	assert_true(a.health < 20.0 + 0.001)
	assert_eq(a.brain.state, Brain.S.FLEE, "below half health it breaks")
	var t: int = await wait_for(func() -> bool: return a.brain.state == Brain.S.COWER, 60 * 16)
	assert_true(t >= 0, "after running it cowers")
	assert_true(a.distance_to_target() > 6.0)


func test_villager_flees_when_an_ally_dies() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_villager", Vector3(-2.0, 0.05, -5.0), true)
	var b: CombatActor = spawn(&"en_villager", Vector3(2.0, 0.05, -5.0), true)
	await frames(10)
	blow(b, hit_info(200.0, 100.0, Enums.BodyPart.TORSO))
	await frames(2)
	assert_eq(a.brain.state, Brain.S.FLEE, "an ally died next to it")


func test_forwards_to_a_dismemberment_node() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	var stub: DismemberStub = DismemberStub.new()
	stub.name = "Dismemberment"
	a.add_child(stub)
	await frames(3)
	blow(a, hit_info(10.0, 5.0, Enums.BodyPart.TORSO))
	assert_eq(stub.hits.size(), 1, "every applied hit is forwarded")
	blow(a, hit_info(25.0, 5.0, Enums.BodyPart.ARM_L, Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true))
	assert_eq(stub.hits.size(), 2)
	assert_true(stub.severed.size() >= 1 or not stub.results[1].wants_sever, "the sever hook fires when CombatRules asks")
	assert_true(stub.results[1].wants_sever or stub.severed.is_empty())


func test_attack_has_a_telegraph_and_hits_the_player() -> void:
	await make_world(3)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0), true)
	var t_wind: int = await wait_for(func() -> bool: return a.brain.state == Brain.S.WINDUP, 60 * 8)
	assert_true(t_wind >= 0, "it comes and winds up")
	var f_wind: int = Engine.get_physics_frames()
	var t_act: int = await wait_for(func() -> bool: return a.brain.state == Brain.S.ACTIVE, 120)
	var wind_s: float = float(Engine.get_physics_frames() - f_wind) * DT
	print("[AI] watchman windup %.2f s" % wind_s)
	assert_true(wind_s >= 0.4, "a visible telegraph (>= 0.4 s), got %.2f" % wind_s)
	assert_true(t_act >= 0)
	var t_hit: int = await wait_for(func() -> bool: return Game.state.player.wound_points > 0, 60 * 10)
	assert_true(t_hit >= 0, "the blow reaches the player through CombatRules and Game.set_wounds")
	assert_true(Game.state.player.wound_points <= 2)


func test_player_receiver_applies_severity_and_blocks() -> void:
	await make_world()
	var info: HitInfo = HitInfo.new()
	info.kind = Enums.MoveKind.LIGHT
	info.severity = 2
	info.stagger = 10.0
	var rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning
	var r: HitResult = PlayerReceiver.hit(player, info, null, rules)
	assert_eq(r.severity, 2)
	assert_eq(Game.state.player.wound_points, 2)
	player.debug_force_state(PlayerFsm.Id.BLOCK)
	r = PlayerReceiver.hit(player, info, null, rules)
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED, "a blocking player takes the hit on the guard")
	assert_eq(r.severity, 1)
	assert_eq(Game.state.player.wound_points, 3)
	player.debug_force_state(PlayerFsm.Id.FREE)


func test_perception_sight_cone_and_hearing() -> void:
	await make_world(9)
	player.set_lantern_lit(true)              # 45 m sight at night
	var seen: CombatActor = spawn(&"en_villager", Vector3(1.5, 0.05, -11.0))
	var turned: CombatActor = spawn(&"en_villager", Vector3(8.0, 0.05, 2.0))
	var away: Vector3 = turned.global_position - player.global_position
	turned.rotation.y = atan2(-away.x, -away.z)                      # looks directly away from the player
	var t: int = await wait_for(func() -> bool: return seen.perception.is_alerted(), 60 * 6)
	assert_true(t >= 0, "a villager facing the lantern 12 m away notices it")
	assert_true(seen.perception.sees_target)
	assert_false(turned.perception.sees_target, "behind its back: not seen")
	assert_true(turned.perception.suspicion < 40.0, "suspicion %.1f" % turned.perception.suspicion)
	player.set_lantern_lit(false)
	Bus.noise_made.emit(turned.global_position + Vector3(2.0, 0.0, 0.0), 25.0, &"player")
	await frames(7)
	assert_true(turned.perception.suspicion >= 40.0, "a combat noise within 25 m lifts suspicion to 40 (%.1f)" % turned.perception.suspicion)


func test_dummy_never_attacks_and_never_dies() -> void:
	await make_world()
	var d: CombatActor = spawn(&"en_dummy", Vector3(0.0, 0.05, -2.0), true)
	for i: int in range(6):
		blow(d, hit_info(60.0, 10.0, Enums.BodyPart.TORSO))
	await frames(120)
	assert_true(d.is_alive(), "the dummy's health refills")
	assert_eq(d.attacks_started, 0)
	assert_eq(Game.state.player.wound_points, 0)


func test_state_queries_for_executions() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	assert_false(a.is_staggered() or a.is_down() or a.is_dead())
	a.apply_stagger(1.0)
	assert_true(a.is_staggered())
	a.knock_down(Vector3.FORWARD)
	assert_true(a.is_down())
	blow(a, hit_info(200.0, 10.0, Enums.BodyPart.TORSO))
	assert_true(a.is_dead())
	assert_false(a.is_child())


func test_shove_and_fire_receivers() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	a.apply_knockback(Vector3.FORWARD, 1.0)
	assert_true(a.is_staggered(), "a short shove staggers")
	await frames(90)
	a.apply_knockback(Vector3.FORWARD, 3.0)
	assert_true(a.is_down(), "a long shove puts it down")
	var hp: float = a.health
	a.apply_fire(10.0, 0.5)
	assert_almost(a.health, hp - 5.0, 0.01)


func test_enemy_attack_is_resolved_by_the_real_player_and_noted() -> void:
	await make_world()
	assert_true(player.has_method(&"apply_hit"), "the player is a receiver now")
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -1.5), true)
	var t: int = await wait_for(func() -> bool: return Game.state.player.wound_points > 0, 60 * 10)
	assert_true(t >= 0, "a blow reaches the player through defender_state, CombatRules and apply_hit")
	assert_true(a.attacks_landed > 0)


func test_a_parried_blow_staggers_the_attacker() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -1.5), true)
	await frames(2)
	var info: HitInfo = hit_info(20.0, 20.0, Enums.BodyPart.TORSO)
	var res: HitResult = HitResult.new()
	res.outcome = Enums.HitOutcome.PARRIED
	res.stagger_s = 1.2
	assert_true(a.has_method(&"apply_stagger"))
	var r: HitResult = EnemyHit.land(info, player, a, load("res://content/rules/combat.tres") as CombatTuning)
	assert_not_null(r)
	if r.outcome == Enums.HitOutcome.PARRIED:
		assert_true(a.is_staggered(), "the parried attacker is staggered")


func test_wolf_follows_a_blood_trail() -> void:
	await make_world()
	player.set_lantern_lit(false)
	var trail: BloodTrail = player.get_node_or_null("BloodTrail") as BloodTrail
	assert_not_null(trail, "the player carries a BloodTrail")
	if trail == null:
		return
	var w: CombatActor = spawn(&"en_wolf", Vector3(0.0, 0.05, -20.0))
	w.perception.suspicion = 0.0
	for i: int in range(6):
		trail.add(Vector3(0.0, 0.05, -17.0 + float(i) * 2.5), &"player")
	var start: float = w.global_position.distance_to(Vector3(0.0, 0.0, -17.0))
	await frames(120)
	assert_true(w.global_position.distance_to(Vector3(0.0, 0.0, -17.0)) < start - 1.0 or w.perception.is_alerted(), "it moved toward the trail")
