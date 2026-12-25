extends AiTestBase
## P3-98 (human, 2026-12-24): holding attack draws the weapon back and charges it; the release strikes. Through the player's real input.

const ATTACK: Array[StringName] = [InputActions.ATTACK]
const NONE: Array[StringName] = []
## Weapon slots (0-based) of the arena: knife, pitchfork, club, handaxe, sword.
const SLOTS: Array[int] = [0, 1, 2, 3, 4]

var _post: TrainingPost
var _hits_at_release: int = 0


func _setup(slot: int, gap: float = 0.55) -> void:
	await make_world(3)
	_post = arena.get_node("Posts/Post3") as TrainingPost
	player.global_position = _post.global_position + Vector3(0.0, 0.05, 0.3 + gap)
	player.combat.equip_slot(slot)
	await frames(40)


func _press() -> void:
	player.stamina.value = player.tuning.stamina_max
	player.stamina.winded_left = 0.0
	player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
	await frames(1)


func _hold(n: int) -> void:
	player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, NONE))
	await frames(n)


func _release() -> void:
	_hits_at_release = _post.hit_count if is_instance_valid(_post) else 0
	player.feed(PlayerCommand.new())
	await frames(1)


func _until_hit(max_frames: int = 90) -> bool:
	return await wait_for(func() -> bool: return _post.hit_count > _hits_at_release, max_frames) >= 0


func _move(move: int) -> MoveDef:
	return player.combat.move_of(player.combat.weapon, move)


## The blow the post took against the weapon's numbers, the profile and the body part applied.
func _assert_blow(damage: float, stagger: float, how: String) -> void:
	var info: HitInfo = _post.last_info
	var profile: MeleeProfile = player.combat.profile
	assert_almost(info.damage, damage * profile.zone_mult(info.part), 0.001, "%s: damage" % how)
	assert_almost(info.stagger, stagger * profile.stagger_mult, 0.001, "%s: stagger" % how)


func test_a_click_is_the_light_blow_at_the_end_of_its_windup() -> void:
	for slot: int in SLOTS:
		await _setup(slot)
		var light: MoveDef = _move(0)
		for held_ticks: int in [0, 7]:               # a click, and one held just under the threshold
			await _press()
			if held_ticks > 0:
				await _hold(held_ticks)
			player.feed(PlayerCommand.new())
			var at: int = await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.ACTIVE, 40)
			var ticks: int = at + held_ticks
			assert_eq(player.combat.move.id, light.id)
			assert_true(ticks <= maxi(ceili(light.windup_s / DT) + 1, held_ticks + 1), "%s held %d: active after %d ticks, windup %.2f s" % [light.id, held_ticks, ticks, light.windup_s])
			await frames(90)


func test_held_never_strikes_and_the_release_does_at_full() -> void:
	for slot: int in SLOTS:
		await _setup(slot)
		var heavy: MoveDef = _move(3)
		await _press()
		await _hold(40)
		assert_eq(player.combat.phase, PlayerCombat.Phase.CHARGE, String(heavy.id))
		var stamina: float = player.stamina.value
		await _hold(140)
		assert_eq(player.combat.phase, PlayerCombat.Phase.CHARGE, "%s: still drawn back after 3 s" % heavy.id)
		assert_eq(_post.hit_count, 0, "%s: no blow while held" % heavy.id)
		assert_almost(player.combat.charge, 1.0, 0.0001)
		assert_almost(player.stamina.value, stamina, 0.001, "%s: no stamina back while held" % heavy.id)
		await _release()
		assert_eq(player.combat.phase, PlayerCombat.Phase.ACTIVE, "%s: the release strikes" % heavy.id)
		assert_true(await _until_hit(), "%s: and lands" % heavy.id)
		var old: HitInfo = HitBuilder.build(player.combat.weapon, heavy, 1.0)     # what the heavy was before the charge
		assert_eq(_post.last_info.kind, Enums.MoveKind.HEAVY, String(heavy.id))
		assert_eq(_post.last_info.move_id, heavy.id)
		_assert_blow(old.damage, old.stagger, "%s full" % heavy.id)


func test_an_early_release_finishes_the_windup_and_hits_between_light_and_heavy() -> void:
	for slot: int in SLOTS:
		await _setup(slot)
		var light: HitInfo = HitBuilder.build(player.combat.weapon, _move(0), 1.0)
		var heavy: HitInfo = HitBuilder.build(player.combat.weapon, _move(3), 1.0)
		for hold_ticks: int in [11, 20]:
			await _press()
			await _hold(hold_ticks)
			assert_eq(player.combat.move.id, heavy.move_id, "held %d ticks: the heavy is drawn" % hold_ticks)
			await _release()
			var charge: float = player.combat.charge
			assert_true(charge < 1.0, "%s: let go early, charge %.2f" % [heavy.move_id, charge])
			assert_true(await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.ACTIVE, 40) >= 0, "%s: strikes by itself" % heavy.move_id)
			assert_almost(player.combat.charge, charge, 0.0001, "frozen at the release")
			assert_true(await _until_hit(), String(heavy.move_id))
			assert_eq(_post.last_info.kind, Enums.MoveKind.LIGHT, "%s: not a heavy below full" % heavy.move_id)
			_assert_blow(lerpf(light.damage, heavy.damage, charge), lerpf(light.stagger, heavy.stagger, charge), "%s at %.2f" % [heavy.move_id, charge])
			await frames(120)


func test_block_and_dodge_drop_the_charge() -> void:
	await _setup(4)
	await _press()
	await _hold(40)
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK, InputActions.BLOCK] as Array[StringName], [InputActions.BLOCK] as Array[StringName]))
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.BLOCK, "block drops the charge")
	assert_false(player.combat.is_charging())
	await _release()
	await frames(90)
	assert_eq(_post.hit_count, 0, "no blow after a dropped charge")
	await _press()
	await _hold(40)
	player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, [InputActions.DODGE] as Array[StringName]))
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.DODGE, "dodge drops the charge")
	assert_false(player.combat.is_charging())
	await _release()
	await frames(90)
	assert_eq(_post.hit_count, 0)


func test_the_charge_is_dropped_by_a_stagger() -> void:
	await _setup(4)
	await _press()
	await _hold(40)
	player.request_state(PlayerFsm.Id.STAGGER)
	await frames(2)
	assert_false(player.combat.is_charging())
	assert_eq(player.combat.phase, PlayerCombat.Phase.NONE)


func test_a_press_in_the_chain_can_be_charged() -> void:
	await _setup(4)
	await _press()
	await _release()
	assert_true(await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.RECOVER, 90) >= 0)
	player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
	await frames(1)
	await _hold(1)
	assert_true(await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.CHARGE, 120) >= 0, "the second of the chain charges")
	assert_eq(player.combat.move.id, &"mv_sword_heavy")
	await _hold(20)
	await _release()
	assert_true(await _until_hit())
	assert_eq(_post.last_info.kind, Enums.MoveKind.HEAVY)


## A riposte from the guard, the block button still down: the charge holds (only a new press of block drops it).
func test_a_riposte_can_be_charged_with_the_guard_still_held() -> void:
	await _setup(4)
	var block: Array[StringName] = [InputActions.BLOCK]
	var both: Array[StringName] = [InputActions.BLOCK, InputActions.ATTACK]
	player.feed(PlayerCommand.make(Vector2.ZERO, block, block))
	await frames(3)
	var info: HitInfo = hit_info(0.0, 0.0, Enums.BodyPart.TORSO)
	info.attacker_id = &"test"
	info.severity = 1
	info.point = player.camera.global_position - player.global_transform.basis.z * 0.7
	player.apply_hit(info, CombatRules.resolve(info, player.defender_state(), player.combat.rules))
	assert_true(player.combat.riposte_left > 0.0, "parried")
	player.feed(PlayerCommand.make(Vector2.ZERO, both, ATTACK))
	await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO, both, NONE))
	await frames(60)
	assert_eq(player.combat.phase, PlayerCombat.Phase.CHARGE)
	player.feed(PlayerCommand.make(Vector2.ZERO, block, NONE))     # attack let go, block kept
	_hits_at_release = _post.hit_count
	await frames(1)
	assert_true(await _until_hit())
	assert_eq(_post.last_info.kind, Enums.MoveKind.RIPOSTE)
	_assert_blow(player.combat.weapon.damage_heavy, _move(3).stagger, "full riposte")


func _aim(v: CombatActor, bone: String) -> void:
	var at: Vector3 = v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(bone)).origin
	var to: Vector3 = at - player.camera.global_position
	player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


## A Revived nearly dead, the view on its head, the club held `hold_ticks` and let go.
func _club_on_revived(hold_ticks: int) -> CombatActor:
	await make_world(83)
	player.combat.equip_slot(2)
	await frames(30)
	var v: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -1.1), false)
	v.health = 5.0
	await frames(20)
	v.set_physics_process(false)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	await frames(5)
	_aim(v, "Head")
	await _press()
	await _hold(hold_ticks)
	await _release()
	await frames(90)
	v.set_physics_process(true)
	return v


func test_only_a_charged_club_ends_a_revived() -> void:
	var full: CombatActor = await _club_on_revived(45)
	assert_true(full.ended_by_head_blow, "full charge to the head")
	assert_eq(full.body, CombatActor.Body.DEAD)
	var weak: CombatActor = await _club_on_revived(11)
	assert_false(weak.ended_by_head_blow, "barely charged: under 27 and no heavy")
	assert_eq(weak.body, CombatActor.Body.DOWNED, "it fell and will rise")
