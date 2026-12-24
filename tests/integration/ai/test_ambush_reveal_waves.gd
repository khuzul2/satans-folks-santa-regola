extends AiTestBase
## LOOK-8, "The reveal" in the shipped ambushes (owner, 2026-12-23): the first time in a run that a type, and its leader, is met. The stage itself
## (light, mist, what ends it) is tried in test_ambush_reveal. Waves here run at a tenth of their length where the timing does not matter.

const SHIPPED: Array[StringName] = [&"struck", &"brigands", &"revived", &"straw", &"penitents", &"mob", &"sisters"]


func _to_reveal(d: WaveDirector) -> AmbushReveal:
	await wait_for(func() -> bool: return d.reveal != null, 60 * 10)
	return d.reveal


func _reveal_gone() -> bool:
	return tree.get_nodes_in_group(AmbushReveal.GROUP).is_empty() and arena.find_children("Moonshaft", "SpotLight3D", true, false).is_empty() \
			and arena.find_children("ShaftMist", "FogVolume", true, false).is_empty()


func _world(seed_value: int) -> void:
	await make_world(seed_value)
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	player.set_look(0.0, 0.0)
	await frames(2)


## Another wave in the same run (the old one is dismissed by start).
func _wave(type_id: StringName, scale: float = 0.1) -> WaveDirector:
	return WaveDirector.start(arena, player, scale, type_id)


func _past_the_tell(d: WaveDirector) -> void:
	await wait_for(func() -> bool: return d.phase != WaveDirector.Phase.TELL, 60 * 30)


func _expected_figure(d: WaveDirector) -> StringName:
	return d.type.elite_actor if AmbushReveal.has_leader(d) else d.type.fodder_actor


func _clear_bodies() -> void:
	for node: Node in tree.get_nodes_in_group(WaveDirector.GROUP):
		for a: CombatActor in (node as WaveDirector).actors:
			if is_instance_valid(a):
				a.queue_free()
	await frames(3)


func test_each_type_reveals_the_first_time_and_not_the_second() -> void:
	for type_id: StringName in SHIPPED:
		await _world(91)
		var d: WaveDirector = _wave(type_id)
		assert_false(AmbushReveal.seen(type_id), "%s: not met before" % type_id)
		var r: AmbushReveal = await _to_reveal(d)
		assert_not_null(r, "%s: a reveal" % type_id)
		if r == null:
			continue
		assert_eq(r.figure.actor_def.id, _expected_figure(d), "%s: the leader if there is one" % type_id)
		await _past_the_tell(d)
		assert_true(AmbushReveal.seen(type_id), "%s: met" % type_id)
		if AmbushReveal.has_leader(d):
			assert_true(AmbushReveal.seen(d.type.elite_actor), "%s: the leader was shown" % type_id)
		await _clear_bodies()
		var again: WaveDirector = _wave(type_id)
		if AmbushReveal.has_leader(again) and not AmbushReveal.seen(again.type.elite_actor):
			assert_eq(again.reveal_owed, again.type.elite_actor, "%s: only its leader, not shown yet" % type_id)
			continue
		assert_eq(again.reveal_owed, &"", "%s: none owed the second time" % type_id)
		await _past_the_tell(again)
		assert_null(again.reveal_runner, "%s: no reveal the second time" % type_id)
		assert_false(again.stage_log.any(func(e: Dictionary) -> bool: return e["kind"] == AmbushStage.REVEAL), "%s: no reveal stage" % type_id)


func test_the_figure_is_one_of_the_planned_number_in_every_type() -> void:
	for type_id: StringName in SHIPPED:
		await _world(92)
		var d: WaveDirector = _wave(type_id)
		var cap: int = d.type.alive_max
		d.type.alive_max = 40                       # nobody fights here: every burst comes in whole
		var told: Array[int] = [0]
		d.burst_spawned.connect(func(_i: int, made: Array[CombatActor]) -> void: told[0] += made.size())
		await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 60)
		d.type.alive_max = cap
		assert_eq(d.phase, WaveDirector.Phase.FIGHT, "%s: all in" % type_id)
		assert_not_null(d.reveal_runner, "%s: there was a reveal" % type_id)
		assert_eq(d.spawned_fodder, d.fodder_planned, "%s: fodder" % type_id)
		assert_eq(d.spawned_elites, d.elites_planned, "%s: leaders" % type_id)
		assert_eq(d.actors.size(), d.fodder_planned + d.elites_planned, "%s: nobody extra" % type_id)
		assert_eq(told[0], d.actors.size(), "%s: every body is told with a burst" % type_id)


func test_a_leader_is_revealed_when_he_first_appears_if_he_was_not_the_figure() -> void:
	var fodder_first: bool = false
	for seed_value: int in range(100, 140):
		await _world(seed_value)
		var d: WaveDirector = _wave(&"revived")
		if d.elites_planned > 0:
			continue
		fodder_first = true
		var r: AmbushReveal = await _to_reveal(d)
		assert_not_null(r)
		if r == null:
			return
		assert_eq(r.figure.actor_def.id, &"en_revived", "a wave with no leader shows one of the fodder")
		await _past_the_tell(d)
		assert_true(AmbushReveal.seen(&"revived"))
		assert_false(AmbushReveal.seen(&"en_elite_revived"))
		break
	assert_true(fodder_first, "a seed without a leader")
	var leader_next: bool = false
	for i: int in range(40):
		await _clear_bodies()
		var d2: WaveDirector = _wave(&"revived")
		if d2.elites_planned == 0:
			assert_eq(d2.reveal_owed, &"", "fodder again: nothing owed")
			continue
		leader_next = true
		assert_eq(d2.reveal_owed, &"en_elite_revived")
		var r2: AmbushReveal = await _to_reveal(d2)
		assert_not_null(r2)
		if r2 == null:
			return
		assert_eq(r2.figure.actor_def.id, &"en_elite_revived")
		await _past_the_tell(d2)
		assert_true(AmbushReveal.seen(&"en_elite_revived"))
		break
	assert_true(leader_next, "a wave with a leader")
	await _clear_bodies()
	assert_eq(_wave(&"revived").reveal_owed, &"", "both met")


func test_red_eyes_has_none_of_it() -> void:
	await _world(93)
	var d: WaveDirector = _wave(WaveDirector.TYPE_RED_EYES)
	assert_eq(d.reveal_owed, &"")
	await _past_the_tell(d)
	assert_eq(d.pre_runner.log_kinds, [AmbushStage.DARKNESS_IN, AmbushStage.EYES, AmbushStage.MIST_IN] as Array[StringName])
	assert_null(d.reveal_runner)
	assert_false(AmbushReveal.seen(WaveDirector.TYPE_RED_EYES))


func test_the_thick_mist_waits_for_the_reveal_and_the_tell_keeps_its_length() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"struck", 0.5)
	var r: AmbushReveal = await _to_reveal(d)
	if r == null:
		fail("no reveal")
		return
	var shaft_s: float = r.total_s() * 0.5
	var plays: int = d.moans_played
	while d.reveal != null:
		assert_eq(d.mist.strength, 0.0, "no thick mist while it is shown")
		assert_eq(d.phase, WaveDirector.Phase.TELL)
		await frames(1)
	assert_true(d.moans_played > plays, "the tell goes on sounding")
	await _past_the_tell(d)
	assert_eq(d.mist.strength, 1.0, "then it closes")
	var dark_s: float = d.tuning.reveal_darkness_in_s * 0.5
	assert_almost(d.time_s, d.tuning.tell_s * 0.5 + dark_s + shaft_s, 0.15, "the tell, the dark closing in and the reveal's own seconds")
	assert_almost(d.tell_total_s(), d.tuning.tell_s * 0.5 + dark_s + shaft_s, 0.02)
	assert_eq(d.subtitle_log, [&"SUB_MOANING_MIST", &"SUB_SHUFFLING_NEAR"] as Array[StringName])


func test_a_blow_on_the_figure_of_a_shipped_ambush_ends_it_and_the_mist_closes() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"struck", 0.5)
	var r: AmbushReveal = await _to_reveal(d)
	if r == null:
		fail("no reveal")
		return
	var figure: CombatActor = r.figure
	blow(figure, hit_info(5.0, 0.0, Enums.BodyPart.TORSO))
	await frames(2)
	assert_null(d.reveal)
	assert_false(figure.staged)
	assert_eq(d.phase, WaveDirector.Phase.TELL)
	assert_true(AmbushReveal.seen(&"struck"), "it was shown")
	await _past_the_tell(d)
	assert_eq(d.mist.strength, 1.0)


## What a wave does, to the draw: stages, mist, gates, bodies, the state of the ambush's random stream.
func _trace(type_id: StringName, met: bool, no_spot: bool) -> Array:
	await _world(95)
	CombatActor.reset_serial()
	if met:
		AmbushReveal.mark_all_seen()
	var tuning: AmbushTuning = AmbushTuning.load_default()
	var keep_min: float = tuning.reveal_distance_min_m
	var keep_max: float = tuning.reveal_distance_max_m
	if no_spot:
		tuning.reveal_distance_min_m = 500.0
		tuning.reveal_distance_max_m = 510.0
	var d: WaveDirector = _wave(type_id)
	var cap: int = d.type.alive_max
	d.type.alive_max = 40                       # nobody fights here: every burst comes in whole
	var mist: Array = []
	var spawns: Array = []
	var seen_n: int = 0
	for i: int in range(60 * 60):
		await frames(1)
		while seen_n < d.actors.size():
			var a: CombatActor = d.actors[seen_n]
			spawns.append([i, a.actor_def.id, a.global_position.snappedf(0.05)])
			seen_n += 1
		if d.phase == WaveDirector.Phase.TELL:
			mist.append(snappedf(d.mist.strength, 0.001))
		if d.phase == WaveDirector.Phase.FIGHT:
			break
	d.type.alive_max = cap
	tuning.reveal_distance_min_m = keep_min
	tuning.reveal_distance_max_m = keep_max
	assert_eq(d.phase, WaveDirector.Phase.FIGHT)
	assert_null(d.reveal_runner, "no reveal")
	if no_spot:
		assert_false(AmbushReveal.seen(type_id), "not shown: not met")
	var kinds: Array = d.stage_log.map(func(e: Dictionary) -> Array:
		var at_s: float = e["at_s"]
		return [e["kind"], snappedf(at_s, 0.01)])
	return [kinds, mist, d.gates(), d.spawn_gates(), spawns, Rng.stream(&"ambush").state]


func test_without_a_spot_the_ambush_is_the_one_it_was() -> void:
	for type_id: StringName in [&"struck", &"sisters"] as Array[StringName]:
		var met: Array = await _trace(type_id, true, false)
		var none: Array = await _trace(type_id, false, true)
		for i: int in range(met.size()):
			assert_eq(none[i], met[i], "%s: part %d" % [type_id, i])


func test_what_was_met_is_saved_with_the_run_and_old_saves_load() -> void:
	await _world(96)
	var d: WaveDirector = _wave(&"brigands")
	await _past_the_tell(d)
	assert_true(AmbushReveal.seen(&"brigands"))
	var text: String = Game.state.to_json()
	var keep: GameState = Game.state
	Game.state = GameState.from_json(text)
	assert_true(AmbushReveal.seen(&"brigands"), "the type after loading")
	assert_true(AmbushReveal.seen(&"en_elite_brigand"), "the leader after loading")
	assert_false(AmbushReveal.seen(&"struck"))
	assert_eq(Game.state.to_dict()["run"]["flags"], keep.to_dict()["run"]["flags"], "every flag, as it was")      # not the whole text: a float can lose its last digit in JSON
	var old: Dictionary = keep.to_dict()
	var old_run: Dictionary = old["run"]
	old_run.erase("flags")          # a save from before the flags of this kind were written
	Game.state = GameState.from_dict(old)
	assert_false(AmbushReveal.seen(&"brigands"), "an old save: nothing met, and it loads")
	Game.state = keep


func _revealed(type_id: StringName, seed_value: int) -> Array:
	await _world(seed_value)
	var d: WaveDirector = _wave(type_id)
	var r: AmbushReveal = await _to_reveal(d)
	assert_not_null(r, "%s: a reveal" % type_id)
	return [d, r.figure if r != null else null]


func test_a_revived_figure_stands_there_already_risen() -> void:
	var got: Array = await _revealed(&"revived", 97)
	var figure: CombatActor = got[1]
	if figure == null:
		return
	assert_eq(figure.body, CombatActor.Body.LIVE)
	assert_almost(figure.model_root.position.y, 0.0, 0.05, "out of the ground")
	assert_eq(figure.collision_layer, Layers.BODY, "it can be hit")


func test_a_straw_figure_moves_only_while_unseen() -> void:
	var got: Array = await _revealed(&"straw", 97)
	var d: WaveDirector = got[0]
	var figure: CombatActor = got[1]
	if figure == null:
		return
	await wait_for(func() -> bool: return d.reveal == null, 60 * 10)
	var to: Vector3 = figure.global_position - player.global_position
	player.set_look(atan2(-to.x, -to.z), 0.0)
	await frames(3)
	var at: Vector3 = figure.global_position
	await frames(30)
	assert_true(figure.global_position.distance_to(at) < 0.1, "held still in view")
	player.set_look(atan2(to.x, to.z), 0.0)
	await frames(45)
	assert_true(figure.global_position.distance_to(at) > 0.4, "walks unseen (%.2f m)" % figure.global_position.distance_to(at))


func test_the_sister_shown_is_the_first_to_die_and_stays_where_she_was() -> void:
	var got: Array = await _revealed(&"sisters", 97)
	var d: WaveDirector = got[0]
	var figure: CombatActor = got[1]
	if figure == null:
		return
	var at: Vector3 = figure.global_position
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 30)
	var c: SisterController = d.controller as SisterController
	assert_eq(c.order.size(), 3, "three sisters, no fourth")
	assert_eq(c.order[0], figure, "she appeared first")
	assert_eq(c.next_sister(), figure)
	assert_true(at.distance_to(player.global_position) < 11.0, "shown in the moonlight, not moved to a tell light")
	var other: CombatActor = c.order[1]
	var health: float = other.health
	blow(other, hit_info(10.0, 0.0, Enums.BodyPart.TORSO))
	assert_eq(other.health, health, "out of order does nothing")


func test_the_zealot_and_the_cross_bearer_shown_keep_their_roles() -> void:
	var mob: Array = await _revealed(&"mob", 97)
	var d: WaveDirector = mob[0]
	assert_eq((d.controller as MobController).zealot, mob[1], "the zealot of the mob")
	var pen: Array = await _revealed(&"penitents", 97)
	var p: WaveDirector = pen[0]
	var bearer: CombatActor = pen[1]
	if bearer == null:
		return
	await wait_for(func() -> bool: return p.phase == WaveDirector.Phase.FIGHT, 60 * 30)
	bearer.die(null)
	await frames(2)
	assert_true((p.controller as PenitentController).cross_down, "his death is the cross's fall")


func test_an_ambush_started_over_the_reveal_frees_it() -> void:
	var got: Array = await _revealed(&"struck", 98)
	var figure: CombatActor = got[1]
	if figure == null:
		return
	await frames(10)
	var second: WaveDirector = _wave(&"brigands", 1.0)
	await frames(3)
	assert_true(_reveal_gone(), "light and mist freed")
	assert_false(figure.staged, "not left standing")
	assert_false(AmbushReveal.seen(&"struck"), "cut off before it had played")
	assert_eq(second.reveal_owed, &"en_elite_brigand")


# --- LOOK-11: the figure is built in the dark, before it is shown --------------------------------------------------------

func _dormant() -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for node: Node in arena.get_children():
		var a: CombatActor = node as CombatActor
		if a != null and a.dormant and not a.is_queued_for_deletion():
			out.append(a)
	return out


## The wave up to the figure built ahead, its rim laid on; null when none is built.
func _to_built(d: WaveDirector) -> CombatActor:
	await wait_for(func() -> bool: return _dormant().size() == 1, 60 * 20)
	await frames((CombatActor.BUILD_STEPS + 1) * WaveDirector.BUILD_STEP_TICKS + 1)
	var list: Array[CombatActor] = _dormant()
	assert_eq(list.size(), 1, "built in the dark")
	return list[0] if list.size() == 1 else null


## Everything others could know a body by, as it is now.
func _marks() -> Array:
	var out: Array = [Game.state.npcs.keys(), Bus.actor_died.get_connections().size(), Bus.noise_made.get_connections().size(),
			tree.get_nodes_in_group(&"combat_actor").size(), tree.get_nodes_in_group(GroupNames.ACTOR).size(), tree.get_nodes_in_group(GroupNames.HOSTILE).size()]
	for stream: StringName in [&"ai_actor", &"ai_brain"] as Array[StringName]:      # `ambush` is drawn by the tell itself: see the trace below
		out.append(Rng.stream(stream).state)
	return out


func _far_off(t: AmbushTuning) -> Array[float]:
	var keep: Array[float] = [t.reveal_distance_min_m, t.reveal_distance_max_m]
	t.reveal_distance_min_m = 500.0
	t.reveal_distance_max_m = 510.0
	return keep


func test_the_figure_built_in_the_dark_is_not_in_the_world() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"mob", 1.0)          # its leader carries a torch
	var before: Array = _marks()
	var a: CombatActor = await _to_built(d)
	if a == null:
		return
	assert_false(a.is_visible_in_tree(), "not seen, nor its torch")
	assert_false(a.can_process(), "nothing of it ticks")
	assert_eq(_marks(), before, "no id, npc record, group, signal or draw")
	assert_eq(d.actors.size(), 0, "not of the wave")
	assert_eq(d.alive_count(), 0)
	assert_eq(a.attacks_started, 0)
	await frames(2)
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var probe: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 3.0
	probe.shape = ball
	probe.transform = Transform3D(Basis.IDENTITY, a.global_position + Vector3.UP)
	probe.collision_mask = Layers.BODY | Layers.HURTBOX
	probe.collide_with_areas = true
	assert_eq(space.intersect_shape(probe).size(), 0, "no capsule and no hit zone to strike")
	var r: AmbushReveal = await _to_reveal(d)
	assert_not_null(r)
	if r == null:
		return
	assert_eq(r.figure, a, "the body built ahead is the one shown")
	assert_false(a.dormant)
	assert_true(a.is_visible_in_tree() and a.can_process(), "in the world now")
	assert_true(a.is_in_group(&"combat_actor"))
	assert_true(Game.state.npcs.has(a.actor_id))
	assert_eq(d.alive_count(), 1)
	await frames(2)
	probe.transform = Transform3D(Basis.IDENTITY, a.global_position + Vector3.UP)
	assert_true(space.intersect_shape(probe).size() > 1, "capsule and hit zones are where it stands")


func test_without_a_spot_at_the_end_of_the_dark_the_built_figure_leaves_no_trace() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"struck", 1.0)
	var before: Array = _marks()
	var a: CombatActor = await _to_built(d)
	if a == null:
		return
	var tuning: AmbushTuning = d.tuning
	var keep: Array[float] = _far_off(tuning)
	var id: int = a.get_instance_id()
	await wait_for(func() -> bool: return not is_instance_id_valid(id), 60 * 10)
	tuning.reveal_distance_min_m = keep[0]
	tuning.reveal_distance_max_m = keep[1]
	assert_false(is_instance_valid(a), "freed")
	assert_null(d.reveal)
	assert_eq(_marks(), before, "as if it had never been")
	assert_eq(d.actors.size(), 0)
	assert_false(AmbushReveal.seen(&"struck"))
	await _past_the_tell(d)
	await wait_for(func() -> bool: return not d.actors.is_empty(), 60 * 10)
	var first: CombatActor = d.actors[0]
	assert_true(String(first.actor_id).ends_with("#%d" % (CombatActor._serial - d.actors.size() + 1)), "no serial was used up")


## The whole wave, to the draw, when there is no spot at the end of the dark; `built`: with the figure built ahead, else with that called off.
func _late_no_spot(type_id: StringName, built: bool) -> Array:
	await _world(95)
	CombatActor.reset_serial()
	var d: WaveDirector = _wave(type_id)
	var cap: int = d.type.alive_max
	d.type.alive_max = 40
	await wait_for(func() -> bool: return d.darkness != null, 60 * 30)
	if built:
		await _to_built(d)
	else:
		d._drop_ahead()
	var keep: Array[float] = _far_off(d.tuning)
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 60)
	d.type.alive_max = cap
	d.tuning.reveal_distance_min_m = keep[0]
	d.tuning.reveal_distance_max_m = keep[1]
	assert_eq(d.phase, WaveDirector.Phase.FIGHT)
	var bodies: Array = d.actors.map(func(a: CombatActor) -> Array: return [a.actor_id, a.actor_def.id])
	var states: Array = [&"ambush", &"ai_actor", &"ai_brain", AmbushReveal.RNG_STREAM].map(func(n: StringName) -> int: return Rng.stream(n).state)
	return [bodies, d.gates(), d.spawn_gates(), states, _marks().slice(0, 6), d.subtitle_log.duplicate()]


func test_a_built_figure_that_is_thrown_away_changes_nothing_of_the_wave() -> void:
	for type_id: StringName in [&"struck", &"mob"] as Array[StringName]:
		var without: Array = await _late_no_spot(type_id, false)
		var with: Array = await _late_no_spot(type_id, true)
		for i: int in range(without.size()):
			assert_eq(with[i], without[i], "%s: part %d" % [type_id, i])


func test_an_abort_a_wave_over_the_wave_or_death_frees_the_built_figure() -> void:
	for way: StringName in [&"abort", &"over", &"death"] as Array[StringName]:
		await _world(94)
		var d: WaveDirector = _wave(&"struck", 1.0)
		var a: CombatActor = await _to_built(d)
		if a == null:
			return
		if way == &"abort":
			d.queue_free()
		elif way == &"over":
			_wave(&"red_eyes", 1.0)
		else:
			player.wounds.dead = true
		await frames(3)
		assert_false(is_instance_valid(a), "%s: freed" % way)
		assert_eq(tree.get_nodes_in_group(&"combat_actor").size(), 0, "%s: nobody" % way)


func test_a_figure_built_ahead_serves_in_its_variant_and_uses_up_one_draw() -> void:
	await _world(94)
	var rng: RandomNumberGenerator = Rng.stream(&"ai_actor")
	var a: CombatActor = EnemySpawner.prepare(arena, &"en_struck")
	a.finish_build()
	var model: int = a.get_node("Model").get_instance_id()
	rng.randi()                                  # someone else draws while it waits
	var state: int = rng.state
	rng.randi_range(0, a.archetype.model_candidates.size() - 1)
	var one_draw_on: int = rng.state
	rng.state = state
	EnemySpawner.place(a, Vector3(0.0, 0.05, -4.0))
	assert_false(a.dormant)
	assert_eq(a.get_node("Model").get_instance_id(), model, "the body that was built")
	assert_eq(rng.state, one_draw_on)
	a.queue_free()


func test_the_figure_is_built_a_part_at_a_time_and_at_once_when_the_shaft_cannot_wait() -> void:
	await _world(94)
	var d: WaveDirector = _wave(&"struck", 1.0)
	await wait_for(func() -> bool: return _dormant().size() == 1, 60 * 20)
	var a: CombatActor = _dormant()[0]
	assert_true(a.zones.is_empty() and a.animator == null, "only the scene yet")
	await frames(3 * WaveDirector.BUILD_STEP_TICKS)
	assert_false(a.zones.is_empty(), "zones in")
	assert_null(a.animator, "the animator not yet")
	EnemySpawner.place(a, Vector3(0.0, 0.05, -4.0))
	assert_not_null(a.animator, "finished on placing")
	assert_false(a.dormant)
	a.queue_free()
