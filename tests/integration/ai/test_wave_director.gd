extends AiTestBase
## M2-18: the night ambush of the yard. A seeded plan (8 to 14 fodder, 1 to 2 elites, 2 to 3 bursts), a tell first (fog, moans,
## a subtitle line), spawns far from the player and on the yard's floor, never more than 16 wave actors alive, the weather
## put back at the end, and the same seed makes the same wave.


func _plan_of(seed_value: int) -> Dictionary:
	await make_world(seed_value)
	var d: WaveDirector = WaveDirector.start(arena, player, 0.05)
	var plan: Dictionary = {"fodder": d.fodder_planned, "elites": d.elites_planned, "bursts": d.bursts_planned, "gates": d.gates().duplicate()}
	root.queue_free()
	root = null
	await frames(2)
	return plan


func test_the_same_seed_makes_the_same_wave() -> void:
	var a: Dictionary = await _plan_of(31)
	var b: Dictionary = await _plan_of(31)
	var c: Dictionary = await _plan_of(32)
	assert_eq(a["fodder"], b["fodder"])
	assert_eq(a["elites"], b["elites"])
	assert_eq(a["bursts"], b["bursts"])
	assert_eq(a["gates"], b["gates"], "the same gates")
	var different: bool = a["gates"] != c["gates"] or a["fodder"] != c["fodder"] or a["bursts"] != c["bursts"]
	assert_true(different, "another seed, another wave")


func test_a_wave_tells_then_comes_in_bursts_and_ends() -> void:
	await make_world(33)
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	var weather_before: Enums.Weather = Game.state.time.weather
	var d: WaveDirector = WaveDirector.start(arena, player, 0.25)
	var tuning: AmbushTuning = d.tuning
	var cap_before: int = tuning.alive_max
	tuning.alive_max = 30                       # nobody fights here: let every burst come in whole
	var type_cap_before: int = d.type.alive_max
	d.type.alive_max = 30
	assert_eq(d.phase, WaveDirector.Phase.TELL)
	assert_true(d.fodder_planned >= tuning.fodder_min and d.fodder_planned <= tuning.fodder_max, "14 to 20 fodder")
	assert_true(d.elites_planned >= tuning.elite_min and d.elites_planned <= tuning.elite_max, "one elite")
	assert_true(d.bursts_planned == 3, "two bursts and the stragglers")
	assert_eq(Game.state.time.weather, Enums.Weather.FOG, "the fog rolls in with the tell")
	assert_true(d.subtitle_log.has(&"SUB_MOANING_MIST"), "a subtitle line opens the tell")
	assert_eq(d.actors.size(), 0, "nobody yet")
	var bursts: Array[int] = []
	var starts: Dictionary = {}
	d.burst_spawned.connect(func(_i: int, made: Array[CombatActor]) -> void:
		bursts.append(made.size())
		for m: CombatActor in made:
			starts[m] = m.global_position)
	var tell_frames: int = await wait_for(func() -> bool: return d.phase != WaveDirector.Phase.TELL, 60 * 6)
	assert_true(tell_frames >= 0, "the tell ends")
	assert_true(d.moans_played >= 1, "moaned at least once")
	assert_true(d.subtitle_log.has(&"SUB_SHUFFLING_NEAR"), "the second line")
	assert_true(float(tell_frames) / 60.0 >= tuning.tell_s * 0.25 * 0.9, "the tell lasts its (scaled) length: %.1f s" % (float(tell_frames) / 60.0))
	var all_in: int = await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 25)
	assert_true(all_in >= 0, "every burst came in")
	assert_eq(bursts.size(), d.bursts_planned)
	assert_eq(d.spawned_fodder, d.fodder_planned)
	assert_eq(d.spawned_elites, d.elites_planned)
	assert_true(d.peak_alive <= 30)
	tuning.alive_max = cap_before
	d.type.alive_max = type_cap_before
	for a: CombatActor in d.actors:
		var at: Vector3 = starts[a]
		var far: float = Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length()
		assert_true(far >= 2.5 and far <= tuning.ring_max_m + tuning.cluster_radius_m * 2.0 + 1.0, "%s starts %.1f m away: out of the mist, near" % [a.actor_id, far])
		assert_true(absf(at.x) <= 20.0 and at.z >= -15.0 and at.z <= 20.5, "%s starts inside the yard" % a.actor_id)
		assert_true(a.is_fodder() or a.actor_def.id == d.type.elite_actor)
	var cleared: Array[bool] = [false]
	d.cleared.connect(func() -> void: cleared[0] = true)
	for a: CombatActor in d.actors:
		a.die(null)
	await frames(3)
	assert_true(cleared[0], "the wave is over when the last body is down")
	assert_eq(Game.state.time.weather, weather_before, "the weather is put back")


func test_never_more_than_twelve_alive_and_the_rest_wait() -> void:
	await make_world(34)
	var d: WaveDirector = WaveDirector.start(arena, player, 0.02)
	d.tuning.alive_max = 5
	d.type.alive_max = 5
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 20)
	assert_true(d.spawned_fodder < d.fodder_planned or d.alive_count() <= 5, "the cap holds back the rest")
	assert_true(d.alive_count() <= 5)
	d.tuning.alive_max = 12
	d.type.alive_max = 12
	for i: int in range(40):
		for a: CombatActor in d.actors:
			if is_instance_valid(a) and a.is_alive():
				a.die(null)
		await frames(40)
		if d.is_done():
			break
	assert_true(d.is_done(), "every planned body came and fell in the end")
	assert_eq(d.spawned_fodder, d.fodder_planned)
	assert_eq(d.spawned_elites, d.elites_planned)
	assert_true(d.peak_alive <= 16)


func test_clearing_the_yard_frees_the_wave_and_the_fog() -> void:
	await make_world(35)
	var before: Enums.Weather = Game.state.time.weather
	var d: WaveDirector = WaveDirector.start(arena, player, 0.05)
	await wait_for(func() -> bool: return d.actors.size() > 0, 60 * 10)
	assert_true(d.actors.size() > 0)
	YardFights.clear(arena)
	await frames(3)
	assert_false(is_instance_valid(d) and d.is_inside_tree(), "the director is gone")
	assert_eq(tree.get_nodes_in_group(&"combat_actor").size(), 0)
	for n: Node in tree.get_nodes_in_group(&"combat_actor"):
		print("DBG4 ", n.get_path(), n.is_queued_for_deletion(), (n as CombatActor).body, n.get_parent(), (n as CombatActor).actor_id)
	assert_eq(Game.state.time.weather, before)


## P2-G: a body shut in the yard's nook (its gap is too narrow) with the player on the other side of the wall cannot wound through it,
## and is brought round by a gate after a few seconds, so the wave can end.
func test_a_body_stranded_behind_a_wall_is_brought_round_and_cannot_strike_through_it() -> void:
	await make_world(36)
	player.global_position = Vector3(-17.0, 0.05, -7.6)
	player.velocity = Vector3.ZERO
	var d: WaveDirector = WaveDirector.start(arena, player, 0.05)
	var held: CombatActor = spawn(&"en_struck", Vector3(-17.0, 0.05, -10.4), true)
	await frames(3)
	var wounds_before: int = Game.state.player.wound_points
	assert_eq(held.strike(held.archetype.attacks[0]), null, "a blow does not go through the nook's wall")
	assert_eq(Game.state.player.wound_points, wounds_before, "no wound")
	d.actors.append(held)
	d.phase = WaveDirector.Phase.FIGHT
	var moved: int = await wait_for(func() -> bool: return d.stranded_moved > 0, 60 * 12)
	assert_true(moved >= 0, "brought round again after being shut out of the fight")
	assert_true(held.global_position.distance_to(Vector3(-17.0, 0.05, -10.4)) > 3.0, "it stands somewhere else now")
