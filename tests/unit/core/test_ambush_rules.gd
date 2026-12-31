extends TestCase
## M3-27: the pure rules of the valley's night ambushes (game-design.md 8.8, studio/night/plan.md).

const NIGHTS: int = 10000
const HALF_M: int = 512
const TYPES: Array[StringName] = [&"straw", &"penitents", &"mob", &"revived", &"struck", &"red_eyes", &"sisters", &"brigands"]


func _t() -> NightTuning:
	return load(NightTuning.PATH) as NightTuning


func _clock() -> ClockTuning:
	return load("res://content/rules/clock.tres") as ClockTuning


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## A context in which every gate that depends on the player is open.
func _ctx(region: StringName) -> AmbushContext:
	var c: AmbushContext = AmbushContext.new()
	c.region = region
	c.sinned_here = true
	return c


func test_count_table_of_8_8() -> void:
	var t: NightTuning = _t()
	var table: Array[Array] = [[55, 35, 10, 0, 0], [35, 40, 20, 5, 0], [15, 30, 35, 15, 5], [5, 15, 30, 35, 15], [0, 10, 20, 35, 35]]
	for shadow: int in range(1, 6):
		var rng: RandomNumberGenerator = _rng(100 + shadow)
		var seen: Array[int] = [0, 0, 0, 0, 0]
		for i: int in range(NIGHTS):
			var n: int = AmbushRules.roll_count(shadow, rng, t)
			assert_true(n >= 0 and n <= 4, "never above 4")
			seen[clampi(n, 0, 4)] += 1
		for n: int in range(5):
			var want: int = table[shadow - 1][n]
			var got: float = float(seen[n]) * 100.0 / float(NIGHTS)
			assert_true(absf(got - float(want)) <= 2.0, "Shadow %d, %d ambushes: %.2f%% for %d%%" % [shadow, n, got, want])
			if want == 0:
				assert_eq(seen[n], 0, "Shadow %d never rolls %d" % [shadow, n])
	assert_eq(AmbushRules.roll_count(6, _rng(1), t), 4, "the Reckoning")
	assert_eq(AmbushRules.roll_count(0, _rng(1), t), 0)


func test_slots_are_ordered_inside_their_slices_with_room_for_the_tell() -> void:
	var t: NightTuning = _t()
	var window: Vector2 = AmbushRules.window_s(_clock(), t)
	assert_almost(window.x, 660.0, 0.001, "18:00")
	assert_almost(window.y, 1200.0, 0.001, "05:00")
	assert_true(AmbushRules.slots(0, _rng(1), window).is_empty())
	var rng: RandomNumberGenerator = _rng(2)
	for count: int in range(1, 5):
		var length: float = (window.y - window.x) / float(count)
		for night: int in range(500):
			var slots: PackedVector3Array = AmbushRules.slots(count, rng, window)
			assert_eq(slots.size(), count)
			for i: int in range(slots.size()):
				var s: Vector3 = slots[i]
				assert_almost(s.x, window.x + length * float(i), 0.01)
				assert_almost(s.z, s.x + length, 0.01)
				assert_true(s.y >= s.x - 0.01 and s.y <= s.z - t.tell_max_s + 0.01, "moment %s" % s)
				assert_almost(AmbushRules.slice_end_s(s.y, count, window), s.z, 0.01)
				if i > 0:
					assert_true(s.y - slots[i - 1].y >= t.gap_s - 0.01, "moments at least a gap apart")


func test_every_type_opens_at_its_shadow() -> void:
	var t: NightTuning = _t()
	var from: Dictionary[StringName, int] = {&"brigands": 1, &"revived": 2, &"straw": 2, &"struck": 3, &"red_eyes": 3,
			&"penitents": 3, &"sisters": 4}
	var regions: Array[StringName] = [&"core", &"edge", &"graveyard", &"south", &"south_east", &"north", &"north_west", &"east"]
	for id: StringName in TYPES:
		for shadow: int in range(1, 7):
			var open: bool = false
			for region: StringName in regions:
				open = open or AmbushRules.open_types(shadow, _ctx(region), t).has(id)
			assert_eq(open, from.has(id) and shadow >= from[id], "%s at Shadow %d" % [id, shadow])


func test_places_of_the_types() -> void:
	var t: NightTuning = _t()
	var core: Dictionary[StringName, float] = AmbushRules.open_types(3, _ctx(&"core"), t)
	assert_eq(core.keys(), [&"penitents", &"red_eyes"], "the core at 3")
	assert_eq(AmbushRules.open_types(4, _ctx(&"core"), t).keys(), [&"penitents", &"red_eyes", &"struck"], "the Struck from 4")
	for region: StringName in [&"core", &"graveyard", &"south", &"south_east", &"north", &"east"]:
		assert_false(AmbushRules.open_types(6, _ctx(region), t).has(&"straw"), "no field: %s" % region)
	assert_true(AmbushRules.open_types(2, _ctx(AmbushRules.region_at(Vector2(-72, 50), t)), t).has(&"straw"), "the garden")
	# Red Eyes: at 3 and 4 only where the player sinned, from 5 anywhere unlit (the core still only where sinned)
	var c: AmbushContext = _ctx(&"south")
	c.sinned_here = false
	for shadow: int in [3, 4]:
		assert_false(AmbushRules.open_types(shadow, c, t).has(&"red_eyes"), "no sin here at %d" % shadow)
	assert_true(AmbushRules.open_types(5, c, t).has(&"red_eyes"), "unlit at 5")
	c.lit = true
	assert_false(AmbushRules.open_types(5, c, t).has(&"red_eyes"), "lit at 5")
	c.sinned_here = true
	assert_true(AmbushRules.open_types(3, c, t).has(&"red_eyes"), "where the player sinned")
	var inside: AmbushContext = _ctx(&"core")
	inside.sinned_here = false
	assert_false(AmbushRules.open_types(5, inside, t).has(&"red_eyes"), "the core without a sin")
	# without a region the context's place is used
	var bare: AmbushContext = _ctx(&"")
	bare.xz = Vector2(0, 300)
	assert_true(AmbushRules.open_types(1, bare, t).has(&"brigands"))


func test_state_changes_the_weights() -> void:
	var t: NightTuning = _t()
	var regions: Array[StringName] = [&"edge", &"north"]
	for region: StringName in regions:
		var base: Dictionary[StringName, float] = AmbushRules.open_types(4, _ctx(region), t)
		var rows: Array[Array] = [
			["bloody", {&"struck": 1.5, &"revived": 1.5}],
			["loud", {&"struck": 1.5}],
			["cede", {&"red_eyes": 2.0, &"penitents": 2.0}],
			["lit", {&"brigands": 1.3, &"straw": 0.7, &"red_eyes": 0.7}],
		]
		for row: Array in rows:
			var what: String = row[0]
			var mults: Dictionary = row[1]
			var c: AmbushContext = _ctx(region)
			c.bloody = what == "bloody"
			c.loud_s_ago = 30.0 if what == "loud" else INF
			c.cede_s_ago = 120.0 if what == "cede" else INF
			c.lit = what == "lit"
			var got: Dictionary[StringName, float] = AmbushRules.open_types(4, c, t)
			assert_eq(got.size(), base.size(), "the count of types stays: %s" % what)
			for id: StringName in base:
				var mult: float = mults[id] if mults.has(id) else 1.0
				assert_almost(got[id], base[id] * mult, 0.001, "%s, %s in %s" % [what, id, region])
		var late: AmbushContext = _ctx(region)
		late.loud_s_ago = 30.5
		late.cede_s_ago = 121.0
		assert_eq(AmbushRules.open_types(4, late, t), base, "too long ago")


func test_never_the_same_type_twice_and_nothing_open_is_nothing() -> void:
	var t: NightTuning = _t()
	var rng: RandomNumberGenerator = _rng(5)
	var c: AmbushContext = _ctx(&"edge")
	var seen: Dictionary[StringName, bool] = {}
	for i: int in range(3000):
		var id: StringName = AmbushRules.pick_type(4, c, rng, t)
		assert_ne(id, c.last_type)
		assert_ne(id, &"mob", "the Mob is not rolled")
		seen[id] = true
		c.last_type = id
	assert_eq(seen.size(), 6, "every type of the edge comes: all but the Struck and the Mob")
	var alone: AmbushContext = _ctx(&"south")
	alone.last_type = &"brigands"
	assert_eq(AmbushRules.pick_type(1, alone, rng, t), &"", "only the Brigands at Shadow 1")


func test_only_types_narrows() -> void:
	var t: NightTuning = _t().duplicate() as NightTuning
	t.only_types = [&"brigands"]
	assert_eq(AmbushRules.open_types(6, _ctx(&"edge"), t).keys(), [&"brigands"])
	var c: AmbushContext = _ctx(&"core")
	c.status = -1
	assert_eq(AmbushRules.mob_cause(c, NightState.new(), t), &"", "the Mob too")


func test_every_point_has_one_region() -> void:
	var t: NightTuning = _t()
	var known: Dictionary[StringName, int] = {}
	for x: int in range(-HALF_M, HALF_M + 1, 8):
		for z: int in range(-HALF_M, HALF_M + 1, 8):
			var region: StringName = AmbushRules.region_at(Vector2(x, z), t)
			assert_true(t.weights.has(region), "region '%s' at %d %d" % [region, x, z])
			known[region] = 1
	assert_eq(known.size(), 8, "all eight are on the map")


func test_named_places_give_their_regions() -> void:
	var t: NightTuning = _t()
	var places: Dictionary[Vector2, StringName] = {
		Vector2(0, 0): &"core", Vector2(18, 92): &"core", Vector2(0, -38): &"core", Vector2(0, -80): &"core",
		Vector2(-72, 50): &"edge", Vector2(0, 118): &"edge", Vector2(-140, 0): &"edge",
		Vector2(-20, -150): &"graveyard", Vector2(-20, -90): &"graveyard",
		Vector2(0, 196): &"south", Vector2(0, 470): &"south", Vector2(-95, 190): &"south",
		Vector2(296, 288): &"south_east", Vector2(372, 352): &"south_east", Vector2(236, 330): &"south_east",
		Vector2(28, -432): &"north", Vector2(-332, -306): &"north_west", Vector2(292, -268): &"east",
	}
	for p: Vector2 in places:
		assert_eq(AmbushRules.region_at(p, t), places[p], str(p))


func test_consecrated_ground_and_the_village() -> void:
	var t: NightTuning = _t()
	assert_true(AmbushRules.is_consecrated(Vector2(0, -38), t))
	assert_true(AmbushRules.is_consecrated(Vector2(0, -9), t))
	assert_true(AmbushRules.is_consecrated(Vector2(36, -44), t), "the rectory")
	assert_false(AmbushRules.is_consecrated(Vector2(0, -6), t))
	assert_false(AmbushRules.is_consecrated(Vector2(-20, -150), t), "the old graveyard is outside")
	assert_true(AmbushRules.in_village(Vector2(0, 127), t))
	assert_false(AmbushRules.in_village(Vector2(0, 128), t))


func test_the_mob_is_caused_once_a_night_and_rests_two_nights() -> void:
	var t: NightTuning = _t()
	var night: NightState = NightState.new()
	night.key = AmbushRules.night_key(1, 3)
	var c: AmbushContext = AmbushContext.new()
	assert_eq(AmbushRules.mob_cause(c, night, t), &"", "no cause")
	c.status = -1
	assert_eq(AmbushRules.mob_cause(c, night, t), &"status")
	c.xz = Vector2(0, 300)
	assert_eq(AmbushRules.mob_cause(c, night, t), &"", "outside the village")
	c.xz = Vector2.ZERO
	night.mob_key = &"status"
	night.mob_night = night.key
	c.trait_exposed = true
	assert_eq(AmbushRules.mob_cause(c, night, t), &"", "one a night")
	c.trait_exposed = false
	for day: int in [4, 5]:
		night.key = AmbushRules.night_key(1, day)
		assert_eq(AmbushRules.mob_cause(c, night, t), &"", "rests on day %d" % day)
	c.trait_exposed = true
	assert_eq(AmbushRules.mob_cause(c, night, t), &"exposed", "a new cause calls")
	c.evidence_key = &"body:amb_07"
	assert_eq(AmbushRules.mob_cause(c, night, t), &"body:amb_07")
	c.evidence_key = &""
	c.trait_exposed = false
	night.key = AmbushRules.night_key(1, 6)
	assert_eq(AmbushRules.mob_cause(c, night, t), &"status", "rested")
	night.key = AmbushRules.night_key(2, 3)
	assert_eq(AmbushRules.mob_cause(c, night, t), &"status", "a new run")


func test_night_state_round_trips_and_old_saves_load() -> void:
	var gs: GameState = GameState.new()
	gs.night.key = AmbushRules.night_key(2, 5)
	gs.night.count = 3
	gs.night.slots = [700.125, 0.1 + 0.2, 1100.0]
	gs.night.next = 1
	gs.night.last_type = &"brigands"
	gs.night.last_end_s = 750.5
	gs.night.mob_key = &"status"
	gs.night.mob_night = 200004
	gs.night.met = [&"brigands", &"straw"]
	gs.night.packs = [{"alive": 3.0, "refill": -1.0, "place": [10.0, 0.0, -40.0]}]
	var back: GameState = GameState.from_json(gs.to_json())
	assert_eq(back.night.to_dict(), gs.night.to_dict())
	assert_eq(back.to_json(), gs.to_json())
	assert_eq(back.night.slots[1], 0.1 + 0.2)
	assert_eq(back.night.met, gs.night.met)
	var old: Dictionary = GameState.new().to_dict()
	assert_false(old.has("night"), "nothing booked: the save is as before the ambushes")
	var loaded: GameState = GameState.from_dict(old)
	assert_eq(loaded.night.to_dict(), NightState.new().to_dict())
	assert_eq(loaded.night.key, -1)
	assert_eq(loaded.night.mob_night, -1)


func test_which_enemy_is_murder_to_kill() -> void:
	var soul: SoulTuning = load("res://content/rules/soul.tres") as SoulTuning
	var murder: Dictionary[StringName, bool] = {
		&"en_villager": true, &"en_zealot": true, &"en_watchman": true, &"en_dummy": true,
		&"en_brigand": false, &"en_elite_brigand": false, &"en_penitent": false, &"en_cross_bearer": false,
		&"en_revived": false, &"en_elite_revived": false, &"en_struck": false, &"en_elite_struck": false,
		&"en_straw_man": false, &"en_shade": false, &"en_demon": false, &"en_sister": false, &"en_thrall": false,
		&"en_wolf_timber": false, &"en_fodder_proto": false, &"en_elite_proto": false,
	}
	var found: int = 0
	for file: String in DirAccess.get_files_at("res://content/actors"):
		var name: String = file.trim_suffix(".remap")
		if name.begins_with("en_") and name.ends_with(".tres"):
			var id: StringName = StringName(name.get_basename())
			found += 1
			assert_true(murder.has(id), "%s is named here" % id)
	assert_eq(found, murder.size())
	for id: StringName in murder:
		var def: ActorDef = load("res://content/actors/%s.tres" % id) as ActorDef
		var deed: StringName = ModifierRules.murder_deed_for(def, id, soul)
		assert_eq(deed, &"deed_murder" if murder[id] else &"", String(id))
