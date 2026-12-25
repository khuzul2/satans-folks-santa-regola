extends AiTestBase
## M3-05, M3-18: people of the village on the arena floor see, react, and the village finds what was done.

const R = VillageRules.Reaction
const TMP: String = "user://village_notice_test"


## A villager's brain with the seam and no routine of its own.
class StillBrain:
	extends VillagerBrain

	var resumed: int = 0

	func tick(delta: float) -> void:
		if mood != null and mood.call(&"tick", delta):
			return
		actor.play(&"idle")

	func resume_routine() -> void:
		super.resume_routine()
		resumed += 1


var watch: VillageWatch
var _added: bool = false


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)
	for f: String in DirAccess.get_files_at(TMP):              # definitions of an earlier test
		DirAccess.remove_absolute(TMP.path_join(f))


func after_each() -> void:
	super.after_each()
	if _added:
		Content.load_dir(Content.ROOT)
		_added = false


func _village(hour: float) -> void:
	await make_world(5)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(hour)
	watch = VillageWatch.make(arena)


func _define(res: Resource, id: StringName) -> void:
	if Content.has_def(id):
		return
	var path: String = "%s/%s.tres" % [TMP, id]
	ResourceSaver.save(res, path)
	Content.load_dir(TMP, false)
	_added = true


func _person(id: StringName, at: Vector3, face: Vector3, watchman: bool = false) -> CombatActor:
	if not Content.has_def(id):
		var def: ActorDef = ActorDef.new()
		def.id = id
		def.faction = Enums.Faction.VILLAGE
		def.combat_profile = &"en_watchman" if watchman else &"en_villager"
		_define(def, id)
	var profile: ActorDef = Content.actor(&"en_watchman" if watchman else &"en_villager")
	var a: CombatActor = profile.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.brain_maker = func() -> Brain: return StillBrain.new()
	arena.add_child(a)
	a.global_position = at
	_face(a, face)
	await frames(20)
	return a


func _face(a: CombatActor, at: Vector3) -> void:
	var d: Vector3 = at - a.global_position
	a.rotation.y = atan2(-d.x, -d.z)


func _mood(a: CombatActor) -> VillageMood:
	return watch.mood_of(a.actor_id)


func _draw_sword() -> void:
	player.combat.set_loadout(arena.loadout(), 0)


func _sec(s: float) -> void:
	await frames(int(s * 60.0))


func _walk_noise() -> void:
	Bus.noise_made.emit(player.global_position, 6.0, &"player")


func _count(flag_key: String) -> int:
	return Game.state.run.deed_counts[flag_key] if Game.state.run.deed_counts.has(flag_key) else 0


func test_an_innocent_walking_by_day_raises_nothing() -> void:
	await _village(11.0)
	var a: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -5.0), Vector3.ZERO)
	var w: CombatActor = await _person(&"amb_15", Vector3(3.0, 0.0, -4.0), Vector3.ZERO, true)
	var most: float = 0.0
	for i: int in range(300):
		player.global_position = Vector3(sin(float(i) * 0.03) * 3.0, 0.05, -2.0)
		if i % 20 == 0:
			_walk_noise()
		await tree.physics_frame
		most = maxf(most, maxf(a.perception.suspicion, w.perception.suspicion))
	assert_eq(most, 0.0)
	assert_eq(_mood(a).history.size() + _mood(w).history.size(), 0)


func test_a_drawn_weapon_at_night_sends_the_villager_home_and_brings_an_order() -> void:
	await _village(23.0)
	_draw_sword()
	player.set_lantern_lit(true)
	var a: CombatActor = await _person(&"amb_01", Vector3(1.0, 0.0, -3.0), Vector3.ZERO)
	var w: CombatActor = await _person(&"amb_15", Vector3(-1.0, 0.0, -3.0), Vector3.ZERO, true)
	await _sec(3.0)
	assert_true(_mood(a).history.has(int(R.FLEE)), "villager: %s" % [_mood(a).history])
	assert_true(_mood(w).history.has(int(R.ORDER)), "watch: %s" % [_mood(w).history])
	assert_false(_mood(w).is_fighting(), "an order first")
	assert_true(Game.npc(&"amb_15").suspicion > 90.0, "saved %.1f" % Game.npc(&"amb_15").suspicion)
	# put away: the order ends and the routine goes on
	player.combat.set_loadout([] as Array[WeaponDef])
	await _sec(3.0)
	assert_eq(_mood(w).reaction, R.NONE)
	assert_true((w.brain as StillBrain).resumed > 0)


func test_the_order_defied_is_a_fight_that_ends() -> void:
	await _village(23.0)
	_draw_sword()
	player.set_lantern_lit(true)
	player.invulnerable_left = 1000.0
	var w: CombatActor = await _person(&"amb_15", Vector3(0.0, 0.0, -3.0), Vector3.ZERO, true)
	var frames_to: int = await wait_for(func() -> bool: return _mood(w).is_fighting(), 900)
	assert_true(frames_to >= 0, "fights: %s" % [_mood(w).history])
	assert_true(w.is_in_group(GroupNames.HOSTILE))
	player.global_position = Vector3(200.0, 0.05, 0.0)
	await _sec(1.0)
	assert_false(_mood(w).is_fighting())
	assert_false(w.is_in_group(GroupNames.HOSTILE))
	assert_true(w.brain is StillBrain)
	assert_eq(_mood(w).reaction, R.NONE)


func test_blood_is_stared_at_and_booked_once_an_hour() -> void:
	await _village(11.0)
	Game.set_blood(600.0)
	var a: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -6.0), Vector3.ZERO)
	await _sec(4.0)
	assert_true(_mood(a).history.has(int(R.STARE)), "%s" % [_mood(a).history])
	assert_eq(_count("deed_seen_bloody:"), 1)
	await _sec(4.0)
	assert_eq(_count("deed_seen_bloody:"), 1, "once in the hour")
	Clock.set_hour(12.5)
	await _sec(12.0)
	_face(a, player.global_position)
	await _sec(3.0)
	assert_eq(_count("deed_seen_bloody:"), 2, "again in the next")


func test_trespass_is_booked_when_seen_and_brings_the_watch() -> void:
	await _village(11.0)
	var place: PlaceDef = PlaceDef.new()
	place.id = &"plc_test_yard"
	place.trespass_from = 0.0
	place.trespass_to = 23.9
	_define(place, place.id)
	var w: CombatActor = await _person(&"amb_15", Vector3(0.0, 0.0, -6.0), Vector3.ZERO, true)
	await _sec(3.0)
	assert_eq(_count("deed_trespass:plc_test_yard"), 1)
	assert_true(_mood(w).history.has(int(R.ORDER)), "%s" % [_mood(w).history])


func test_a_struck_person_flees_and_the_violence_is_booked_when_left_alive() -> void:
	await _village(11.0)
	var a: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -1.5), Vector3(0.0, 0.0, -9.0))
	blow(a, hit_info(5.0, 0.0, Enums.BodyPart.TORSO))
	await _sec(1.0)
	assert_eq(_mood(a).reaction, R.FLEE)
	assert_eq(_count("deed_violence:amb_01"), 0, "not yet: it may still be murder")
	await _sec(watch.tuning.violence_settle_s)
	assert_eq(_count("deed_violence:amb_01"), 1)
	var ended: int = await wait_for(func() -> bool: return _mood(a).reaction == R.NONE, 60 * 60)
	assert_true(ended >= 0, "the flight ends")


func test_witnesses_by_sight_and_by_ear() -> void:
	await _village(11.0)
	var spot: Vector3 = Vector3(0.0, 0.0, 6.0)
	await _person(&"amb_01", spot + Vector3(8.0, 0.0, 0.0), spot)                       # looks
	await _person(&"amb_02", spot + Vector3(-8.0, 0.0, 0.0), spot + Vector3(-20.0, 0.0, 0.0))   # back turned
	await _person(&"amb_03", spot + Vector3(0.0, 0.0, -8.0), spot)                      # behind a wall
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	arena.add_child(wall)
	wall.global_position = spot + Vector3(0.0, 2.0, -4.0)
	await frames(3)
	var seen: Array[StringName] = WitnessService.current().witnesses(spot, Enums.WitnessKind.SIGHT)
	assert_eq(seen, [&"amb_01"] as Array[StringName])
	assert_eq(WitnessService.current().count(spot, Enums.WitnessKind.SOUND), 3)
	assert_eq(WitnessService.current().count(spot + Vector3(0.0, 0.0, 100.0), Enums.WitnessKind.SOUND), 0)


func test_status_minus_one_locks_the_houses_by_day_and_back() -> void:
	await _village(11.0)
	var place: PlaceDef = PlaceDef.new()
	place.id = &"plc_test_house"
	place.door_id = &"door_test_house"
	_define(place, place.id)
	Game.state.run.standing_hundredths = -100
	watch.keep_doors()
	assert_eq(Game.state.world.doors[&"door_test_house"], Enums.DoorState.LOCKED)
	Clock.set_hour(23.0)
	watch.keep_doors()
	assert_eq(Game.state.world.doors[&"door_test_house"], Enums.DoorState.CLOSED)


func test_enemies_see_as_before() -> void:
	await _village(23.0)
	var e: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.0, -6.0))
	await frames(2)
	assert_false(e.perception.guilt_source.is_valid())
	assert_false(e.perception.light_source.is_valid())
	assert_false(Perception.light_sampler.is_valid())
	assert_eq(e.perception.quiet_noise_m, 0.0)


func test_a_killing_at_23_unseen_is_found_by_noon() -> void:
	await _village(23.0)
	var victim: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -1.5), Vector3(0.0, 0.0, -9.0))
	var far: CombatActor = await _person(&"amb_02", Vector3(0.0, 0.0, 300.0), Vector3(0.0, 0.0, 400.0))
	var shadow_before: int = Game.state.run.shadow_points
	victim.die(hit_info(500.0, 0.0, Enums.BodyPart.TORSO))
	await frames(5)
	assert_false(Game.npc(&"amb_01").alive)
	assert_eq(_count("deed_murder:amb_01"), 1, "booked unseen at once")
	assert_true(Game.state.run.shadow_points > shadow_before)
	assert_eq(watch.unfound().size(), 1)
	assert_eq(watch.unfound()[0].points_to_player, 0.0)
	assert_eq(_count("deed_body_found:amb_01"), 0, "nobody has passed")
	Clock.hold(CombatArena.HOLD, false)                        # the yard stops the clock
	var guard: int = 0
	while not (Clock.day() >= 1 and Clock.now_hours() >= 12.0 and Clock.now_hours() < 18.0) and guard < 600:
		Clock.advance(5.0)
		await tree.physics_frame
		guard += 1
	assert_eq(watch.unfound().size(), 0, "found by Prime")
	assert_eq(_count("deed_body_found:amb_01"), 1)
	assert_true(watch.fear() > 0, "fear")
	assert_true(Game.npc(&"amb_02").knows.has(&"body:amb_01"))
	assert_eq(BurialRules.kind_for(Game.state.valley.burial_days, Clock.day()), BurialRules.Kind.VILLAGER, "burial due")
	assert_false(Game.npc(&"amb_01").alive, "the dead one's work stays undone")
	assert_true(is_instance_valid(far))


func test_a_passer_by_finds_the_body_and_others_gather() -> void:
	await _village(11.0)
	var victim: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -8.0), Vector3(0.0, 0.0, -20.0))
	player.global_position = Vector3(0.0, 0.05, 60.0)
	var people: Array[CombatActor] = []
	for i: int in range(4):
		people.append(await _person(StringName("amb_0%d" % (i + 2)), Vector3(-6.0 + 4.0 * i, 0.0, 3.0), Vector3(-6.0 + 4.0 * i, 0.0, 20.0)))
	people.append(await _person(&"amb_15", Vector3(12.0, 0.0, 8.0), Vector3(12.0, 0.0, 20.0), true))
	victim.die(null)                                           # no witness: fire
	await _sec(2.0)
	assert_eq(watch.unfound().size(), 0, "found in passing")
	assert_eq(_count("deed_body_found:amb_01"), 1)
	var finders: int = 0
	var gatherers: int = 0
	for p: CombatActor in people:
		if _mood(p).history.has(int(R.CALL_WATCH)) or _mood(p).history.has(int(R.FLEE)):
			finders += 1
		elif _mood(p).history.has(int(R.LISTEN)):
			gatherers += 1
	assert_eq(finders, 1)
	assert_true(gatherers >= 2 and gatherers <= 4, "%d" % gatherers)
	await _sec(watch.tuning.gather_s + 3.0)
	assert_false(is_instance_valid(victim), "the body is gone")
	for p: CombatActor in people:
		assert_eq(_mood(p).reaction, R.NONE, "%s: %s" % [p.actor_id, _mood(p).history])


func test_who_sees_the_killing_knows_it_and_tells_the_watch() -> void:
	await _village(11.0)
	var victim: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -1.5), Vector3(0.0, 0.0, -9.0))
	var seer: CombatActor = await _person(&"amb_02", Vector3(5.0, 0.0, -3.0), Vector3(0.0, 0.0, -1.5))
	victim.die(hit_info(500.0, 0.0, Enums.BodyPart.TORSO))
	await frames(5)
	assert_eq(_count("deed_murder:amb_01"), 1)
	assert_eq(watch.unfound().size() + _count("deed_body_found:amb_01"), 1)
	assert_true(Game.npc(&"amb_02").knows.has(&"murder:amb_01"))
	assert_eq(_mood(seer).reaction, R.FLEE)
	await _sec(1.0)
	assert_eq(_count("deed_body_found:amb_01"), 0, "the killer is known: not 'killer unknown'")
	var w: CombatActor = await _person(&"amb_15", seer.global_position + Vector3(1.5, 0.0, 0.0), seer.global_position, true)
	await _sec(2.0)
	assert_true(Game.npc(w.actor_id).knows.has(&"murder:amb_01"), "told: %s" % [Game.npc(w.actor_id).knows])


func test_a_death_is_answered_only_by_who_saw_or_heard_it() -> void:
	await _village(11.0)
	var spot: Vector3 = Vector3(0.0, 0.0, 6.0)
	var victim: CombatActor = await _person(&"amb_01", spot, spot + Vector3(0.0, 0.0, 9.0))
	var near: CombatActor = await _person(&"amb_02", spot + Vector3(-5.0, 0.0, 0.0), spot + Vector3(-20.0, 0.0, 0.0))   # back turned, in the open
	var shut: CombatActor = await _person(&"amb_03", spot + Vector3(0.0, 0.0, -13.0), spot + Vector3(0.0, 0.0, -30.0))   # behind a wall, 13 m
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(8.0, 5.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	arena.add_child(wall)
	wall.global_position = spot + Vector3(0.0, 2.5, -6.0)
	await frames(3)
	victim.die(null)                                           # fire: nobody's hand
	await frames(10)
	assert_true((near.brain as VillagerBrain).provoked, "heard it, and runs")
	assert_false((shut.brain as VillagerBrain).provoked, "neither saw nor heard")


func test_a_doorstep_is_not_inside_the_house() -> void:
	await _village(11.0)
	var place: PlaceDef = PlaceDef.new()
	place.id = &"plc_test_home"
	place.indoors = true
	place.outside = Vector3(0.0, 0.0, -10.0)
	place.position = Vector3(0.0, 0.0, -12.0)
	place.trespass_from = 0.0
	place.trespass_to = 24.0
	_define(place, place.id)
	assert_eq(VillageGuilt.trespassed(place.outside, watch.tuning), &"", "in front of the door")
	assert_eq(VillageGuilt.trespassed(Vector3(0.0, 0.0, -8.0), watch.tuning), &"", "passing by")
	assert_eq(VillageGuilt.trespassed(place.position, watch.tuning), &"plc_test_home", "in the room")


func test_what_to_do_on_seeing_the_killer_again() -> void:
	var t: VillageTuning = load(VillageTuning.PATH) as VillageTuning
	assert_true(t.fear_near_m < t.fear_keep_m and t.fear_keep_m < t.fear_sight_m)
	assert_eq(VillageRules.remembered(false, t.fear_sight_m + 1.0, 0, false, t), R.NONE)
	assert_eq(VillageRules.remembered(false, t.fear_sight_m - 1.0, 0, false, t), R.AVOID)
	assert_eq(VillageRules.remembered(false, t.fear_near_m - 1.0, 0, false, t), R.FLEE)
	assert_eq(VillageRules.remembered(true, t.fear_sight_m - 1.0, -1, false, t), R.ORDER)
	assert_eq(VillageRules.remembered(true, t.fear_sight_m - 1.0, -2, true, t), R.FIGHT)


## The body goes (streaming), the day turns, the game is saved and loaded: who saw the killing is still afraid.
func test_who_saw_the_killing_is_still_afraid_the_next_day_after_a_save() -> void:
	await _village(11.0)
	var victim: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -1.5), Vector3(0.0, 0.0, -9.0))
	var seer: CombatActor = await _person(&"amb_02", Vector3(5.0, 0.0, -3.0), Vector3(0.0, 0.0, -1.5))
	victim.die(hit_info(500.0, 0.0, Enums.BodyPart.TORSO))
	await frames(5)
	assert_true(Game.npc(&"amb_02").knows.has(VillageRules.SAW_KILLING))
	seer.queue_free()
	victim.queue_free()
	await frames(5)
	var saved: String = JSON.stringify(Game.state.to_dict())
	Game.new_game(1)
	assert_false(Game.npc(&"amb_02").knows.has(VillageRules.SAW_KILLING))
	var data: Dictionary = JSON.parse_string(saved)
	Game.state = GameState.from_dict(data)
	Game.state.time.day += 1
	Clock.set_hour(11.0)
	var again: CombatActor = await _person(&"amb_02", Vector3(5.0, 0.0, -11.0), player.global_position)
	await _sec(1.0)
	assert_true(_mood(again).history.has(int(R.AVOID)), "keeps away: %s" % [_mood(again).history])
	assert_false(_mood(again).history.has(int(R.FLEE)))
	player.global_position = again.global_position + Vector3(0.0, 0.05, 5.0)
	_face(again, player.global_position)
	await _sec(1.0)
	assert_eq(_mood(again).reaction, R.FLEE, "%s" % [_mood(again).history])
	# having only just fled is no reason to walk calmly past
	_mood(again).end(watch.tuning.stare_again_s)
	_face(again, player.global_position)
	await _sec(1.0)
	assert_eq(_mood(again).reaction, R.FLEE, "%s" % [_mood(again).history])
	var other: CombatActor = await _person(&"amb_03", Vector3(-5.0, 0.0, -11.0), player.global_position)
	await _sec(1.0)
	assert_eq(_mood(other).history.size(), 0, "who saw nothing goes on with the day")


func test_a_watchman_who_saw_it_challenges_and_then_attacks() -> void:
	await _village(11.0)
	player.invulnerable_left = 1000.0
	Game.npc(&"amb_15").knows.append(VillageRules.SAW_KILLING)
	var w: CombatActor = await _person(&"amb_15", Vector3(5.0, 0.0, -11.0), player.global_position, true)
	await _sec(1.0)
	assert_eq(_mood(w).reaction, R.ORDER, "%s" % [_mood(w).history])
	var fights: int = await wait_for(func() -> bool: return _mood(w).is_fighting(), 1200)
	assert_true(fights >= 0, "stands his ground and the watch attacks: %s" % [_mood(w).history])
