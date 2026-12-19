extends AiTestBase
## M2-Q: the code-review findings on the M2 combat code, one test per finding. Each of them failed before its fix.

const BLOCK_HELD: Array[StringName] = [InputActions.BLOCK]

var _deaths: Array[Array] = []


func _on_died(who: StringName, killer: StringName, witnesses: int) -> void:
	_deaths.append([who, killer, witnesses])


func _guard_up(frames_held: int) -> void:
	player.feed(PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	await frames(frames_held)


func _swing_at_player(a: CombatActor) -> HitResult:
	return a.strike(a.archetype.attacks[0])


# 1. the guard does not cover the back -------------------------------------------------------------------------

func test_player_is_behind_by_the_view() -> void:
	await make_world()
	assert_true(player.is_behind(player.global_position + Vector3(0.0, 0.0, 2.0)), "south of a player who faces north")
	assert_false(player.is_behind(player.global_position + Vector3(0.0, 0.0, -2.0)), "in front")
	assert_false(player.is_behind(player.global_position + Vector3(2.0, 0.0, 0.0)), "square to the side is not behind")
	player.set_look(PI, 0.0)
	assert_true(player.is_behind(player.global_position + Vector3(0.0, 0.0, -2.0)), "after a half turn it is the other way")


func test_a_real_blow_from_behind_ignores_the_guard() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, 1.0))
	await frames(2)
	await _guard_up(40)
	assert_eq(player.state_id, PlayerFsm.Id.BLOCK, "guard up")
	var r: HitResult = _swing_at_player(a)
	assert_not_null(r, "the blow reached")
	if r != null:
		assert_eq(r.outcome, Enums.HitOutcome.HIT, "from behind: no block, no parry")
	var b: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -1.0))
	await frames(2)
	var f: HitResult = _swing_at_player(b)
	assert_not_null(f)
	if f != null:
		assert_true(f.outcome == Enums.HitOutcome.BLOCKED or f.outcome == Enums.HitOutcome.PARRIED, "from the front the guard works")


# 2 and 11. a parry costs the attacker, an enemy parry costs the player -------------------------------------------

func test_a_parried_blow_staggers_the_attacker() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -1.0))
	await frames(2)
	player.feed(PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	await frames(2)
	var r: HitResult = _swing_at_player(a)
	assert_not_null(r)
	if r != null:
		assert_eq(r.outcome, Enums.HitOutcome.PARRIED, "block pressed 3 frames ago is inside the window")
		assert_true(a.is_staggered(), "the parried attacker is staggered")
		assert_almost(a.body_left_s, 1.2, 0.05, "for the parry's 1.2 s")


func test_a_parry_by_an_enemy_staggers_the_player() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -1.0))
	await frames(2)
	a.blocking = true
	a.block_age_s = 0.05
	var r: HitResult = blow(a, hit_info(20.0, 20.0, Enums.BodyPart.TORSO))
	assert_eq(r.outcome, Enums.HitOutcome.PARRIED, "the enemy parries the player's blow")
	assert_eq(player.state_id, PlayerFsm.Id.STAGGER, "and the player pays for it")
	assert_almost(player.wounds.stagger_left, 1.2, 0.05)


func test_the_player_blow_that_is_blocked_or_parried_is_not_a_flesh_hit() -> void:
	await make_world()
	player.combat.equip_slot(4)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -1.1))
	await frames(30)
	a.blocking = true
	a.block_age_s = 0.05                       # parry
	player.combat.cue_log.clear()
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO))
	for i: int in range(40):
		a.blocking = true
		a.block_age_s = 0.05
		await frames(1)
	assert_true(a.hits_taken > 0, "the swing reached")
	assert_false(player.combat.cue_log.has(&"hit_flesh_blade"), "no flesh cue on a parry: %s" % str(player.combat.cue_log))
	assert_true(player.combat.cue_log.has(&"parry_ring"), "the ring is logged: %s" % str(player.combat.cue_log))


# 7. one owner per cue ------------------------------------------------------------------------------------------

func test_a_parry_rings_once_and_a_block_sounds_once() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -1.0))
	await frames(2)
	player.feed(PlayerCommand.make(Vector2.ZERO, BLOCK_HELD, BLOCK_HELD))
	await frames(1)
	player.feed(PlayerCommand.make(Vector2.ZERO, BLOCK_HELD))
	await frames(2)
	var before: int = Audio.combat.plays
	var r: HitResult = _swing_at_player(a)
	assert_eq(r.outcome, Enums.HitOutcome.PARRIED)
	assert_eq(Audio.combat.plays - before, 1, "one parry ring")
	await frames(60)
	a.body_left_s = 0.0
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.BLOCK, "still guarding, past the window")
	before = Audio.combat.plays
	r = _swing_at_player(a)
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED)
	assert_eq(Audio.combat.plays - before, 1, "one block")


# 3 and 4. fire -----------------------------------------------------------------------------------------------

func test_fire_burns_twelve_a_second_once_per_body() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	var hp: float = a.health
	var fire: FireArea = FireArea.ignite(arena, a.global_position + Vector3(0.0, 0.0, 0.0))
	assert_not_null(fire)
	await frames(60)
	var lost: float = hp - a.health
	print("[REVIEW] fire: %.2f hp in 1 s" % lost)
	assert_true(lost > 8.0 and lost < 16.0, "12 per second, not once per zone and not 0.2 (lost %.2f)" % lost)


func test_death_by_fire_has_no_blow() -> void:
	await make_world()
	_deaths.clear()
	Bus.actor_died.connect(_on_died)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	a.apply_fire(1000.0, 1.0)
	await frames(2)
	Bus.actor_died.disconnect(_on_died)
	assert_true(a.is_dead())
	assert_eq(_deaths.size(), 1, "one death announced")
	if _deaths.size() == 1:
		assert_eq(_deaths[0][1], &"fire", "killed by fire")
	assert_false(Game.npc(a.actor_id).alive, "booked through Game.kill_npc")


# 10. kills go through Game.kill_npc ---------------------------------------------------------------------------

func test_a_kill_by_the_player_is_booked_by_game() -> void:
	await make_world()
	_deaths.clear()
	Bus.actor_died.connect(_on_died)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -3.0))
	await frames(3)
	assert_true(Game.npc(a.actor_id).alive)
	blow(a, hit_info(500.0, 10.0, Enums.BodyPart.TORSO))
	Bus.actor_died.disconnect(_on_died)
	assert_true(a.is_dead())
	assert_false(Game.npc(a.actor_id).alive, "Game.kill_npc ran")
	assert_true(Game.state.valley.dead_npcs.has(a.actor_id), "and wrote the valley's list")
	assert_eq(_deaths.size(), 1, "exactly one actor_died")
	if _deaths.size() == 1:
		assert_eq(_deaths[0][1], &"player", "the killer is the player (Soul books the murder from it)")


# 5. the token lease is renewed while the actor holds it ---------------------------------------------------------

func test_a_token_is_renewed_while_the_actor_approaches() -> void:
	await make_world()
	var coord: AttackCoordinator = AttackCoordinator.of(player)
	var start: Vector3 = Vector3(0.0, 0.05, -14.0)
	var a: CombatActor = spawn(&"en_watchman", start, true)
	var got: int = await wait_for(func() -> bool: return a.brain.has_token, 600)
	assert_true(got >= 0, "the watchman won a token")
	var other: Node = Node.new()
	var third: Node = Node.new()
	root.add_child(other)
	root.add_child(third)
	for i: int in range(60 * 9):                            # the player backs away: it never gets in reach
		a.global_position = start
		a.velocity = Vector3.ZERO
		coord.request(other, AttackCoordinator.Kind.MELEE)
		await frames(1)
	assert_true(a.brain.has_token, "still holds it after 9 s (the lease is 5 s)")
	assert_true(coord.holds(a), "the coordinator agrees")
	assert_false(coord.request(third, AttackCoordinator.Kind.MELEE), "a third attacker gets no token")


# 8. severed limbs --------------------------------------------------------------------------------------------

func _cut_actor() -> CombatActor:
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -4.0))
	var d: Dismemberment = Dismemberment.new()
	d.name = "Dismemberment"
	a.add_child(d)
	d.bind_auto()
	a.bind_dismemberment(d)
	return a


func _ire_cut() -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.is_ire = true
	h.tags = Enums.TAG_SLASH
	h.direction = Vector3.RIGHT
	return h


func _zone_live(a: CombatActor, bone: String) -> bool:
	for z: HitZone in a.zones:
		var at: BoneAttachment3D = z.get_parent() as BoneAttachment3D
		if at != null and String(at.bone_name) == bone:
			return z.collision_layer != 0
	return false


func test_a_severed_leg_drops_the_body_and_stays_slow() -> void:
	await make_world()
	var a: CombatActor = _cut_actor()
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	await frames(3)
	assert_true(d.is_bound(), "dismemberment bound to the villager body")
	assert_true(_zone_live(a, "thigh_l") and _zone_live(a, "calf_l"))
	assert_true(d.sever(DismemberRules.LEG_UP_L, _ire_cut(), 40.0))
	assert_eq(a.legs_lost, 1)
	assert_false(_zone_live(a, "thigh_l"), "the thigh zone is gone")
	assert_false(_zone_live(a, "calf_l"), "the calf went with it")
	assert_true(_zone_live(a, "thigh_r"), "the other leg is alive")
	assert_true(a.is_down(), "a lost leg puts it on the ground")
	await wait_for(func() -> bool: return a.body == CombatActor.Body.LIVE, 400)
	assert_true(a.slowed, "it gets up (or crawls) slowed, the leg damage wipe does not heal a severed leg")
	assert_true(d.sever(DismemberRules.LEG_UP_R, _ire_cut(), 40.0))
	assert_true(a.is_dead(), "both legs gone: it bleeds out")


func test_a_severed_weapon_arm_disarms() -> void:
	await make_world()
	var a: CombatActor = _cut_actor()
	var d: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	await frames(3)
	assert_false(a.disarmed)
	assert_true(d.sever(DismemberRules.ARM_UP_L, _ire_cut(), 40.0))
	assert_false(a.disarmed, "the left arm does not hold the weapon (hand_r)")
	assert_false(_zone_live(a, "upperarm_l"))
	assert_true(d.sever(DismemberRules.ARM_UP_R, _ire_cut(), 40.0))
	assert_true(a.disarmed, "the weapon arm is gone")
	assert_false(_zone_live(a, "lowerarm_r"))


# M2-Q (duel exit run): a body that falls out of the yard is put back; no push makes it faster than its cap ----------

func test_an_actor_below_the_world_is_put_back() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_wolf", Vector3(5.0, 0.05, -5.0))
	await frames(30)
	var home: Vector3 = a.global_position
	a.global_position = home + Vector3(0.0, -20.0, 0.0)
	await frames(3)
	assert_true(a.global_position.y > home.y - 1.0, "back on its feet (y %.2f)" % a.global_position.y)
	a.velocity = Vector3(500.0, 0.0, 0.0)
	await frames(2)
	assert_true(a.horizontal_speed() <= a.archetype.max_speed_mps + 0.01, "speed capped (%.1f)" % a.horizontal_speed())


func test_strike_reach_is_what_the_blade_touches() -> void:
	await make_world()
	var reaches: Array[float] = []
	for slot: int in range(5):
		player.combat.equip_slot(slot)
		await frames(3)
		var r: float = player.combat.strike_reach()
		assert_true(r > 0.3, "slot %d has a reach (%.2f)" % [slot, r])
		reaches.append(r)
	assert_true(reaches[0] < reaches[1], "the pitchfork out-reaches the knife")
	assert_true(reaches[4] < player.combat.weapon.reach + 0.01, "no weapon strikes further than its table reach")
