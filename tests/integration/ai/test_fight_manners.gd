extends AiTestBase
## game-design.md 8.6 and 8.9: bodies of one kind fight in different manners, the ones that wait encircle the player on the move, and the
## difficulty sets the tokens, the gap between blows and the stamina.


const RING_SEEDS: Array[int] = [32, 7, 58, 91]
const RING_S: int = 13


func after_each() -> void:
	Settings.difficulty = Difficulty.Level.MEDIUM
	super.after_each()


func _ring_of(n: int, id: StringName, radius: float) -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for i: int in range(n):
		var ang: float = -0.5 + 0.25 * float(i)           # all on one side at first: the ring has to spread them
		out.append(spawn(id, Vector3(sin(ang), 0.05, -cos(ang)) * radius, true))
	return out


func _calm() -> void:
	if Game.state.player.wound_points >= 3:
		Game.set_wounds(0, 0.0)                           # the player is a post here


## `a` fights in the manner `file`, with the chance named `chance` made certain.
func _give(a: CombatActor, file: String, chance: StringName = &"") -> FightManner:
	var m: FightManner = (load("res://content/actors/manners/%s.tres" % file) as FightManner).duplicate() as FightManner
	if chance != &"":
		m.set(chance, 10.0)
	a.manner = m
	a.brain.manner = m
	return m


func test_bodies_of_one_kind_are_dealt_different_manners() -> void:
	await make_world(31)
	var ids: Dictionary[StringName, bool] = {}
	for a: CombatActor in _ring_of(5, &"en_brigand", 8.0):
		assert_not_null(a.manner, "a brigand has a manner")
		ids[a.manner.id] = true
	assert_eq(ids.size(), 5, "five brigands, five manners: %s" % str(ids.keys()))


## The mean over several fights, so that one lucky or unlucky seed does not decide it.
func test_waiting_bodies_encircle_the_player_and_keep_moving() -> void:
	var moving: int = 0
	var waiting: int = 0
	var gaps: float = 0.0
	var samples: int = 0
	var in_step: int = 0
	var pairs: int = 0
	for seed_value: int in RING_SEEDS:
		await make_world(seed_value)
		var list: Array[CombatActor] = _ring_of(5, &"en_brigand", 5.0)
		var gap_sum: float = 0.0
		var count: int = 0
		for f: int in range(60 * RING_S):
			await frames(1)
			_calm()
			var ways: Array[float] = []
			for a: CombatActor in list:
				if a.brain.state == Brain.S.CIRCLE:
					waiting += 1
					if a.horizontal_speed() > 0.25:
						moving += 1
						var rel: Vector3 = a.global_position - player.global_position
						ways.append(signf(rel.z * a.velocity.x - rel.x * a.velocity.z))
			if ways.size() >= 3:                            # are they all going the same way round?
				pairs += 1
				in_step += 1 if ways.count(1.0) == ways.size() or ways.count(-1.0) == ways.size() else 0
			if f >= 60 * 6 and f % 30 == 0:
				var angles: Array[float] = []
				for a: CombatActor in list:
					var d: Vector3 = a.global_position - player.global_position
					angles.append(fposmod(atan2(d.x, d.z), TAU))
				angles.sort()
				var gap: float = TAU - (angles[-1] - angles[0])
				for i: int in range(1, angles.size()):
					gap = maxf(gap, angles[i] - angles[i - 1])
				gap_sum += rad_to_deg(gap)
				count += 1
		print("[AI] ring seed %d: mean largest gap %.0f deg" % [seed_value, gap_sum / count])
		gaps += gap_sum
		samples += count
	var mean: float = gaps / samples
	print("[AI] ring: mean largest gap %.0f deg, moving %.0f%% of the waiting time, all one way %.0f%% of it" % [mean, 100.0 * moving / maxi(waiting, 1), 100.0 * in_step / maxi(pairs, 1)])
	assert_true(mean < 130.0, "they come round the player (mean largest gap %.0f deg)" % mean)
	assert_true(moving > waiting * 0.8, "and do not stand in a row (%d of %d waiting ticks moving)" % [moving, waiting])
	assert_true(in_step < pairs * 0.5, "nor all orbit one way (%d of %d ticks)" % [in_step, pairs])


func test_a_feint_is_broken_off_and_does_not_strike() -> void:
	await make_world(33)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -2.5), true)
	_give(a, "feinter", &"feint_chance")
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.FEINT, 60 * 12) >= 0, "it feints")
	assert_eq(a.attacks_landed, 0, "the broken-off blow lands nothing")
	assert_false(a.brain.history.has(Brain.S.ACTIVE), "and has no hit window")
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.ACTIVE, 60 * 6) >= 0, "then the real one comes")


func test_a_stalker_steps_back_after_its_blow_facing_the_player() -> void:
	await make_world(34)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -2.5), true)
	_give(a, "stalker", &"leave_chance")
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.RETREAT, 60 * 15) >= 0, "it leaves after the blow")
	var from: float = a.distance_to_target()
	var worst: float = 0.0
	while a.brain.state == Brain.S.RETREAT:
		await frames(1)
		worst = maxf(worst, a.facing_error_deg(player.global_position))
	assert_true(a.distance_to_target() > from + 0.6, "out of reach (%.2f to %.2f m)" % [from, a.distance_to_target()])
	assert_true(worst < 40.0, "never turning its back (%.0f deg)" % worst)


func test_a_rusher_is_braked_to_a_stand_where_a_blow_is_begun() -> void:
	await make_world(40)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -5.0), true)
	_give(a, "rusher", &"rush_chance")
	var nearest: float = INF
	var reach: float = INF
	for f: int in range(60 * 8):
		await frames(1)
		_calm()
		if a.brain.rushes > 0 and a.brain.attack != null and a.brain.state in [Brain.S.WINDUP, Brain.S.ACTIVE]:
			nearest = minf(nearest, a.distance_to_target())
			reach = a.engage_range_m(a.brain.attack)
		if a.brain.rushes > 0 and a.brain.state == Brain.S.RECOVER:
			break
	assert_true(a.brain.rushes > 0, "it rushes")
	assert_true(nearest >= reach - 0.15, "and pulls up at %.2f m (a blow is begun at %.2f m)" % [nearest, reach])


func test_a_duellist_strikes_while_the_player_recovers_from_a_swing() -> void:
	await make_world(35)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -2.7), true)
	_give(a, "duellist", &"punish_chance")
	a.manner.eagerness = 0.0                                   # nothing but the answer to a swing
	await frames(90)
	player.combat.equip_slot(4)
	await frames(30)
	var during: bool = false
	for i: int in range(60 * 6):
		var press: Array[StringName] = []
		if i % 90 == 0:
			press.append(InputActions.ATTACK)
		player.feed(PlayerCommand.make(Vector2.ZERO, press, press))
		await frames(1)
		_calm()
		if a.brain.state == Brain.S.WINDUP and a.brain.punishes > 0:
			during = player.combat.phase == PlayerCombat.Phase.RECOVER
			break
	assert_true(a.brain.punishes > 0, "it answers")
	assert_true(during, "its windup begins inside the player's recovery")


func test_the_blows_of_two_enemies_keep_their_gap_and_the_tokens_their_limit() -> void:
	for level: int in [Difficulty.Level.MEDIUM, Difficulty.Level.HARD]:
		Settings.difficulty = level
		await make_world(36)
		var list: Array[CombatActor] = _ring_of(6, &"en_brigand", 5.0)
		var coord: AttackCoordinator = AttackCoordinator.of(player)
		var was: Array[int] = [0, 0, 0, 0, 0, 0]
		var last_tick: int = -1000
		var last_who: int = -1
		var closest: int = 1000
		var most: int = 0
		var outside: int = 0
		var blows: int = 0
		for f: int in range(60 * 30):
			await frames(1)
			_calm()
			most = maxi(most, coord.count(AttackCoordinator.Kind.MELEE))
			for i: int in range(list.size()):
				var a: CombatActor = list[i]
				if a.brain.state == Brain.S.ACTIVE and was[i] != Brain.S.ACTIVE:
					if last_who != i:
						closest = mini(closest, f - last_tick)
					last_tick = f
					last_who = i
					blows += 1
					var to: Vector3 = a.global_position - player.global_position
					outside += 1 if (-player.global_transform.basis.z).angle_to(Vector3(to.x, 0.0, to.z)) > deg_to_rad(45.0) else 0
				was[i] = a.brain.state
		var gap_s: float = Difficulty.now().blow_gap_s
		print("[AI] level %d: %d blows, %d from outside the front quarter, closest two %.2f s (gap %.2f), most tokens %d" % [level, blows, outside, closest * DT, gap_s, most])
		assert_true(closest * DT >= gap_s - DT, "level %d: two blows %.2f s apart" % [level, closest * DT])
		assert_true(most <= Difficulty.now().melee_tokens, "level %d: %d tokens" % [level, most])
		assert_eq(most, Difficulty.now().melee_tokens, "and all of them are used")
		assert_true(outside > 0, "some blows come from the side or behind")


func test_easy_takes_half_the_stamina_for_the_same_act() -> void:
	await make_world(37)
	player.stamina.value = 100.0
	player.spend_stamina(20.0)
	assert_almost(player.stamina.value, 80.0, 0.001)
	Settings.difficulty = Difficulty.Level.EASY
	player.stamina.value = 100.0
	player.spend_stamina(20.0)
	assert_almost(player.stamina.value, 90.0, 0.001)


func test_hard_makes_men_tougher_and_their_windups_stay_readable() -> void:
	Settings.difficulty = Difficulty.Level.HARD
	await make_world(38)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -2.0), true)
	assert_almost(a.health, a.actor_def.health * 1.2, 0.001)
	var fodder: CombatActor = spawn(&"en_struck", Vector3(2.0, 0.05, -5.0))
	assert_almost(fodder.health, fodder.actor_def.health, 0.001, "not the fodder")
	assert_true(await wait_for(func() -> bool: return a.brain.state == Brain.S.WINDUP, 60 * 10) >= 0)
	assert_true(a.brain.plan.windup >= 0.5 - 0.001, "windup %.2f" % a.brain.plan.windup)


func test_the_side_and_back_steps_are_chosen_by_the_way_it_moves() -> void:
	assert_eq(CombatActor.gait_for(0.0, &""), &"")
	assert_eq(CombatActor.gait_for(50.0, &""), &"", "not yet")
	assert_eq(CombatActor.gait_for(60.0, &""), &"strafe_r")
	assert_eq(CombatActor.gait_for(50.0, &"strafe_r"), &"strafe_r", "held, so that it does not flicker")
	assert_eq(CombatActor.gait_for(40.0, &"strafe_r"), &"")
	assert_eq(CombatActor.gait_for(-90.0, &""), &"strafe_l", "its own left")
	assert_eq(CombatActor.gait_for(170.0, &""), &"walk_back")
	assert_eq(CombatActor.gait_for(-130.0, &"walk_back"), &"walk_back")
	await make_world(39)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -8.0))
	var fake: ArchetypeDef = a.archetype.duplicate() as ArchetypeDef
	fake.clips = a.archetype.clips.duplicate()
	fake.clips[&"strafe_l"] = &"Brigand_Parry"
	fake.gait_speeds = {&"strafe_l": 1.0}
	a.archetype = fake
	a.rotation.y = 0.0
	a.velocity = Vector3(-1.2, 0.0, 0.0)                        # to its own left
	a.play_locomotion()
	assert_eq(a.animator.current, &"Brigand_Parry", "the side step")
	a.velocity = Vector3(1.2, 0.0, 0.0)
	a.play_locomotion()
	assert_eq(a.animator.current, a.clip_of(&"walk"), "no clip for the right step: the walk, as before")


func test_from_beyond_every_reach_each_blow_is_picked_and_not_only_the_longest() -> void:
	await make_world(41)
	for id: StringName in [&"en_villager", &"en_brigand"] as Array[StringName]:
		var a: CombatActor = spawn(id, Vector3(0.0, 0.0, -6.0))
		await frames(3)
		var seen: Dictionary[StringName, int] = {}
		for i: int in range(200):
			var blow: StringName = a.brain._choose_attack(3.0).id
			seen[blow] = seen.get(blow, 0) + 1
		assert_eq(seen.size(), a.archetype.attacks.size(), "%s picks among all its blows: %s" % [id, str(seen)])
		for blow: StringName in seen:
			assert_true(seen[blow] <= 110, "%s: no blow is over half of them: %s" % [id, str(seen)])


func test_a_waiting_body_keeps_its_ring_while_nobody_joins_or_leaves() -> void:
	await make_world(91)
	var bodies: Array[CombatActor] = []
	for i: int in range(6):
		var a: CombatActor = spawn(&"en_brigand", Vector3(-5.0 + 2.0 * float(i), 0.05, -12.0))
		a.staged = true
		bodies.append(a)
	var ring: FightRing = FightRing.of(player)
	var was: Array[bool] = []
	var changes: int = 0
	for f: int in range(600):
		for i: int in range(6):                      # they shift about their bearings; the first one crosses bearing 0
			ring.seat(bodies[i], fposmod(0.05 + TAU * float(i) / 6.0 + 0.2 * sin(float(f) * 0.05 + float(i)), TAU))
		for i: int in range(6):
			var wide: bool = ring.wide_m(bodies[i]) > 0.0
			if f == 0:
				was.append(wide)
			elif was[i] != wide:
				was[i] = wide
				changes += 1
		await frames(1)
	print("[AI] ring: %d wide of %d, %d changes in 10 s" % [was.count(true), ring.seated(), changes])
	assert_eq(changes, 0, "nobody hops between the rings")
	assert_eq(was.count(true), 2, "a third waits farther out")


func test_a_body_whose_way_round_is_shut_waits_where_it_got_to() -> void:
	await make_world(92)
	for side: float in [1.0, -1.0]:                   # a wall out to each side of the player: no way round behind him
		var wall: StaticBody3D = StaticBody3D.new()
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(8.0, 3.0, 0.3)
		shape.shape = box
		wall.add_child(shape)
		wall.collision_layer = Layers.WORLD
		root.add_child(wall)
		wall.global_position = Vector3(side * 4.7, 1.5, -0.8)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -2.6), true)
	var stalker: FightManner = FightManner.new()
	stalker.flank_deg = 145.0                          # its place is behind the player
	a.manner = stalker
	a.brain.manner = stalker
	var arch: ArchetypeDef = a.archetype.duplicate() as ArchetypeDef
	arch.guard_range_m = 6.0
	a.archetype = arch
	a.brain.arch = arch
	var hurried: int = 0
	var longest: int = 0
	var guarded: bool = false
	for f: int in range(60 * 10):
		a.brain.cooldown_s = 10.0                      # it asks for no token: it only waits
		await frames(1)
		var hurry: bool = a.brain.state == Brain.S.CIRCLE and a.brain._hurrying
		hurried = hurried + 1 if hurry else 0
		longest = maxi(longest, hurried)
		guarded = guarded or a.brain.state == Brain.S.BLOCK
	print("[AI] shut in: longest burst %.2f s, guard raised %s, ends at %s" % [float(longest) / 60.0, guarded, a.global_position])
	assert_true(longest > 30, "it tried (%d frames)" % longest)
	assert_true(longest <= 60 * 4, "and gave up (%.2f s)" % (float(longest) / 60.0))
	assert_true(guarded, "and raises its guard again")
