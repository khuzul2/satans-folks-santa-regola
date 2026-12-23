extends AiTestBase
## LOOK-8, "The reveal": one body of the wave stands in a shaft of moonlight ahead of the player before the ambush strikes. Tried on a type of
## its own (AmbushReveal.trial_type: one shade, darkness, the reveal, the mist), and in the shipped ambushes, inside the tell, the first time a type
## (and its leader) is met in a run; never Red Eyes in the Night.

const SCALE: float = 0.5


func _start(seed_value: int, scale: float = SCALE, setup: Callable = AmbushReveal.trial_setup) -> WaveDirector:
	await make_world(seed_value)
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	player.set_look(0.0, 0.0)
	await frames(2)
	return WaveDirector.start(arena, player, scale, WaveDirector.TYPE_RED_EYES, setup)


func _to_reveal(d: WaveDirector) -> AmbushReveal:
	await wait_for(func() -> bool: return d.reveal != null, 60 * 10)
	return d.reveal


func _stage_at(d: WaveDirector, kind: StringName) -> float:
	for e: Dictionary in d.stage_log:
		if e["kind"] == kind:
			return e["at_s"]
	return -1.0


func _reveal_gone() -> bool:
	return tree.get_nodes_in_group(AmbushReveal.GROUP).is_empty() and arena.find_children("Moonshaft", "SpotLight3D", true, false).is_empty() \
			and arena.find_children("ShaftMist", "FogVolume", true, false).is_empty()


func test_the_order_is_darkness_reveal_mist_and_it_lasts_its_length() -> void:
	var d: WaveDirector = await _start(81)
	var r: AmbushReveal = await _to_reveal(d)
	assert_not_null(r, "a reveal is made")
	if r == null:
		return
	var figure: CombatActor = r.figure
	var t: AmbushTuning = d.tuning
	var hold: float = r.hold_s
	assert_true(r.hold_s >= t.reveal_hold_min_s and r.hold_s <= t.reveal_hold_max_s, "hold %.2f" % r.hold_s)
	var top: float = 0.0
	while d.reveal != null:
		assert_true(figure.staged, "held while revealed")
		assert_eq(figure.brain.state, Brain.S.IDLE, "it does not notice")
		assert_eq(figure.attacks_started, 0, "nor attack")
		top = maxf(top, d.reveal.level)
		await frames(1)
	assert_almost(top, 1.0, 0.01, "full light in the hold")
	await frames(2)
	assert_eq(d.pre_runner.log_kinds, [AmbushStage.DARKNESS_IN, AmbushStage.REVEAL, AmbushStage.MIST_IN] as Array[StringName], "order")
	var length: float = _stage_at(d, AmbushStage.MIST_IN) - _stage_at(d, AmbushStage.REVEAL)
	assert_almost(length, (t.reveal_fade_in_s + hold + t.reveal_fade_out_s) * SCALE, 0.08, "its own length")
	assert_true(length >= (t.reveal_fade_in_s + t.reveal_hold_min_s + t.reveal_fade_out_s) * SCALE - 0.05, "not shorter: %.2f" % length)
	assert_true(length <= (t.reveal_fade_in_s + t.reveal_hold_max_s + t.reveal_fade_out_s) * SCALE + 0.05, "not longer: %.2f" % length)
	assert_false(figure.staged, "let go when the light is out")
	assert_true(figure.perception.is_alerted(), "and it knows where the player is")
	assert_true(_reveal_gone(), "light and mist freed")


func test_it_stands_at_the_tuned_distance_within_the_angle_in_a_clear_unlit_spot() -> void:
	for seed_value: int in [81, 82, 83, 84, 85, 86]:
		var d: WaveDirector = await _start(seed_value, 0.1)
		var r: AmbushReveal = await _to_reveal(d)
		assert_not_null(r, "seed %d: a spot is found" % seed_value)
		if r == null:
			continue
		var to: Vector3 = r.figure.global_position - player.global_position
		to.y = 0.0
		var t: AmbushTuning = d.tuning
		assert_true(to.length() >= t.reveal_distance_min_m - 0.2 and to.length() <= t.reveal_distance_max_m + 0.2, "seed %d: %.1f m" % [seed_value, to.length()])
		var fwd: Vector3 = -player.camera.global_transform.basis.z
		fwd.y = 0.0
		var ang: float = rad_to_deg(fwd.normalized().angle_to(to.normalized()))
		assert_true(ang <= t.reveal_half_angle_deg + 0.5, "seed %d: %.1f deg" % [seed_value, ang])
		assert_false(d._lit(r.figure.global_position), "seed %d: unlit" % seed_value)
		var turned: float = rad_to_deg((r.figure.forward()).angle_to(-to.normalized()))
		assert_true(turned >= 90.0 and turned <= 160.0, "seed %d: half turned away (%.0f deg)" % [seed_value, turned])
		assert_false(r.figure.eyes_lit(), "seed %d: the face is dark" % seed_value)


func test_the_figure_is_one_of_the_planned_number() -> void:
	var d: WaveDirector = await _start(81, 0.1)
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 20)
	assert_eq(d.phase, WaveDirector.Phase.FIGHT)
	assert_eq(d.fodder_planned, 1)
	assert_eq(d.spawned_fodder, 1, "not an extra")
	assert_eq(d.actors.size(), 1)
	assert_eq(d.actors[0].actor_def.id, &"en_shade")


func test_it_is_skipped_without_wait_when_there_is_no_spot() -> void:
	await make_world(81)
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	var tuning: AmbushTuning = AmbushTuning.load_default()
	var keep_min: float = tuning.reveal_distance_min_m
	var keep_max: float = tuning.reveal_distance_max_m
	tuning.reveal_distance_min_m = 500.0
	tuning.reveal_distance_max_m = 510.0
	var d: WaveDirector = WaveDirector.start(arena, player, 0.1, WaveDirector.TYPE_RED_EYES, AmbushReveal.trial_setup)
	await wait_for(func() -> bool: return _stage_at(d, AmbushStage.MIST_IN) >= 0.0, 60 * 10)
	tuning.reveal_distance_min_m = keep_min
	tuning.reveal_distance_max_m = keep_max
	assert_true(_stage_at(d, AmbushStage.MIST_IN) - _stage_at(d, AmbushStage.REVEAL) <= 2.0 / 60.0, "no wait")
	assert_null(d.reveal)
	assert_true(_reveal_gone())
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 20)
	assert_eq(d.actors.size(), 1, "the shade comes with its burst")


func test_a_blow_on_it_ends_the_reveal_and_counts_as_a_blow() -> void:
	var d: WaveDirector = await _start(81, 1.0)
	var r: AmbushReveal = await _to_reveal(d)
	if r == null:
		fail("no reveal")
		return
	var figure: CombatActor = r.figure
	await wait_for(func() -> bool: return d.reveal.level > 0.9, 60 * 5)
	var health: float = figure.health
	var res: HitResult = blow(figure, hit_info(10.0, 0.0, Enums.BodyPart.TORSO))
	assert_true(res.damage_dealt > 0.0)
	assert_almost(figure.health, health - res.damage_dealt, 0.001, "normal damage")
	await frames(2)
	assert_false(figure.staged, "it fights at once")
	assert_null(d.reveal)
	assert_eq(d.pre_runner.current().kind, AmbushStage.MIST_IN, "the next stage runs")
	await frames(30)
	assert_true(_reveal_gone(), "light and mist freed")


func test_coming_near_ends_the_reveal() -> void:
	var d: WaveDirector = await _start(81, 1.0)
	var r: AmbushReveal = await _to_reveal(d)
	if r == null:
		fail("no reveal")
		return
	var figure: CombatActor = r.figure
	var to: Vector3 = player.global_position - figure.global_position
	to.y = 0.0
	player.global_position = figure.global_position + to.normalized() * (d.tuning.reveal_break_m + 1.5)
	await frames(3)
	assert_true(figure.staged, "still held at 7.5 m")
	player.global_position = figure.global_position + to.normalized() * (d.tuning.reveal_break_m - 0.3)
	await frames(3)
	assert_false(figure.staged, "let go at 6 m")
	assert_null(d.reveal)
	await frames(30)
	assert_true(_reveal_gone())


func test_leaving_ends_the_reveal() -> void:
	var d: WaveDirector = await _start(81, 1.0)
	var r: AmbushReveal = await _to_reveal(d)
	if r == null:
		fail("no reveal")
		return
	var figure: CombatActor = r.figure
	var keep: float = d.tuning.reveal_leave_m
	d.tuning.reveal_leave_m = 7.0               # the yard is small: "far off" is brought in, the player stands 8.5 m or more away
	await frames(3)
	d.tuning.reveal_leave_m = keep
	assert_false(figure.staged)
	assert_null(d.reveal)
	await frames(30)
	assert_true(_reveal_gone())


func test_an_aborted_wave_leaves_nothing_behind() -> void:
	var d: WaveDirector = await _start(81, 1.0)
	var r: AmbushReveal = await _to_reveal(d)
	if r == null:
		fail("no reveal")
		return
	var figure: CombatActor = r.figure
	await frames(60)
	assert_eq(arena.find_children("Moonshaft", "SpotLight3D", true, false).size(), 1, "one light")
	d.queue_free()
	await frames(3)
	assert_true(_reveal_gone(), "light and mist freed")
	assert_false(figure.staged, "not left standing")


func test_the_light_is_not_a_lamp() -> void:
	var d: WaveDirector = await _start(81, 1.0)
	var r: AmbushReveal = await _to_reveal(d)
	if r == null:
		fail("no reveal")
		return
	await wait_for(func() -> bool: return d.reveal.level > 0.9, 60 * 5)
	assert_false(r.light.is_in_group(GroupNames.LAMP))
	assert_true(r.light.shadow_enabled)
	assert_false(AmbushLight.lit(tree, r.figure.global_position, player, d.tuning), "the shades do not fear it")


func test_no_shipped_type_has_the_reveal() -> void:
	var want: Dictionary[StringName, Array] = {&"red_eyes": [AmbushStage.DARKNESS_IN, AmbushStage.EYES, AmbushStage.MIST_IN]}
	for t: AmbushType in AmbushTuning.load_default().types:
		var kinds: Array = t.pre_stages.map(func(s: AmbushStage) -> StringName: return s.kind)
		assert_eq(kinds, want.get(t.id, []), "%s: stages before the fight" % t.id)
		assert_false(t.post_stages.any(func(s: AmbushStage) -> bool: return s.kind == AmbushStage.REVEAL), String(t.id))
