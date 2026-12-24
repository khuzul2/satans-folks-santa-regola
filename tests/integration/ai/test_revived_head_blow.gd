extends AiTestBase
## P3-61: a strong melee blow to the head ends a Revived for good, outside Ire too; the head stays on.


## One killing blow on a fresh Revived with 1 health left; how often `died` fired is in `_deaths`.
var _deaths: int = 0


func _struck(id: StringName, info: HitInfo, posture: CombatActor.Body = CombatActor.Body.LIVE) -> CombatActor:
	var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -6.0), false)
	await frames(2)
	_deaths = 0
	a.died.connect(func(_w: CombatActor, _i: HitInfo) -> void: _deaths += 1)
	if posture == CombatActor.Body.STAGGER:
		a.apply_stagger(1.0)
	elif posture == CombatActor.Body.KNOCKDOWN:
		a.knock_down(Vector3.BACK)
	a.health = 1.0
	blow(a, info)
	await frames(3)
	return a


func _mask(a: CombatActor) -> int:
	return (a.get_node("Dismemberment") as Dismemberment).severed_mask


func _built(weapon: StringName, move: StringName) -> HitInfo:
	var info: HitInfo = HitBuilder.build(Content.weapon(weapon), Content.get_def(move) as MoveDef, 1.0)
	info.part = Enums.BodyPart.HEAD
	info.direction = Vector3(0.0, 0.0, 1.0)
	return info


func _stays_dead(a: CombatActor, how: String) -> void:
	assert_eq(a.body, CombatActor.Body.DEAD, "%s: it stays dead" % how)
	assert_eq(_deaths, 1, "%s: died once" % how)
	assert_eq(_mask(a), 0, "%s: the head is on" % how)
	assert_true(CombatActor._corpses.has(a), "%s: a registered corpse" % how)
	assert_true(a.ended_by_head_blow, how)
	await frames(ceili(AmbushTuning.load_default().revive_s * 60.0) + 30)
	assert_eq(a.body, CombatActor.Body.DEAD, "%s: and does not climb out again" % how)
	assert_eq(a.revives_used, 0, how)
	assert_eq(_deaths, 1, "%s: still once" % how)


func _rises(a: CombatActor, how: String) -> void:
	assert_eq(a.body, CombatActor.Body.DOWNED, "%s: it goes down to rise again" % how)
	assert_eq(_deaths, 0, "%s: no death" % how)
	assert_false(a.ended_by_head_blow, how)


func test_strong_blows_to_the_head_end_it() -> void:
	await make_world(71)
	var blows: Dictionary[String, HitInfo] = {
		"heavy sword": _built(&"wpn_sword", &"mv_sword_heavy"),
		"heavy club": _built(&"wpn_club", &"mv_club_heavy"),
		"light at the threshold": hit_info(27.0, 0.0, Enums.BodyPart.HEAD),
		"blunt light blow above the threshold in Ire": hit_info(30.0, 0.0, Enums.BodyPart.HEAD, Enums.MoveKind.LIGHT, Enums.TAG_BLUNT, true),
	}
	for how: String in blows:
		var a: CombatActor = await _struck(&"en_revived", blows[how])
		await _stays_dead(a, how)
		a.queue_free()
		await frames(2)
	var elite: CombatActor = await _struck(&"en_elite_revived", _built(&"wpn_club", &"mv_club_heavy"), CombatActor.Body.STAGGER)
	await _stays_dead(elite, "the elite, staggered")
	elite.queue_free()
	await frames(2)
	var floored: CombatActor = await _struck(&"en_revived", _built(&"wpn_club", &"mv_club_heavy"), CombatActor.Body.KNOCKDOWN)
	await _stays_dead(floored, "knocked down")


func test_other_blows_leave_it_to_rise() -> void:
	await make_world(72)
	var blows: Dictionary[String, HitInfo] = {
		"weak light to the head": hit_info(10.0, 0.0, Enums.BodyPart.HEAD),
		"just under the threshold": hit_info(26.0, 0.0, Enums.BodyPart.HEAD),
		"heavy sword to the torso": hit_info(42.0, 0.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY),
		"arrow to the head": Projectile.default_hit(&"proj_arrow", &"player"),
		"bolt to the head": Projectile.default_hit(&"proj_bolt", &"player"),
		"thrown knife to the head": Projectile.default_hit(&"proj_throwing_knife", &"player"),
	}
	for how: String in blows:
		var info: HitInfo = blows[how]
		if not how.ends_with("torso"):
			info.part = Enums.BodyPart.HEAD
		var a: CombatActor = await _struck(&"en_revived", info)
		_rises(a, how)
		a.queue_free()
		await frames(2)


func test_a_downed_one_is_not_ended_by_a_head_blow() -> void:
	await make_world(73)
	var a: CombatActor = await _struck(&"en_revived", hit_info(10.0, 0.0, Enums.BodyPart.TORSO))
	_rises(a, "laid down")
	blow(a, hit_info(60.0, 0.0, Enums.BodyPart.HEAD, Enums.MoveKind.HEAVY))
	await frames(3)
	_rises(a, "heavy to the head while down")


## A light sword cut of 27.6 (the third of the chain) rings no bone of its own: the death by it does, once. A heavy one already rang.
func test_the_players_blow_rings_bone_once() -> void:
	for index: int in [2, 3]:
		await make_world(74)
		player.combat.equip_slot(4)
		await frames(30)
		player.set_physics_process(false)
		player.combat.rig.interpolate_bones = false
		var ended: bool = false
		for drop: float in [0.0, 0.1, -0.1, 0.2, -0.2, 0.3]:
			var v: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -3.0), false)
			v.set_physics_process(false)
			v.health = 1.0
			await frames(3)
			var head: Vector3 = v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(&"Head")).origin
			player.global_position = Vector3(head.x, 0.05, head.z + 1.1)
			player.velocity = Vector3.ZERO
			player.set_look(0.0, -atan2(player.camera.global_position.y - (head.y - drop), 1.1))
			player.combat.cancel()
			_step(45)
			player.stamina.value = player.tuning.stamina_max
			player.stamina.winded_left = 0.0
			player.combat.cue_log.clear()
			player.request_state(PlayerFsm.Id.ATTACK)
			player.combat._start_move(index, Vector2.ZERO)
			var guard: int = 0
			while player.combat.is_busy() and guard < 300:
				_step(1)
				guard += 1
			ended = v.ended_by_head_blow
			if ended:
				assert_eq(player.combat.cue_log.count(&"hit_bone"), 1, "move %d: %s" % [index, str(player.combat.cue_log)])
				assert_true(v.is_dead())
				break
			v.global_position += Vector3(0.0, -50.0, 0.0)
			v.queue_free()
			await frames(2)
		assert_true(ended, "move %d reached the head" % index)


func _step(n: int) -> void:
	for i: int in range(n):
		player.feed(PlayerCommand.new())
		player._physics_process(DT)
