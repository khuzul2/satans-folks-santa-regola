extends AiTestBase
## P3-B: the staging of a night ambush (game-design.md 8.8). Red Eyes: "Darkness falls deeper..." first, then the eyes in the dark, then
## the mist, then the attack; after the fight the mist dissolves and only then does the darkness lift. Every type's mist dissolves after the
## fight. The Revived come up out of the earth, one after the other, and cannot strike before they stand.

const ALL_TYPES: Array[StringName] = [WaveDirector.TYPE_STRUCK, WaveDirector.TYPE_RED_EYES, WaveDirector.TYPE_BRIGANDS, WaveDirector.TYPE_REVIVED]


class Seen:
	var dark_down_at: float = -1.0
	var eyes_at: float = -1.0
	var mist_at: float = -1.0
	var eyes_before_dark: bool = false
	var mist_before_eyes: bool = false
	var max_pairs: int = 0


func _start(type_id: StringName, tell_scale: float = 0.25) -> WaveDirector:
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	return WaveDirector.start(arena, player, tell_scale, type_id)


func _kill_all(d: WaveDirector) -> void:
	for a: CombatActor in d.actors:
		if is_instance_valid(a) and a.is_alive():
			a.die(null)


## Plays the staging up to the first burst, checking the order on every frame.
func _watch_pre(d: WaveDirector) -> Seen:
	var seen: Seen = Seen.new()
	var guard: int = 0
	while d.phase == WaveDirector.Phase.TELL and guard < 60 * 60:
		await frames(1)
		guard += 1
		if d.phase != WaveDirector.Phase.TELL:
			break
		var shown: int = d.tell.visible_marks() if d.tell != null else 0
		var down: bool = d.darkness != null and d.darkness.is_down()
		if down and seen.dark_down_at < 0.0:
			seen.dark_down_at = d.time_s
		if shown > 0:
			if seen.eyes_at < 0.0:
				seen.eyes_at = d.time_s
			if not down:
				seen.eyes_before_dark = true
		seen.max_pairs = maxi(seen.max_pairs, shown)
		if d.mist.strength > 0.001:
			if seen.mist_at < 0.0:
				seen.mist_at = d.time_s
			if shown < d.tell.marks.size():
				seen.mist_before_eyes = true
	return seen


func test_red_eyes_darkness_then_eyes_then_mist_then_the_fight() -> void:
	await make_world(71)
	var d: WaveDirector = _start(WaveDirector.TYPE_RED_EYES)
	assert_eq(d.subtitle_log[0], &"SUB_DARKNESS_DEEPER", "the first line is the darkness")
	assert_not_null(d.darkness, "the darkness is made at once")
	assert_eq(d.tell.visible_marks(), 0, "no eyes yet")
	assert_almost(d.mist.strength, 0.0, 0.001, "no mist yet")
	var seen: Seen = await _watch_pre(d)
	assert_eq(d.pre_runner.log_kinds, [AmbushStage.DARKNESS_IN, AmbushStage.EYES, AmbushStage.MIST_IN] as Array[StringName], "three stages, in order")
	assert_false(seen.eyes_before_dark, "eyes never show before the darkness is down")
	assert_false(seen.mist_before_eyes, "the mist only rises once all the eyes are out")
	assert_true(seen.dark_down_at >= 0.0 and seen.eyes_at > seen.dark_down_at, "darkness (%.2f) then eyes (%.2f)" % [seen.dark_down_at, seen.eyes_at])
	assert_true(seen.mist_at > seen.eyes_at, "mist (%.2f) after eyes (%.2f)" % [seen.mist_at, seen.eyes_at])
	assert_true(seen.max_pairs >= 4, "more and more eyes: %d pairs" % seen.max_pairs)
	assert_true(d.darkness.black_from_m() <= 10.5, "near black beyond about 10 m (%.1f)" % d.darkness.black_from_m())
	assert_eq(d.subtitle_log.slice(0, 3), [&"SUB_DARKNESS_DEEPER", &"SUB_RED_EYES_OPEN", &"SUB_RED_EYES_CLOSE"] as Array[StringName], "the three lines")
	assert_true(d.mist.is_thick(), "thick mist when they attack")
	assert_true(d.darkness.is_down(), "still dark")


func test_the_darkness_follows_the_player_and_sits_on_his_camera() -> void:
	await make_world(72)
	var d: WaveDirector = _start(WaveDirector.TYPE_RED_EYES)
	assert_true(d.darkness.get_parent() == player.camera, "it is the camera's own, so it goes where the player goes")
	assert_eq(AmbushDarkness.GROUP, &"ambush_darkness")
	assert_eq(tree.get_nodes_in_group(AmbushDarkness.GROUP).size(), 1)


func test_after_the_fight_the_mist_dissolves_and_only_then_the_darkness_lifts() -> void:
	await make_world(73)
	var d: WaveDirector = _start(WaveDirector.TYPE_RED_EYES)
	d.post_scale = 0.2
	await _watch_pre(d)
	await wait_for(func() -> bool: return d.actors.size() >= 3, 60 * 20)
	for i: int in range(60 * 40):
		if d.phase == WaveDirector.Phase.FIGHT:
			break
		await frames(1)
		_kill_all(d)
	await wait_for(func() -> bool: return d.is_done(), 60 * 10)
	assert_true(d.is_done(), "the wave is won")
	assert_true(d.darkness.is_down(), "the darkness is still down when the fight ends")
	var dark_before_mist_gone: bool = true
	var lifting_with_mist: bool = false
	var mist: AmbushMist = d.mist
	var guard: int = 0
	while is_instance_valid(d.darkness) and guard < 60 * 20:
		await frames(1)
		guard += 1
		if not is_instance_valid(d.darkness):
			break
		var mist_there: bool = is_instance_valid(mist) and mist.is_inside_tree() and mist.strength > 0.0
		if mist_there and d.darkness.amount < 0.999:
			lifting_with_mist = true
		if not mist_there and d.darkness.amount >= 0.999 and d.post_runner.current() != null and d.post_runner.current().kind == AmbushStage.DARKNESS_OUT and d.post_runner.progress() > 0.5:
			dark_before_mist_gone = false
	assert_false(lifting_with_mist, "the darkness does not lift while there is mist")
	assert_true(dark_before_mist_gone, "...and it does lift")
	assert_false(is_instance_valid(d.darkness), "the darkness is gone at the end")
	assert_eq(d.post_runner.log_kinds, [AmbushStage.MIST_OUT, AmbushStage.DARKNESS_OUT] as Array[StringName], "mist first, darkness second")
	assert_false(is_instance_valid(mist) and mist.is_inside_tree(), "the mist went before")


func test_every_type_dissolves_its_mist_when_the_fight_is_over() -> void:
	for type_id: StringName in ALL_TYPES:
		await make_world(74)
		var d: WaveDirector = _start(type_id, 0.05)
		d.post_scale = 0.2
		var mist: AmbushMist = d.mist
		await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT or d.phase == WaveDirector.Phase.BURSTS, 60 * 10)
		for i: int in range(60 * 40):
			if d.phase == WaveDirector.Phase.FIGHT:
				break
			await frames(1)
			_kill_all(d)
		_kill_all(d)
		await wait_for(func() -> bool: return d.is_done(), 60 * 10)
		assert_true(d.is_done(), "%s: won" % type_id)
		assert_true(mist.strength > 0.5, "%s: the mist is still there when the fight ends" % type_id)
		var gone: bool = await wait_for(func() -> bool: return not is_instance_valid(mist) or not mist.is_inside_tree(), 60 * 12) >= 0
		assert_true(gone, "%s: the mist dissolved" % type_id)
		assert_eq(d.stage_log.filter(func(e: Dictionary) -> bool: return e["post"]).size() >= 1, true, "%s: a stage after the fight" % type_id)
		root.queue_free()
		await frames(2)


func test_a_stage_kind_can_be_plugged_in_and_runs_in_order() -> void:
	var lines: Array[String] = []
	var handlers: Dictionary[StringName, AmbushStageRunner.Handler] = {}
	for kind: StringName in [&"a", &"b"]:
		var h: AmbushStageRunner.Handler = AmbushStageRunner.Handler.new()
		h.enter = func(st: AmbushStage) -> void: lines.append("enter " + String(st.kind))
		h.tick = func(st: AmbushStage, _dt: float, p: float) -> void:
			if p >= 1.0:
				lines.append("tick %s %.1f" % [st.kind, p])
		h.exit = func(st: AmbushStage) -> void: lines.append("exit " + String(st.kind))
		handlers[kind] = h
	var runner: AmbushStageRunner = AmbushStageRunner.new(handlers)
	var list: Array[AmbushStage] = [AmbushStage.make(&"a", 1.0), AmbushStage.make(&"b", 0.5)]
	runner.start(list, [1.0, 0.5] as Array[float])
	var steps: int = 0
	while runner.tick(0.25) and steps < 100:
		steps += 1
	assert_eq(lines, ["enter a", "tick a 1.0", "exit a", "enter b", "tick b 1.0", "exit b"] as Array[String], "enter, a last tick at 1.0, exit; then the next")
	assert_eq(steps, 5, "1.5 s in steps of a quarter")
	assert_true(runner.finished)


func test_a_plugged_in_handler_replaces_the_built_in_one() -> void:
	await make_world(75)
	var hits: Array[int] = [0]
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	var d: WaveDirector = WaveDirector.start(arena, player, 0.1, WaveDirector.TYPE_STRUCK, func(dir: WaveDirector) -> void:
		dir.register_stage(AmbushStage.MIST_OUT, func(_st: AmbushStage) -> void: hits[0] += 1))
	for i: int in range(60 * 60):
		if d.is_done():
			break
		await frames(1)
		_kill_all(d)
	assert_true(d.is_done(), "the wave is won")
	assert_eq(hits[0], 1, "the registered handler ran after the fight")


# --- the Revived rise from the earth -------------------------------------------------------------------------------------

func test_the_revived_claw_up_out_of_open_ground_one_after_the_other() -> void:
	await make_world(76)
	AmbushReveal.mark_all_seen()                  # LOOK-8: the wave itself, not its first-meeting reveal (test_ambush_reveal)
	var d: WaveDirector = _start(WaveDirector.TYPE_REVIVED, 0.05)
	await wait_for(func() -> bool: return d.actors.size() >= 4, 60 * 20)
	assert_true(d.actors.size() >= 4, "a burst of the dead")
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var started: Dictionary[int, int] = {}
	var ended: Dictionary[int, int] = {}
	var wounds_before: int = Game.state.player.wound_points
	var attacked_while_rising: bool = false
	var frame: int = 0
	var spots_clear: bool = true
	for a: CombatActor in d.actors:
		if not WaveDirector.has_clearance(space, a.global_position + Vector3(0.0, -0.05, 0.0), d.tuning.rise_clearance_m * 0.99):
			spots_clear = false
		assert_true(a.global_position.distance_to(player.global_position) >= 3.0, "the graves are seen: %.1f m" % a.global_position.distance_to(player.global_position))
	assert_true(spots_clear, "every grave has open ground round it")
	var before_bursts: int = tree.get_nodes_in_group(GraveBurst.GROUP).size()
	for i: int in range(60 * 14):
		await frames(1)
		frame += 1
		for a: CombatActor in d.actors:
			if not is_instance_valid(a):
				continue
			var id: int = a.get_instance_id()
			if a.body == CombatActor.Body.RISING:
				if a.rise_progress() > 0.0 and not started.has(id):
					started[id] = frame
				if a.brain != null and a.brain.is_attacking():
					attacked_while_rising = true
				assert_eq(a.collision_layer, 0, "nothing of a rising one can be hit")
			elif started.has(id) and not ended.has(id):
				ended[id] = frame
		if ended.size() >= d.actors.size():
			break
	assert_false(attacked_while_rising, "nobody strikes before it stands")
	assert_eq(Game.state.player.wound_points, wounds_before, "and no wound came of it")
	assert_true(started.size() >= 4, "they all rose (%d)" % started.size())
	var first: int = 99999
	var last: int = 0
	for id: int in started.keys():
		first = mini(first, started[id])
		last = maxi(last, started[id])
		assert_true(ended.has(id), "up on its feet")
		assert_true(float(ended[id] - started[id]) / 60.0 >= 2.5, "the climb takes at least 2.5 s (%.2f)" % (float(ended[id] - started[id]) / 60.0))
	assert_true(float(last - first) / 60.0 >= 0.4, "staggered: the first and last start %.2f s apart" % (float(last - first) / 60.0))
	assert_true(tree.get_nodes_in_group(GraveBurst.GROUP).size() > before_bursts, "the earth broke")


func test_a_revived_that_is_struck_down_goes_into_the_earth_and_climbs_out_again() -> void:
	await make_world(77)
	var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -6.0), false)
	await frames(2)
	var bursts: int = tree.get_nodes_in_group(GraveBurst.GROUP).size()
	blow(a, hit_info(a.actor_def.health * 3.0, 10.0, Enums.BodyPart.TORSO))
	await frames(3)
	assert_eq(a.body, CombatActor.Body.DOWNED)
	await wait_for(func() -> bool: return a.model_root.position.y < -0.3, 60 * 8)
	assert_true(a.model_root.position.y < -0.3, "the earth takes it (%.2f)" % a.model_root.position.y)
	await wait_for(func() -> bool: return a.body == CombatActor.Body.RISING, 60 * 8)
	assert_eq(a.body, CombatActor.Body.RISING)
	assert_true(a.model_root.position.y < -1.0, "under the ground when the climb begins (%.2f)" % a.model_root.position.y)
	var f0: int = 0
	while a.body == CombatActor.Body.RISING and f0 < 60 * 10:
		await frames(1)
		f0 += 1
		assert_false(a.brain.is_attacking(), "no blow while it climbs")
	assert_true(float(f0) / 60.0 >= 2.5, "the second climb is as long as the first (%.2f s)" % (float(f0) / 60.0))
	assert_eq(a.body, CombatActor.Body.LIVE)
	assert_true(tree.get_nodes_in_group(GraveBurst.GROUP).size() > bursts, "with earth breaking")


func test_the_rise_clip_is_built_for_the_humanoid_skeleton() -> void:
	await make_world(78)
	var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -6.0), false)
	await frames(2)
	assert_true(a.animator.has_clip(RiseClip.CLIP), "the clip is in the actor's animator")
	assert_true(a.animator.length_of(RiseClip.CLIP) >= 3.0, "about as long as the rise")
