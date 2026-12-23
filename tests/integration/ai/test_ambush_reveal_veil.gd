extends AiTestBase
## LOOK-8, the darkness round the reveal in the shipped ambushes: it closes in before the shaft, lifts as the thick mist closes and is freed
## before the first burst. With it: the sisters' tell lights and the figure's own torch are out meanwhile.

const SCALE: float = 0.5


func _world(seed_value: int) -> void:
	await make_world(seed_value)
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	player.set_look(0.0, 0.0)
	await frames(2)


func _wave(type_id: StringName, scale: float = SCALE) -> WaveDirector:
	return WaveDirector.start(arena, player, scale, type_id)


func _to_veil(d: WaveDirector) -> bool:
	await wait_for(func() -> bool: return d.darkness != null, 60 * 40)
	assert_not_null(d.darkness, "a veil")
	return d.darkness != null


func _to_reveal(d: WaveDirector) -> AmbushReveal:
	await wait_for(func() -> bool: return d.reveal != null, 60 * 40)
	assert_not_null(d.reveal, "a reveal")
	return d.reveal


func _veils() -> int:
	return tree.get_nodes_in_group(AmbushDarkness.GROUP).size()


func test_the_veil_is_down_for_the_shaft_and_freed_before_the_first_burst() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"struck")
	var at_burst: Array[int] = []
	d.burst_spawned.connect(func(_i: int, _made: Array[CombatActor]) -> void: at_burst.append(_veils()))
	if not await _to_veil(d):
		return
	var t0: float = d.time_s
	assert_null(d.reveal, "the dark comes first")
	if await _to_reveal(d) == null:
		return
	assert_almost(d.time_s - t0, d.tuning.reveal_darkness_in_s * SCALE, 0.08, "closing in")
	while d.reveal != null:
		assert_true(d.darkness.is_down(), "down while it is shown")
		await frames(1)
	var last: float = 1.0
	var step: float = 0.0
	var mist_at_half: float = -1.0
	while d.darkness != null:
		var a: float = d.darkness.amount
		assert_true(a <= last + 0.0001, "it only lifts")
		step = maxf(step, last - a)
		if a <= 0.5 and mist_at_half < 0.0:
			mist_at_half = d.mist.strength
		last = a
		await frames(1)
	step = maxf(step, last)                       # what was left when it was freed
	assert_true(step < 0.02, "no jump (%.3f a frame)" % step)
	assert_true(mist_at_half > 0.3 and mist_at_half < 0.7, "the mist closes as it lifts (%.2f)" % mist_at_half)
	await wait_for(func() -> bool: return not at_burst.is_empty(), 60 * 10)
	assert_eq(at_burst, [0] as Array[int], "no veil when the first burst is in")


func test_it_is_freed_when_the_wave_is_aborted_overrun_or_the_player_dies() -> void:
	for how: StringName in [&"abort", &"over", &"death"] as Array[StringName]:
		await _world(94)
		var d: WaveDirector = _wave(&"struck")
		if await _to_reveal(d) == null:
			return
		var figure: CombatActor = d.reveal.figure
		match how:
			&"abort":
				d.dismiss()
			&"over":
				AmbushReveal.mark_all_seen()
				_wave(&"brigands")
			&"death":
				player.wounds.dead = true
		await frames(3)
		assert_eq(_veils(), 0, "%s: no veil" % how)
		assert_true(tree.get_nodes_in_group(AmbushReveal.GROUP).is_empty(), "%s: no shaft" % how)
		assert_false(figure.staged, "%s: not left standing" % how)
		player.wounds.dead = false


func test_no_veil_without_a_due_reveal_or_a_spot() -> void:
	for no_spot: bool in [false, true] as Array[bool]:
		await _world(94)
		var tuning: AmbushTuning = AmbushTuning.load_default()
		var keep_min: float = tuning.reveal_distance_min_m
		var keep_max: float = tuning.reveal_distance_max_m
		if no_spot:
			tuning.reveal_distance_min_m = 500.0
			tuning.reveal_distance_max_m = 510.0
		else:
			AmbushReveal.mark_all_seen()
		var d: WaveDirector = _wave(&"struck", 0.2)
		var most: int = 0
		while d.phase == WaveDirector.Phase.TELL:
			most = maxi(most, _veils())
			await frames(1)
		tuning.reveal_distance_min_m = keep_min
		tuning.reveal_distance_max_m = keep_max
		assert_eq(most, 0, "no spot" if no_spot else "nothing due")


func test_the_spot_is_looked_for_again_when_the_shaft_is_due() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"struck")
	if not await _to_veil(d):
		return
	player.global_position += Vector3(2.0, 0.0, -1.0)
	player.set_look(deg_to_rad(40.0), 0.0)
	if await _to_reveal(d) == null:
		return
	var to: Vector3 = d.reveal.figure.global_position - player.global_position
	to.y = 0.0
	assert_true(to.length() >= d.tuning.reveal_distance_min_m - 0.2 and to.length() <= d.tuning.reveal_distance_max_m + 0.2, "%.1f m" % to.length())
	var fwd: Vector3 = -player.camera.global_transform.basis.z
	fwd.y = 0.0
	assert_true(rad_to_deg(fwd.normalized().angle_to(to.normalized())) <= d.tuning.reveal_half_angle_deg + 0.5, "where he looks now")


func test_no_spot_at_the_second_look_shows_nobody_and_the_dark_still_lifts() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"struck")
	if not await _to_veil(d):
		return
	var tuning: AmbushTuning = d.tuning
	var keep_min: float = tuning.reveal_distance_min_m
	var keep_max: float = tuning.reveal_distance_max_m
	tuning.reveal_distance_min_m = 500.0
	tuning.reveal_distance_max_m = 510.0
	var last: float = d.darkness.amount
	var top: float = 0.0
	var step: float = 0.0
	while d.darkness != null:
		assert_null(d.reveal, "nobody")
		top = maxf(top, d.darkness.amount)
		step = maxf(step, last - d.darkness.amount)
		last = d.darkness.amount
		await frames(1)
	tuning.reveal_distance_min_m = keep_min
	tuning.reveal_distance_max_m = keep_max
	assert_true(top > 0.9, "it had come down")
	assert_true(maxf(step, last) < 0.02, "it lifts smoothly")
	assert_eq(d.actors.size(), 0, "no early body")
	assert_false(AmbushReveal.seen(&"struck"), "unmet")


func test_the_sisters_lights_are_out_for_the_shaft_and_come_back() -> void:
	await _world(97)
	var d: WaveDirector = _wave(&"sisters")
	if await _to_reveal(d) == null:
		return
	await frames(2)
	assert_eq(d.tell.visible_marks(), 0, "no ball of light beside her")
	await wait_for(func() -> bool: return d.darkness == null or d.darkness.amount < 0.5, 60 * 20)
	await frames(2)
	assert_eq(d.tell.visible_marks(), 3, "back as the dark lifts")


func test_the_zealots_torch_is_out_while_he_is_shown() -> void:
	await _world(97)
	var d: WaveDirector = _wave(&"mob", 0.1)
	if await _to_reveal(d) == null:
		return
	var zealot: CombatActor = d.reveal.figure
	assert_not_null(zealot.torch_light, "he carries one")
	if zealot.torch_light == null:
		return
	assert_false(zealot.torch_light.visible, "out in the moonlight")
	await wait_for(func() -> bool: return d.reveal == null, 60 * 10)
	assert_true(zealot.torch_light.visible, "lit again when let go")
