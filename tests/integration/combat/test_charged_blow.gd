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
			# a press held past a few ticks strikes CombatFeel.light_ease_s after the release, while the drawn weapon eases into the swing
			var eased: int = held_ticks + 1 + ceili(player.combat.feel.light_ease_s / DT - 0.001)
			assert_true(ticks <= maxi(ceili(light.windup_s / DT) + 1, eased if held_ticks > 0 else 1), "%s held %d: active after %d ticks, windup %.2f s" % [light.id, held_ticks, ticks, light.windup_s])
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
		# the next tick, or (the pitchfork) as soon as it is driven from its held pose onto the swing
		var drive_ticks: int = ceili(player.combat.profile.charge_drive_s / DT - 0.001)
		assert_true(await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.ACTIVE, drive_ticks + 1) >= 0, "%s: the release strikes" % heavy.id)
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


## Swing cues in the log.
func _swings() -> Array[StringName]:
	var out: Array[StringName] = []
	for cue: StringName in player.combat.cue_log:
		if String(cue).begins_with("swing"):
			out.append(cue)
	return out


## How far apart two drawn poses are: metres, the turn counted at a quarter metre to the radian.
func _apart(a: Transform3D, b: Transform3D) -> float:
	return a.origin.distance_to(b.origin) + 0.25 * a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())


func test_no_swing_is_heard_while_held_and_the_release_sounds_the_heavy() -> void:
	for slot: int in SLOTS:
		await _setup(slot)
		player.combat.cue_log.clear()
		await _press()
		await _hold(60)
		assert_eq(_swings().size(), 0, "%s: held, %s" % [player.combat.move.id, str(_swings())])
		await _release()
		assert_eq(_swings(), [CombatCues.swing(player.combat.weapon, true)] as Array[StringName], "%s: at the release" % player.combat.move.id)
		await frames(120)
		player.combat.cue_log.clear()
		await _press()
		await _release()
		await frames(2)
		assert_eq(_swings(), [CombatCues.swing(player.combat.weapon, false)] as Array[StringName], "%s: a click" % player.combat.move.id)
		await frames(90)


## From the guard straight to the cocked pose: each tick the drawn weapon is nearer to it, or (the authored draw-back settling) barely further.
func test_the_drawn_weapon_goes_to_the_cocked_pose_without_coming_back() -> void:
	for slot: int in SLOTS:
		await _setup(slot)
		player.combat.rig.layers_on = false
		await frames(10)
		var drawn: Array[Transform3D] = [player.combat.rig.final_pose]
		await _press()
		for i: int in range(28):                     # up to just short of the full charge (no tremble to speak of, no tug)
			await _hold(1)
			drawn.append(player.combat.rig.final_pose)
		assert_eq(player.combat.phase, PlayerCombat.Phase.CHARGE)
		var cocked: Transform3D = drawn[-1]
		var nearest: float = _apart(drawn[0], cocked)
		var worst: float = 0.0
		for tf: Transform3D in drawn:
			var d: float = _apart(tf, cocked)
			worst = maxf(worst, d - nearest)
			nearest = minf(nearest, d)
		print("[DRAW] %s: guard to cocked %.3f, worst way back %.3f" % [player.combat.move.id, _apart(drawn[0], cocked), worst])
		assert_true(worst < 0.06, "%s: came back %.3f" % [player.combat.move.id, worst])
		player.combat.rig.layers_on = true
		await _release()
		await frames(120)


func test_a_click_of_a_few_ticks_is_a_light_blow_in_time() -> void:
	for slot: int in SLOTS:
		await _setup(slot)
		var light: MoveDef = _move(0)
		for held_ticks: int in [1, 4, 7]:
			await _press()
			if held_ticks > 1:
				await _hold(held_ticks - 1)
			player.feed(PlayerCommand.new())
			var at: int = await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.ACTIVE, 40)
			assert_true(at >= 0)
			var ticks: int = held_ticks - 1 + at          # ticks after the press
			assert_eq(player.combat.move.id, light.id)
			assert_true(float(ticks) * DT <= 0.25, "%s held %d: active after %.3f s" % [light.id, held_ticks, float(ticks) * DT])
			var windup_ticks: int = ceili(light.windup_s / DT - 0.001)
			if held_ticks <= 3:
				assert_true(ticks <= windup_ticks + 1, "%s held %d: active after %d ticks, windup %d" % [light.id, held_ticks, ticks, windup_ticks])
			await frames(90)


## A press that cannot be served, kept down, draws back as soon as the player is free; let go before that, it is forgotten.
func test_a_press_held_while_busy_charges_when_free() -> void:
	await _setup(4)
	# during the third blow of a chain
	for k: int in range(3):
		await _press()
		await _release()
		assert_true(await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.RECOVER and player.combat.chain_index == k, 90) >= 0)
		if k < 2:
			await frames(6)
	await _press()
	assert_true(await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.NONE, 90) >= 0)
	await _hold(40)
	assert_eq(player.combat.phase, PlayerCombat.Phase.CHARGE, "after the third blow")
	await _release()
	await frames(120)
	# during a dodge
	player.feed(PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [InputActions.DODGE] as Array[StringName]))
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.DODGE)
	await _press()
	await _hold(60)
	assert_eq(player.combat.phase, PlayerCombat.Phase.CHARGE, "after a dodge")
	await _release()
	await frames(120)
	# during a stagger
	player.wounds.stagger_left = 0.6
	player.request_state(PlayerFsm.Id.STAGGER)
	await frames(2)
	await _press()
	await _hold(90)
	assert_eq(player.combat.phase, PlayerCombat.Phase.CHARGE, "after a stagger")
	await _release()
	await frames(120)
	# a click during a stagger is not kept
	player.wounds.stagger_left = 0.6
	player.request_state(PlayerFsm.Id.STAGGER)
	await frames(2)
	await _press()
	await _release()
	await frames(90)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
