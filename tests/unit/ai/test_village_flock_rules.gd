class_name TestVillageFlockRules
extends TestCase
## The flock's day by rule (FlockRules over the herders' days) at many seeds, and the switch. No world.

const SEEDS: int = 12
const STEP_H: float = 0.05

var _flock: VillageFlockTuning = load(VillageFlockTuning.PATH) as VillageFlockTuning
var _village: VillageTuning = load(VillageTuning.PATH) as VillageTuning
var _flock_was: bool = false
var _children_was: bool = false
var _made: Array[VillageDirector] = []


func before_each() -> void:
	_flock_was = _flock.flock_present
	_children_was = _village.children_present
	_flock.flock_present = true
	_village.children_present = true
	Game.new_game(1)


func after_each() -> void:
	for d: VillageDirector in _made:
		d.free()
	_made.clear()
	_flock.flock_present = _flock_was
	_village.children_present = _children_was
	Game.new_game(1)


func _director() -> VillageDirector:
	var d: VillageDirector = VillageDirector.new()
	d.process_mode = Node.PROCESS_MODE_DISABLED
	(Engine.get_main_loop() as SceneTree).root.add_child(d)
	_made.append(d)
	return d


func _at(d: VillageDirector, hour: float) -> FlockRules.State:
	return d.flock.rule_at(ClockRules.seconds_of_hour(hour, Clock.tuning), hour)


func test_the_day_by_rule_at_many_seeds() -> void:
	for world_seed: int in range(1, SEEDS + 1):
		Game.new_game(world_seed)
		var d: VillageDirector = _director()
		assert_eq(d.flock.animals.size(), 10)
		var grazed_h: float = 0.0
		var drives_out: bool = false
		var drives_home: bool = false
		var hour: float = 0.0
		while hour < 24.0:
			var s: FlockRules.State = _at(d, hour)
			var what: String = "seed %d, %.2f h" % [world_seed, hour]
			if s.mode == FlockRules.Mode.GRAZE or s.mode == FlockRules.Mode.DRIVE:
				assert_true(hour > 10.5 and hour < 17.0, "out of the fold at " + what)
				assert_false(s.herders.is_empty(), "out with no herder at " + what)
				grazed_h += STEP_H if s.mode == FlockRules.Mode.GRAZE else 0.0
				if s.mode == FlockRules.Mode.DRIVE:
					drives_out = drives_out or String(s.from).begins_with("plc_flock_fold_")
					drives_home = drives_home or String(s.to).begins_with("plc_flock_fold_")
			else:
				for id: StringName in s.places:
					assert_true(String(id).begins_with("plc_flock_fold_"), "the fold is %s at %s" % [id, what])
				assert_eq(s.mode == FlockRules.Mode.NIGHT, hour >= _flock.night_from_hour or hour < _flock.night_until_hour, what)
			hour += STEP_H
		assert_true(grazed_h > 3.5, "grazed %.2f h" % grazed_h)
		assert_true(drives_out and drives_home, "driven out and home, seed %d" % world_seed)
		# the second herder comes behind the first on the way out
		var out: FlockRules.State = _at(d, 10.95)
		assert_eq(out.mode, FlockRules.Mode.DRIVE, "10.95 h")
		assert_eq(out.herders.size(), 2)
		d.queue_free()
		_made.erase(d)


func test_one_goes_behind_the_other() -> void:
	var d: VillageDirector = _director()
	var t: float = ClockRules.seconds_of_hour(10.95, Clock.tuning)
	var slots: Array[float] = []
	for p: VillageDirector.Person in d.children.kids:
		var slot: PlaceSlot = ScheduleRules.slot_at(p.day, t, Clock.tuning.cycle_real_s)
		if String(slot.to_place).begins_with("plc_flock_"):
			slots.append(slot.progress)
	assert_eq(slots.size(), 2)
	assert_true(slots.size() == 2 and slots[0] > slots[1] + 0.2, "ahead and behind: %s" % str(slots))


func test_no_herder_and_the_flock_stays_by_the_fold() -> void:
	# children switched off
	_village.children_present = false
	var alone: VillageDirector = _director()
	for hour: float in [9.5, 11.5, 15.0]:
		assert_eq(_at(alone, hour).mode, FlockRules.Mode.FOLD, "children off at %.1f" % hour)
		assert_eq(_at(alone, hour).places.size(), 2)
	# the herders dead, or kept at home
	_village.children_present = true
	var d: VillageDirector = _director()
	assert_eq(_at(d, 11.5).mode, FlockRules.Mode.GRAZE)
	for id: StringName in _at(d, 11.5).herders:
		Game.set_flag(ScheduleRules.stay_home_flag(id))
	assert_eq(_at(d, 11.5).mode, FlockRules.Mode.FOLD, "kept at home")
	for p: VillageDirector.Person in d.children.kids:
		Game.set_flag(ScheduleRules.stay_home_flag(p.id), false)
		if p.id == &"amb_56" or p.id == &"amb_66":
			p.dead = true
	assert_eq(_at(d, 11.5).mode, FlockRules.Mode.FOLD, "dead")


func test_the_switch() -> void:
	_flock.flock_present = false
	var off: VillageDirector = _director()
	assert_null(off.flock)
	assert_null(off.get_node_or_null("VillageFlock"))
	_flock.flock_present = true
	var on: VillageDirector = _director()
	assert_not_null(on.flock)
	# only the second herder's ways with the flock differ
	for p: VillageDirector.Person in off._people:
		var q: VillageDirector.Person = on._person(p.id)
		var same: bool = p.day.size() == q.day.size()
		for i: int in range(mini(p.day.size(), q.day.size())):
			same = same and absf(p.day[i].depart_s - q.day[i].depart_s) < 0.001 and p.day[i].to_place == q.day[i].to_place
		assert_true(same or p.id == &"amb_66", "%s keeps the day" % p.id)


func test_who_is_dead_stays_dead() -> void:
	var d: VillageDirector = _director()
	var first: VillageFlock.Animal = d.flock.animals[0]
	d.flock.hurt(first, 1000.0, &"player")
	assert_true(first.dead)
	assert_eq(d.flock.living().size(), 9)
	assert_true(Game.state.valley.dead_npcs.has(first.id))
	assert_eq(Game.state.run.deed_counts.get("deed_violence:%s" % first.id, 0), 1, "booked once")
	var saved: Dictionary = Game.state.to_dict()
	Game.new_game(1)
	var back: Dictionary = JSON.parse_string(JSON.stringify(saved))
	Game.state = GameState.from_dict(back)
	var after: VillageDirector = _director()
	assert_true(after.flock.animal_of(first.id).dead, "dead after a load")
	assert_eq(after.flock.living().size(), 9)
	# a valley saved before there was a flock: all ten
	Game.new_game(1)
	var valley: Dictionary = saved["valley"]
	valley["dead_npcs"] = {}
	Game.state = GameState.from_dict(saved)
	assert_eq(_director().flock.living().size(), 10)


func test_a_blow_that_is_survived_is_booked_once_left_alone() -> void:
	var d: VillageDirector = _director()
	var a: VillageFlock.Animal = d.flock.animals[5]
	d.flock.hurt(a, 5.0, &"player")
	d.flock.hurt(a, 5.0, &"player")
	assert_false(a.dead)
	d.flock.settle_now()
	assert_eq(Game.state.run.deed_counts.get("deed_violence:%s" % a.id, 0), 1)


func test_every_coat_has_every_clip_at_its_speed() -> void:
	var roles: Array[StringName] = [&"idle", &"graze", &"look", &"lie", &"lie_down", &"get_up", &"bleat", &"graze_walk", &"walk",
			&"trot", &"run", &"hit", &"death"]
	for species: FlockSpecies in _flock.species:
		assert_almost(species.scale, 1.0, 0.001, "%s at its real size" % species.id)
		assert_almost(species.lie_sink_m, 0.0, 0.001, "%s has a lying clip" % species.id)
		var said: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scenes/props/creatures/en_%s.clips.json" % species.id))
		var clips: Dictionary = said["clips"]
		for role: StringName in [&"graze_walk", &"walk", &"trot", &"run"]:
			var clip: Dictionary = clips[String(species.clips[role])]
			assert_almost(VillageFlock.clip_mps(species, role), JsonUtil.to_float(clip["speed_mps"]), 0.001,
					"%s %s" % [species.id, role])
		for scene: PackedScene in species.scenes:
			var model: Node = scene.instantiate()
			var what: String = scene.resource_path.get_file()
			assert_true(what.begins_with("en_%s" % species.id), "%s is a %s" % [what, species.id])
			var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
			var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
			assert_eq(players.size(), 1, what)
			assert_eq(skeletons.size(), 1, what)
			if players.size() == 1 and skeletons.size() == 1:
				for role: StringName in roles:
					var clip: StringName = species.clips.get(role, &"")
					assert_true((players[0] as AnimationPlayer).has_animation(clip), "%s: %s" % [what, role])
				assert_true((skeletons[0] as Skeleton3D).find_bone(species.torso_bone) >= 0, what + " torso bone")
				assert_true((skeletons[0] as Skeleton3D).find_bone(species.head_bone) >= 0, what + " head bone")
			model.free()


func test_the_hooves_hold_the_ground_at_every_speed() -> void:
	for species: FlockSpecies in _flock.species:
		var fastest: float = species.run_mps * 1.25
		var mps: float = species.walk_clip_mps * 0.5
		var playing: StringName = &""
		while mps <= fastest + species.walk_mps:
			playing = VillageFlock.gait_of(species, mps, false, playing)
			var rate: float = VillageFlock.playback(species, playing, mps)
			assert_almost(rate * VillageFlock.clip_mps(species, playing), mps, 0.001, "no slide")
			assert_true(rate >= 0.49 and rate <= 1.75, "%s %s at %.2f m/s plays at %.2f" % [species.id, playing, mps, rate])
			mps += 0.05
		var step: StringName = VillageFlock.gait_of(species, species.step_mps, true, &"")
		assert_eq(step, &"graze_walk", "%s grazes on with its head down" % species.id)
		assert_true(VillageFlock.playback(species, step, species.step_mps) < 1.5)
		assert_eq(VillageFlock.gait_of(species, species.walk_mps, false, &""), &"walk", "%s walks" % species.id)
		assert_eq(VillageFlock.gait_of(species, species.run_mps * 0.6, false, &""), &"trot", "%s trots" % species.id)
		assert_eq(VillageFlock.gait_of(species, species.run_mps, false, &""), &"run", "%s runs" % species.id)


func _coats(d: VillageDirector) -> Array[String]:
	var out: Array[String] = []
	for a: VillageFlock.Animal in d.flock.animals:
		out.append(a.scene.resource_path.get_file().get_basename())
	return out


func test_coats_are_dealt_by_the_valley_and_kept() -> void:
	var deals: Dictionary[String, bool] = {}
	for world_seed: int in range(1, SEEDS + 1):
		Game.new_game(world_seed)
		var first: Array[String] = _coats(_director())
		assert_eq(first, _coats(_director()), "the same again, seed %d" % world_seed)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
		Game.new_game(world_seed + 100)
		Game.state = GameState.from_dict(saved)
		assert_eq(first, _coats(_director()), "the same after a load, seed %d" % world_seed)
		deals[str(first)] = true
		var goat_coats: Dictionary[String, bool] = {}
		var brown_sheep: int = 0
		var polled: int = 0
		for n: int in range(first.size()):
			polled += 1 if first[n].ends_with("_polled") else 0
			if n < 4:
				goat_coats[first[n].trim_suffix("_polled")] = true
			else:
				brown_sheep += 1 if first[n].contains("brown") else 0
		assert_true(goat_coats.size() >= 2, "goat coats %s" % str(first))
		assert_true(brown_sheep >= 1 and brown_sheep <= 2, "brown sheep %s" % str(first))
		assert_true(polled > 0 and polled < first.size(), "horned and polled %s" % str(first))
	assert_true(deals.size() > 1, "not the same in every valley")


func test_definitions_and_marks_come_by_name() -> void:
	var names: Array[String] = []
	for def: ActorDef in Content.all_of(ActorDef as Script):
		names.append(String(def.id))
	var sorted: Array[String] = names.duplicate()
	sorted.sort()
	assert_true(names.size() > 20, "%d actors" % names.size())
	assert_eq(names, sorted, "all_of is in the order of the names, not of memory")
	# names made in the other order than they read
	var defs: Dictionary[StringName, MarkDef] = {}
	for word: String in ["zz_late_%d" % Time.get_ticks_usec(), "aa_early_%d" % Time.get_ticks_usec()]:
		var mark: MarkDef = MarkDef.new()
		mark.id = StringName(word)
		defs[mark.id] = mark
	var first: StringName = MarkRules.random_grant({} as Dictionary[StringName, int], defs, 0)["id"]
	assert_true(String(first).begins_with("aa_"), "the first of them by name: %s" % first)


func test_a_failed_assert_on_a_node_says_little() -> void:
	var probe: TestCase = TestCase.new()
	var node: Node3D = Node3D.new()
	probe.assert_null(node)
	node.free()
	assert_eq(probe.failures.size(), 1)
	assert_true(probe.failures[0].length() < 200, "%d characters" % probe.failures[0].length())


func test_a_pursuer_who_comes_on_is_fled_from_anew() -> void:
	var d: VillageDirector = _director()
	d.flock.present = true
	var from: Vector3 = d.flock.animals[0].at + Vector3(12.0, 0.0, 0.0)
	d.flock.frighten(from)
	d.flock.frighten(from + Vector3(0.5, 0.0, 0.0))
	assert_eq(d.flock.flights, 1, "much the same place: the way stands")
	for i: int in range(1, 25):
		d.flock.frighten(from + Vector3(0.0, 0.0, 0.5 * float(i)))       # twelve metres, half a metre at a time
	assert_true(d.flock.flights >= 4, "%d ways for twelve metres of pursuit" % d.flock.flights)


func test_fire_looks_for_witnesses_twice_a_second_at_most() -> void:
	var d: VillageDirector = _director()
	var a: VillageFlock.Animal = d.flock.animals[0]
	for i: int in range(60):
		d.flock.hurt(a, 0.01, &"player")
	assert_eq(d.flock.witness_searches, 1)
	for i: int in range(31):
		await (Engine.get_main_loop() as SceneTree).physics_frame
	d.flock.hurt(a, 0.01, &"player")
	assert_eq(d.flock.witness_searches, 2)


func test_a_dead_beast_keeps_its_zones_where_they_are() -> void:
	var d: VillageDirector = _director()
	var beast: FlockBeast = FlockBeast.make(d.flock, d.flock.animals[0])
	var was: Vector3 = beast.zones()[0].position
	beast.no_more_hits()
	assert_eq(beast.zones()[0].collision_layer, 0)
	assert_eq(beast.zones()[0].position, was, "a bolt stuck in it stays with it")
	beast.free()


## The two flock test files leave the switches as they found them (flock_present ships on).
func test_the_flock_tests_put_the_switches_back() -> void:
	for script: Script in [TestVillageFlockRules as Script, TestVillageFlock as Script]:
		_flock.flock_present = true
		_village.children_present = false
		@warning_ignore("unsafe_cast")
		var other: TestCase = (script as GDScript).new() as TestCase
		other.before_each()
		await other.after_each()
		assert_true(_flock.flock_present, script.resource_path)
		assert_false(_village.children_present, script.resource_path)
