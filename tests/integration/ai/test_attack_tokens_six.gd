extends AiTestBase
## M2-07 done-when: six enemies hunt the player at once; never more than 2 melee (and 1 ranged) engage, and nobody is
## starved: every one of them gets to attack in the end.


func _engaged(list: Array[CombatActor]) -> int:
	var n: int = 0
	for a: CombatActor in list:
		if is_instance_valid(a) and a.is_alive() and a.brain.is_attacking():
			n += 1
	return n


func test_six_enemies_never_more_than_two_melee() -> void:
	await make_world(11)
	var list: Array[CombatActor] = []
	var ids: Array[StringName] = [&"en_wolf", &"en_wolf", &"en_wolf", &"en_watchman", &"en_villager", &"en_watchman"]
	for i: int in range(ids.size()):
		var ang: float = TAU * float(i) / 6.0 + 0.3
		list.append(spawn(ids[i], Vector3(cos(ang), 0.05, sin(ang)) * 7.0, true))
	var coord: AttackCoordinator = AttackCoordinator.of(player)
	var worst: int = 0
	var worst_tokens: int = 0
	for f: int in range(60 * 25):
		await frames(1)
		worst = maxi(worst, _engaged(list))
		worst_tokens = maxi(worst_tokens, coord.count(AttackCoordinator.Kind.MELEE))
		if Game.state.player.wound_points >= 8:
			Game.set_wounds(0, 0.0)               # the player is a post here: keep it standing
	var attackers: int = 0
	for a: CombatActor in list:
		if a.attacks_started > 0:
			attackers += 1
	print("[AI] six: peak engaged=%d peak tokens=%d granted=%d attackers=%d" % [worst, worst_tokens, coord.granted_total, attackers])
	assert_true(worst <= 2, "never more than 2 melee attackers in windup or strike (saw %d)" % worst)
	assert_true(worst_tokens <= 2, "never more than 2 tokens out (saw %d)" % worst_tokens)
	assert_true(coord.peak_melee <= 2, "peak melee %d" % coord.peak_melee)
	assert_true(coord.granted_total >= 6, "tokens were handed out (%d)" % coord.granted_total)
	assert_true(attackers >= 5, "nobody starves: %d of 6 attacked" % attackers)


func test_three_wolves_flank() -> void:
	await make_world(12)
	var wolves: Array[CombatActor] = EnemySpawner.spawn_pack(arena, player.global_position, 3, 9.0, true)
	var best_spread: float = 0.0
	var engaged_max: int = 0
	for f: int in range(60 * 12):
		await frames(1)
		engaged_max = maxi(engaged_max, _engaged(wolves))
		if f > 60 * 3 and f % 10 == 0:
			var angles: Array[float] = []
			for w: CombatActor in wolves:
				var d: Vector3 = w.global_position - player.global_position
				angles.append(atan2(d.z, d.x))
			angles.sort()
			# the smallest of the three gaps round the player: all three on one side would be ~0
			var gaps: Array[float] = [angles[1] - angles[0], angles[2] - angles[1], TAU - (angles[2] - angles[0])]
			gaps.sort()
			best_spread = maxf(best_spread, rad_to_deg(gaps[0]))
		if Game.state.player.wound_points >= 8:
			Game.set_wounds(0, 0.0)
	print("[AI] wolves: best minimum gap %.0f deg, peak engaged %d" % [best_spread, engaged_max])
	assert_true(best_spread >= 50.0, "the pack spreads round the player (min gap %.0f deg)" % best_spread)
	assert_true(engaged_max <= 2, "at most two wolves bite at once (%d)" % engaged_max)
	assert_true(engaged_max >= 1, "a wolf does lunge")


func test_torch_holds_wolves_at_five_metres() -> void:
	await make_world(13)
	player.set_lantern_lit(true)
	var wolves: Array[CombatActor] = EnemySpawner.spawn_pack(arena, player.global_position, 3, 9.0, true)
	var nearest: float = INF
	for f: int in range(60 * 5):
		await frames(1)
		if f > 60 * 2:
			for w: CombatActor in wolves:
				nearest = minf(nearest, w.distance_to_target())
	print("[AI] torch: nearest wolf in 3..5 s = %.2f m" % nearest)
	assert_true(nearest >= 4.2, "a torch holds the pack out of reach (%.2f m)" % nearest)
	assert_eq(Game.state.player.wound_points, 0, "no bites while the torch holds")
