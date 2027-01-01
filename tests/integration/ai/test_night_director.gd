extends "res://tests/integration/ai/helpers/night_bench.gd"
## M3-27/28/30/31: the NightDirector in chunks of the built valley: the night's count and slots, what holds a wave back, the states of
## a night (quiet, tell, ambush, relax), safety, dawn and death, a load, the Mob and its murders, the Brigands' ways out and the
## console. The south road gives Brigands at Shadow 1, the village core the Mob.

# --- rolling -----------------------------------------------------------------------------------------------------

func test_rolled_once_at_the_window_and_not_again_after_a_load() -> void:
	await _world(5, SOUTH, 5)
	_still()
	Game.state.miclet.opening_over = false
	night.step(0.25)
	assert_eq(Game.state.night.key, -1, "not before the opening is over")
	Game.state.miclet.opening_over = true
	Clock.set_hour(17.0)
	night.step(0.25)
	assert_eq(Game.state.night.key, -1, "not before the window")
	Clock.set_hour(18.0)
	Game.state.valley.world_seed = 5
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = Rng.stream(NightDirector.STREAM).seed
	rng.state = Rng.stream(NightDirector.STREAM).state
	var count: int = AmbushRules.roll_count(5, rng, night.tuning)
	Game.state.dialogue = DialogueState.new()
	night.step(0.25)
	var state: NightState = Game.state.night
	assert_eq(state.key, AmbushRules.night_key(1, Game.state.time.day))
	assert_eq(state.count, count, "the count as the stream gives it")
	assert_eq(state.slots.size() >= count, true)
	var slots: Array[float] = state.slots.duplicate()
	var next: int = state.next
	if night.wave != null:
		night.wave.dismiss()
		night.wave = null
	var loaded: GameState = GameState.from_json(Game.state.to_json())
	assert_eq(loaded.night.count, count)
	_same(loaded.night.slots, slots)
	Game.state.night = loaded.night
	night.step(0.25)
	assert_eq(Game.state.night.count, count, "not rolled again")
	_same(Game.state.night.slots, slots)
	assert_eq(Game.state.night.next, next)


func _same(a: Array[float], b: Array[float]) -> void:
	assert_eq(a.size(), b.size())
	for i: int in range(mini(a.size(), b.size())):
		assert_almost(a[i], b[i], 0.001)


func test_a_night_joined_late_drops_the_slices_that_are_over() -> void:
	await _world(5, SOUTH, 5)
	_still()
	var window: Vector2 = AmbushRules.window_s(Clock.tuning, night.tuning)
	Clock.set_hour(4.5)
	Game.state.miclet.opening_over = true
	night.step(0.25)
	var state: NightState = Game.state.night
	assert_true(state.count >= 1, "Shadow 5 brings at least one")
	var spent: int = state.next
	for i: int in range(spent):
		assert_true(AmbushRules.slice_end_s(state.slots[i], state.count, window) <= night.now_s(), "slot %d of %d is over" % [i, state.count])
	assert_true(state.next >= state.count - 1, "only the last slice can be open at 04:30: %d of %d" % [state.next, state.count])


func test_a_slot_waits_while_blocked_and_lapses_at_the_end_of_its_slice() -> void:
	await _world()
	_still()
	var window: Vector2 = AmbushRules.window_s(Clock.tuning, night.tuning)
	var moment: float = night.now_s()
	_slots([moment, moment + (window.y - window.x) * 0.5] as Array[float])
	Clock.hold(&"test", true)
	night.step(0.25)
	assert_null(night.wave)
	Clock.hold(&"test", false)
	night._on_talk(&"x", true)
	night.step(0.25)
	assert_eq(Game.state.night.next, 0, "waiting")
	var end: float = AmbushRules.slice_end_s(moment, 2, window)
	Clock.set_hour(ClockRules.hour_of_seconds(end - 1.0, Clock.tuning))
	night.step(0.25)
	assert_eq(Game.state.night.next, 0, "still in its slice")
	Clock.set_hour(ClockRules.hour_of_seconds(end + 1.0, Clock.tuning))
	night.step(0.25)
	assert_eq(Game.state.night.next, 1, "lapsed")
	assert_null(night.wave)


# --- blockers ------------------------------------------------------------------------------------------------------

func test_each_blocker_holds_a_wave_back() -> void:
	await _world()
	_still()
	assert_eq(night.blocker(), &"", "free")
	Clock.hold(&"test", true)
	assert_eq(night.blocker(), &"clock_held")
	Clock.hold(&"test", false)
	var opening: OpeningDirector = OpeningDirector.new()
	opening.stage = OpeningDirector.Stage.DREAM
	night.opening = opening
	assert_eq(night.blocker(), &"dream")
	night.opening = null
	opening.free()
	Bus.dialogue_started.emit(&"x")
	assert_eq(night.blocker(), &"talk")
	Bus.dialogue_ended.emit(&"x")
	var zone: IndoorZone = IndoorZone.new()
	world.add_child(zone)
	zone._report(1)
	assert_eq(night.blocker(), &"indoors")
	zone._report(-1)
	_put_player(Vector2(0.0, -30.0))
	assert_eq(night.blocker(), &"consecrated")
	_put_player(SOUTH)
	player.wounds.since_combat_s = 0.0
	assert_eq(night.blocker(), &"combat")
	player.wounds.since_combat_s = 999.0
	Game.set_wounds(6, 0.0)
	assert_eq(player.wounds.tier() >= Enums.WoundTier.MAJOR, true)
	player.wounds.since_combat_s = 999.0
	assert_eq(night.blocker(), &"wounds")
	Game.state.run.ending = int(Enums.Ending.RENUNCIATION)         # the Reckoning
	Clock.hold(&"last_night", true)
	assert_eq(night.blocker(), &"", "not at the Reckoning, whose held clock stops no wave")
	Clock.hold(&"last_night", false)
	Game.state.run.ending = -1
	Game.set_wounds(0, 0.0)
	player.wounds.bandaging = true
	assert_eq(night.blocker(), &"bandaging")
	player.wounds.bandaging = false
	player.state_id = PlayerFsm.Id.RITUAL
	assert_eq(night.blocker(), &"ritual")
	player.state_id = PlayerFsm.Id.FREE
	var other: WaveDirector = WaveDirector.new()
	other.phase = WaveDirector.Phase.FIGHT
	other.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(other)
	assert_eq(night.blocker(), &"ambush")
	world.remove_child(other)
	other.free()
	var packs: WolfPacks = WolfPacks.make(world, player)
	packs._timer.stop()
	var wolf: CombatActor = EnemySpawner.spawn(world, &"en_wolf", _on_ground(SOUTH + Vector2(40.0, 0.0)))
	wolf.process_mode = Node.PROCESS_MODE_DISABLED
	packs.packs[0].bodies.append(wolf)
	packs.packs[0].hunting = true
	assert_eq(night.blocker(), &"wolves")
	packs.packs[0].hunting = false
	assert_eq(night.blocker(), &"", "a calm pack does not: it is sent off")
	packs.packs[0].bodies.clear()
	wolf.queue_free()
	var miclet: MicletDirector = MicletDirector.make(world, player)
	miclet._timer.stop()
	miclet.wolf = miclet._body
	assert_eq(night.blocker(), &"miclet")
	miclet.wolf = null
	var hunt: SkyHunt = SkyHunt.make(world, player)
	hunt.set_physics_process(false)
	hunt._passing = true
	assert_eq(night.blocker(), &"sky_hunt")
	hunt._passing = false
	var watch: VillageWatch = VillageWatch.make(world)
	watch.set_physics_process(false)
	watch.muster.active = true
	assert_eq(night.blocker(), &"muster")
	watch.muster.active = false
	var burial: BurialDirector = BurialDirector.new()
	burial.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(burial)
	burial.active = true
	_put_player(burial.grave())
	var held: StringName = night.blocker()
	assert_true(held == &"burial" or held == &"consecrated", "a burial crew near: %s" % held)
	burial.active = false
	_put_player(SOUTH)
	Game.state.night.last_end_s = night.now_s() - 10.0
	assert_eq(night.blocker(), &"gap")
	Game.state.night.last_end_s = night.now_s() - night.tuning.gap_s - 1.0
	assert_eq(night.blocker(), &"")
	Game.state.run.flags[NextRun.RUN_OVER] = 1
	assert_eq(night.blocker(), &"player_dead")


# --- the states of a night -----------------------------------------------------------------------------------------

func test_quiet_tell_ambush_relax() -> void:
	await _world()
	assert_null(night.wave, "quiet")
	var state: NightState = Game.state.night
	var d: WaveDirector = await _open()
	assert_eq(d.type_id, AmbushRules.BRIGANDS, "the south road at Shadow 1")
	assert_eq(state.next, 0, "nothing is spent while it is only planned")
	assert_eq(d.size_scale, night.tuning.first_meeting_size, "the first meeting is smaller")
	assert_almost(d.tell_length_s, night.tuning.tell_max_s * night.tell_scale, 0.001, "and as long as a tell gets")
	assert_true(d.is_planning() and d.phase == WaveDirector.Phase.TELL, "planned over the next ticks")
	assert_true(await _wait(func() -> bool: return not d.is_planning(), 200), "planned")
	assert_false(d.gates().is_empty())
	assert_true(d.ground is ValleyGround)
	assert_eq(state.next, 1, "spent from the tell on")
	assert_eq(state.last_type, AmbushRules.BRIGANDS)
	assert_true(state.met.is_empty(), "not yet met")
	assert_eq(night.arena.get_parent(), world)
	assert_true(await _fight(), "the bursts come")
	assert_true(d.actors.size() > 0)
	assert_true(state.met.has(AmbushRules.BRIGANDS), "met")
	_slots_keep()
	assert_eq(night.blocker(), &"ambush", "never two at once")
	for i: int in range(20):
		_kill_all()
		await _frames(30)
		if not is_instance_valid(d) or d.is_done():
			break
	assert_true(await _relax(), "relax")
	assert_eq(ended, [AmbushRules.BRIGANDS] as Array[StringName])
	assert_eq(endings, [&""] as Array[StringName], "fought out")
	assert_true(tree.get_nodes_in_group(WaveDirector.GROUP).is_empty(), "nothing is left for a burial or the music")
	assert_almost(state.last_end_s, night.now_s(), 2.0)
	assert_eq(night.blocker(), &"gap")
	# the second meeting: any length in the range, at full size
	Game.state.night.last_type = &""
	var again: WaveDirector = await _open()
	assert_eq(again.size_scale, 1.0)
	assert_true(again.tell_length_s >= night.tuning.tell_min_s * night.tell_scale - 0.001)
	assert_true(again.tell_length_s <= night.tuning.tell_max_s * night.tell_scale + 0.001)


func _slots_keep() -> void:
	assert_eq(Game.state.night.next, 1)


func test_safety_in_the_tell_is_at_once_and_in_the_fight_after_a_while() -> void:
	await _world()
	night.tell_scale = 1.0
	var d: WaveDirector = await _open()
	var zone: IndoorZone = IndoorZone.new()
	world.add_child(zone)
	await _frames(30)
	zone._report(1)
	assert_true(await _wait(func() -> bool: return d.is_done(), 40), "dissolved in the tell")
	zone._report(-1)
	assert_eq(d.actors.size(), 0)
	assert_true(await _relax())
	assert_eq(endings, [&"dissolved"] as Array[StringName])
	assert_eq(Game.state.night.next, 1, "reaching safety spends the slot")
	assert_true(Game.state.night.met.is_empty(), "but the first meeting is still to come")
	Game.state.night.last_end_s = 0.0
	night._since_end_s = INF
	await _frames(90)
	assert_null(night.wave, "the tell is not played again")
	night.tell_scale = 0.05
	Game.state.night.last_type = &""
	d = await _open()
	assert_eq(d.size_scale, night.tuning.first_meeting_size, "still the first meeting")
	assert_true(await _fight())
	zone._report(1)
	await _frames(int(60.0 * night.tuning.safety_dissolve_s) - 60)
	assert_false(d.is_done(), "not before the time")
	assert_true(await _wait(func() -> bool: return d.is_done(), 150), "dissolved")
	zone._report(-1)
	assert_true(await _relax())


func test_far_away_and_dawn_dissolve_and_death_ends_it() -> void:
	await _world()
	var d: WaveDirector = await _open()
	assert_true(await _fight())
	for a: CombatActor in d.actors:
		a.process_mode = Node.PROCESS_MODE_DISABLED
	_put_player(SOUTH + Vector2(0.0, -80.0))
	await _frames(int(60.0 * night.tuning.far_dissolve_s) - 90)
	assert_false(d.is_done())
	assert_true(await _wait(func() -> bool: return d.is_done(), 200), "far")
	for a: CombatActor in d.actors:
		if is_instance_valid(a):
			a.queue_free()
	assert_true(await _relax())
	_put_player(SOUTH)
	Game.state.night.last_type = &""
	d = await _open()
	assert_true(await _fight())
	Clock.set_hour(5.2)
	assert_true(await _wait(func() -> bool: return d.is_done(), 40), "dawn")
	assert_true(d.is_dissolved())
	assert_true(await _relax())
	Clock.set_hour(HOUR)
	Game.state.night.last_type = &""
	d = await _open()
	assert_true(await _fight())
	player.wounds.dead = true
	assert_true(await _wait(func() -> bool: return d.is_done(), 40), "death")
	assert_true(await _relax())
	assert_true(tree.get_nodes_in_group(WaveDirector.GROUP).is_empty())


func test_save_and_load_in_the_middle_doubles_nothing() -> void:
	await _world(5, SOUTH, 3)
	var now: float = night.now_s()
	_slots([now, now + 1.0, now + 2.0] as Array[float])
	assert_true(await _wait(func() -> bool: return night.wave != null, 120))
	await _frames(60)
	assert_eq(night.wave.phase, WaveDirector.Phase.TELL)
	assert_false(night.wave.is_planning(), "its tell has begun")
	_reload()
	await _frames(60)
	assert_null(night.wave, "nothing is doubled")
	assert_eq(Game.state.night.count, 3, "the count is kept")
	assert_eq(Game.state.night.next, 1, "saved in its tell: spent")
	assert_true(Game.state.night.met.is_empty(), "nobody had come")
	assert_eq(night.blocker(), &"gap", "and the gap holds")


## The night saved, the director gone with its wave, and both made again.
func _reload() -> void:
	var text: String = Game.state.to_json()
	for a: CombatActor in night.wave.actors:
		if is_instance_valid(a):
			a.queue_free()
	night.wave.dismiss()
	world.remove_child(night)
	night.free()
	Game.state.night = GameState.from_json(text).night
	_make()


# --- no ground, the muster, ids and later runs --------------------------------------------------------------------

func test_a_slot_with_no_ground_waits_and_tries_again() -> void:
	await _world()
	var good: NightTuning = night.tuning
	night.tuning = good.duplicate() as NightTuning
	night.tuning.lamp_lit_min = 0.0                      # every spot counts as lit: there is no gate
	night.tuning.no_ground_retry_s = 2.0
	var waves: Array[WaveDirector] = []
	var silent: Array[bool] = []
	night.wave_started.connect(func(w: WaveDirector) -> void:
		waves.append(w)
		w.dissolved.connect(func(_r: StringName) -> void: silent.append(w.tell == null)))
	_now_slot()
	assert_true(await _wait(func() -> bool: return endings.size() == 1, 900), "given up quietly")
	assert_eq(Game.state.night.next, 0, "not spent")
	assert_true(Game.state.night.met.is_empty(), "not met")
	assert_eq(silent, [true] as Array[bool], "no tell was played")
	await _frames(60)
	assert_eq(waves.size(), 1, "it waits")
	assert_true(await _wait(func() -> bool: return waves.size() >= 2, 600), "and tries again")
	night.tuning = good
	assert_true(await _wait(func() -> bool: return night.wave != null and night.wave.has_come, 2400), "good ground: they come")
	assert_eq(Game.state.night.next, 1, "spent now")


func test_no_muster_starts_while_an_ambush_runs() -> void:
	await _world(5, VILLAGE, 1)
	_still()
	var watch: VillageWatch = VillageWatch.make(world)
	watch.set_physics_process(false)
	var other: WaveDirector = WaveDirector.new()
	other.phase = WaveDirector.Phase.FIGHT
	other.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(other)
	for i: int in range(watch.tuning.muster_deaths):
		watch.muster.died(StringName("amb_%02d" % (i + 1)), _on_ground(VILLAGE), true)
	assert_false(watch.muster.active, "not while the ambush runs")
	other.phase = WaveDirector.Phase.DONE
	watch.muster.check()
	assert_true(watch.muster.active, "after it")
	world.remove_child(other)
	other.free()


func test_a_new_body_after_a_load_takes_no_dead_ones_entry() -> void:
	await _world()
	_still()
	Game.state.valley.dead_npcs[&"en_villager#412"] = 3
	Game.state = GameState.from_json(Game.state.to_json())
	CombatActor.reset_serial()                            # as GameMain does before a load
	var a: CombatActor = EnemySpawner.spawn(world, &"en_villager", _on_ground(SOUTH) + Vector3(0.0, 0.05, 0.0))
	assert_eq(a.actor_id, &"en_villager#413")


func test_the_nameless_dead_stay_in_their_run() -> void:
	var old: GameState = GameState.new()
	old.valley.dead_npcs = {&"en_wolf_timber#3": 4, &"en_revived#9": 4, &"npc_baker": 4} as Dictionary[StringName, int]
	var next: GameState = NextRun.make(old, 18.0)
	assert_eq(next.valley.dead_npcs.keys(), [&"npc_baker"])


# --- the Mob ---------------------------------------------------------------------------------------------------------

func test_the_mob_never_comes_without_a_cause_and_comes_once_a_night() -> void:
	await _world(5, VILLAGE, 1)
	_still()
	assert_eq(AmbushRules.mob_cause(night.context(), Game.state.night, night.tuning), &"")
	_now_slot()
	night.step(0.25)
	assert_null(night.wave, "nothing comes in the village core at Shadow 1 without a cause")
	Soul.add_standing(-200)
	night.step(0.25)
	assert_not_null(night.wave, "the village comes for him")
	assert_eq(night.wave.type_id, AmbushRules.MOB)
	assert_true(await _wait(func() -> bool: return not night.wave.is_planning(), 600), "its tell begins")
	assert_eq(Game.state.night.mob_night, Game.state.night.key, "the night's Mob is spent")
	assert_true(Game.state.night.mob_causes.is_empty(), "not its cause: nobody has come")
	assert_true(await _wait(func() -> bool: return night.wave.has_come, 1800), "they stand there")
	assert_eq(Game.state.night.mob_key, AmbushRules.CAUSE_STATUS)
	assert_eq(Game.state.night.mob_night, Game.state.night.key)
	assert_eq(night.wave.bell_at, Audio.tuning.bell_position, "the bell rings from the church")
	night.wave.dismiss()
	night.wave = null
	Game.state.night.last_end_s = 0.0
	night.step(0.25)
	assert_null(night.wave, "one a night")
	var key: int = Game.state.night.key
	for later: int in [1, 2]:
		Game.state.night.key = key + later
		assert_eq(AmbushRules.mob_cause(night.context(), Game.state.night, night.tuning), &"", "it rests")
	Game.state.night.key = key + 3
	assert_eq(AmbushRules.mob_cause(night.context(), Game.state.night, night.tuning), AmbushRules.CAUSE_STATUS)


func test_each_cause_rests_on_its_own() -> void:
	var t: NightTuning = load(NightTuning.PATH) as NightTuning
	var state: NightState = NightState.new()
	var ctx: AmbushContext = AmbushContext.new()
	ctx.xz = t.village_centre
	state.key = 10
	ctx.evidence_key = &"body:a"
	assert_eq(AmbushRules.mob_cause(ctx, state, t), &"body:a")
	state.mob_key = &"body:a"
	state.mob_night = 10
	state.mob_causes[&"body:a"] = 10
	state.key = 11
	ctx.evidence_key = &"body:b"
	assert_eq(AmbushRules.mob_cause(ctx, state, t), &"body:b", "a new cause may")
	state.mob_key = &"body:b"
	state.mob_night = 11
	state.mob_causes[&"body:b"] = 11
	state.key = 12
	ctx.evidence_key = &"body:a"
	assert_eq(AmbushRules.mob_cause(ctx, state, t), &"", "A, B, A: A still rests")
	state.key = 13
	assert_eq(AmbushRules.mob_cause(ctx, state, t), &"body:a")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	var back: NightState = NightState.from_dict(parsed)
	assert_eq(back.mob_causes, state.mob_causes)


func test_the_mobs_dead_are_murders_and_seen_the_brigands_are_not() -> void:
	await _world(5, VILLAGE, 1)
	_still()
	var watch: VillageWatch = VillageWatch.make(world)
	var real: CombatActor = EnemySpawner.prepare(world, &"en_villager")
	real.civil = true
	EnemySpawner.place(real, _on_ground(VILLAGE + Vector2(3.0, 0.0)) + Vector3(0.0, 0.05, 0.0))
	await _frames(10)
	Soul.add_standing(-100)
	var standing: int = Game.state.run.standing_hundredths
	night._timer.start()
	var d: WaveDirector = await _open()
	assert_eq(d.type_id, AmbushRules.MOB)
	assert_true(await _wait(func() -> bool: return d.actors.size() >= 3 and d.queued_bodies() == 0, 900), "villagers come")
	for p: VillageWatch.Person in watch.persons():
		assert_false(d.actors.has(p.body), "the Mob's own are not the village's people")
	var victims: Array[CombatActor] = []
	victims.assign(d.actors.slice(0, 3))
	var murders: int = 0
	var seen: Array[int] = []
	var booked: Callable = func(deed: Deed) -> void:
		if deed.id == &"deed_murder":
			seen.append(deed.witnesses)
	Bus.deed_committed.connect(booked)
	for v: CombatActor in victims:
		real.global_position = v.global_position + v.global_basis.x * 2.0
		real.rotation.y = atan2(-(v.global_position.x - real.global_position.x), -(v.global_position.z - real.global_position.z))
		_put_player(Vector2(v.global_position.x, v.global_position.z + 1.5))
		await _frames(2)
		v.die(null, null, &"player")
		murders += 1
	Bus.deed_committed.disconnect(booked)
	assert_eq(seen.size(), murders, "every kill is a murder")
	var most: int = seen.max() if not seen.is_empty() else 0
	assert_true(most >= 1, "and the villager who saw it is counted: %s" % [seen])
	assert_true(Game.state.run.standing_hundredths < standing)
	var bodies: int = Game.state.world.evidence.size()
	assert_eq(bodies, murders, "the Mob's dead are evidence")
	assert_false(Game.state.night.sins.is_empty(), "a place of sin")
	assert_true(Game.state.valley.burial_days.is_empty(), "the ambush dead take no plot")
	assert_false(watch.muster.active, "and call no watch out")
	assert_true(watch.muster._died_h.is_empty(), "nor count towards it")
	assert_true(Game.state.world.evidence.any(func(e: Evidence) -> bool: return e.points_to_player >= NightDirector.POINTS_TO_PLAYER), "seen: they point to him")
	assert_true(night.context().sinned_here)
	assert_true(real.is_alive() and not real.in_wave, "the valley's own villager stays one")
	night.wave.dismiss()
	night.wave = null
	Game.state.night.last_end_s = 0.0
	Game.state.run.standing_hundredths = 0
	var nights: NightState = Game.state.night
	var key: int = nights.key
	for later: int in range(1, 8):
		nights.key = key + later
		assert_eq(AmbushRules.mob_cause(night.context(), nights, night.tuning), &"", "night %d: the Mob's own dead call no further Mob" % later)
	nights.key = key
	for a: CombatActor in d.actors:
		if is_instance_valid(a):
			a.queue_free()
	# a brigand killed before the same eyes: violence seen, no murder, no evidence
	var ids: Array[StringName] = []
	var deeds: Callable = func(deed: Deed) -> void: ids.append(deed.id)
	Bus.deed_committed.connect(deeds)
	var brigand: CombatActor = EnemySpawner.spawn(world, &"en_brigand", _on_ground(VILLAGE) + Vector3(0.0, 0.05, 0.0))
	brigand.in_wave = true
	real.global_position = brigand.global_position + Vector3(2.0, 0.0, 0.0)
	real.rotation.y = atan2(2.0, 0.0)
	await _frames(2)
	brigand.die(null, null, &"player")
	Bus.deed_committed.disconnect(deeds)
	assert_eq(ids, [&"deed_violence"] as Array[StringName])
	assert_eq(Game.state.run.standing_hundredths, -50)
	assert_eq(Game.state.world.evidence.size(), bodies, "no evidence")


# --- the Brigands' ways out ----------------------------------------------------------------------------------------

func test_a_cede_of_avarice_buys_the_brigands_off_and_of_pride_cows_them() -> void:
	await _world()
	night.tell_scale = 1.0
	var d: WaveDirector = await _open()
	await _frames(30)
	Bus.sin_ceded.emit(Enums.Sin.AVARICE, 1, false)
	assert_true(d.is_done() and d.is_dissolved(), "bought in the tell")
	assert_true(await _relax())
	night.tell_scale = 0.05
	for sin_id: Enums.Sin in [Enums.Sin.AVARICE, Enums.Sin.PRIDE]:
		Game.state.night.last_type = &""
		d = await _open()
		assert_true(await _fight())
		var living: Array[CombatActor] = []
		for a: CombatActor in d.actors:
			if a.is_alive():
				living.append(a)
		Bus.sin_ceded.emit(Enums.Sin.IRE, 1, false)
		assert_false(d.is_done(), "Ire is no way out")
		Bus.sin_ceded.emit(sin_id, 1, false)
		assert_true(d.is_done())
		for a: CombatActor in living:
			assert_false(a.is_in_group(GroupNames.HOSTILE))
			var left: bool = a.brain is LeaveBrain if sin_id == Enums.Sin.AVARICE else not a.brain is LeaveBrain and a.brain.fled
			assert_true(left, "%s" % sin_id)
		assert_true(await _relax(), "they are gone")


func test_shades_and_penitents_grow_with_total_sin() -> void:
	await _world()
	assert_eq(night.size_of(AmbushRules.RED_EYES, false), 1.0)
	Game.state.run.sins[Enums.Sin.IRE] = 5
	assert_almost(night.size_of(AmbushRules.PENITENTS, false), 1.1, 0.001)
	assert_almost(night.size_of(AmbushRules.RED_EYES, true), night.tuning.first_meeting_size * 1.1, 0.001)
	assert_eq(night.size_of(AmbushRules.BRIGANDS, false), 1.0, "nobody else")
	Game.state.run.sins[Enums.Sin.IRE] = 100
	assert_eq(night.size_of(AmbushRules.RED_EYES, false), night.tuning.sin_size_max)


# --- a rite's hush (game-design.md 9.3) ----------------------------------------------------------------------------

func test_a_rites_hush_holds_back_what_has_not_begun() -> void:
	await _world()
	_still()
	assert_false(Rites.is_hushed())
	Rites.begin_hush()
	assert_true(Rites.is_hushed())
	_now_slot()
	night.step(0.25)
	assert_eq(night.blocker(), &"hush")
	assert_null(night.wave, "no new ambush begins")
	Clock.set_hour(ClockRules.hour_of_seconds(night.now_s() + Rites.tuning().hush_s + 1.0, Clock.tuning))
	assert_false(Rites.is_hushed(), "not for ever")
	Rites.begin_hush()
	assert_false(Rites.is_hushed(), "once a night")


func test_a_tell_that_runs_waits_out_the_hush() -> void:
	await _world()
	_still()
	_now_slot()
	night.step(0.25)
	assert_not_null(night.wave, "the tell is on")
	assert_true(await _wait(func() -> bool: return not night.wave.is_planning(), 600))
	Rites.begin_hush()
	await _frames(600)
	assert_eq(night.wave.phase, WaveDirector.Phase.TELL, "it waits")
	assert_true(night.wave.actors.is_empty(), "nobody comes")
	Rites.botch(Rites.SMALL_HOURS, player.global_position)
	assert_false(Rites.is_hushed(), "a spoiled rite ends it")
	assert_true(await _wait(func() -> bool: return night.wave == null or night.wave.phase != WaveDirector.Phase.TELL, 3600), "then they come")


# --- the console -----------------------------------------------------------------------------------------------------

func test_the_console() -> void:
	await _world()
	var cmd: DebugCommands = DebugCommands.new(tree)
	var line: String = cmd.run("night")[0]
	assert_true(line.begins_with("night key="), line)
	assert_eq(cmd.run("ambush brigands"), ["ambush brigands"] as Array[String])
	assert_not_null(night.wave)
	assert_eq(Game.state.night.next, 0, "no slot spent")
	assert_true(cmd.run("ambush struck")[0].begins_with("error:"))
	var packs: WolfPacks = WolfPacks.make(world, player)
	await _frames(40)
	assert_eq(cmd.run("wolves"), ["a pack is behind you"] as Array[String])
	var nearest: float = INF
	for i: int in range(packs.packs.size()):
		nearest = minf(nearest, packs.where(i).distance_to(Vector2(player.global_position.x, player.global_position.z)))
	assert_true(nearest < 130.0, "%.0f m" % nearest)
	assert_true(is_same(packs.state, Game.state.night.packs), "bound to the saved state")
	assert_eq(cmd.errors, 1)


func test_the_wolf_and_the_nights_bodies_are_read_ahead() -> void:
	await _world()
	night.prewarming = true
	assert_true(await _wait(func() -> bool: return night.warmed().has(AmbushRules.BRIGANDS), 1800), "%s" % [night.warmed()])
	assert_true(night.warmed().has(WolfPacks.WOLF))
	assert_false(night.warmed().has(AmbushRules.SISTERS), "only what can come")
