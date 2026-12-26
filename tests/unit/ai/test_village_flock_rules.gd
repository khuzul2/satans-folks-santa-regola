class_name TestVillageFlockRules
extends TestCase
## The flock's day by rule (FlockRules over the herders' days) at many seeds, and the switch. No world.

const SEEDS: int = 12
const STEP_H: float = 0.05

var _flock: VillageFlockTuning = load(VillageFlockTuning.PATH) as VillageFlockTuning
var _village: VillageTuning = load(VillageTuning.PATH) as VillageTuning
var _made: Array[VillageDirector] = []


func before_each() -> void:
	_flock.flock_present = true
	_village.children_present = true
	Game.new_game(1)


func after_each() -> void:
	for d: VillageDirector in _made:
		d.free()
	_made.clear()
	_flock.flock_present = false
	_village.children_present = false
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
