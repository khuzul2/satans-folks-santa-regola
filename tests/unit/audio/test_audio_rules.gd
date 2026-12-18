extends TestCase
## M1-14b: the pure audio decisions (layer levels, drone stacking, variant pick).

var _t: AudioTuning = load(AudioTuning.PATH) as AudioTuning


func _on(targets: Dictionary[StringName, float]) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in targets:
		if targets[id] > _t.silent_db + 0.5:
			out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))   # StringName's own < is not alphabetical
	return out


func test_day_clear_has_forest_and_birds_no_crickets() -> void:
	var on: Array[StringName] = _on(AudioRules.bed_targets(_t, Enums.Phase.DAY, Enums.Weather.CLEAR, false))
	assert_true(on.has(&"cue_bed_forest_day"))
	assert_true(on.has(&"cue_bed_birds_day"))
	assert_false(on.has(&"cue_bed_night_crickets"))


func test_night_has_crickets_and_wind() -> void:
	var on: Array[StringName] = _on(AudioRules.bed_targets(_t, Enums.Phase.NIGHT, Enums.Weather.CLEAR, false))
	assert_eq(on, [&"cue_bed_night_crickets", &"cue_bed_wind"] as Array[StringName])


func test_rain_roof_versus_ground() -> void:
	var out: Dictionary[StringName, float] = AudioRules.bed_targets(_t, Enums.Phase.DAY, Enums.Weather.RAIN, false)
	assert_true(out[&"cue_bed_rain_ground"] > _t.silent_db)
	assert_eq(out[&"cue_bed_rain_roof"], _t.silent_db)
	var inside: Dictionary[StringName, float] = AudioRules.bed_targets(_t, Enums.Phase.DAY, Enums.Weather.RAIN, true)
	assert_true(inside[&"cue_bed_rain_roof"] > _t.silent_db)
	assert_eq(inside[&"cue_bed_rain_ground"], _t.silent_db)
	assert_true(inside[&"cue_bed_forest_day"] < out[&"cue_bed_forest_day"], "walls muffle the forest")


func test_storm_adds_storm_bed_and_cuts_base() -> void:
	var clear: Dictionary[StringName, float] = AudioRules.bed_targets(_t, Enums.Phase.DUSK, Enums.Weather.CLEAR, false)
	var storm: Dictionary[StringName, float] = AudioRules.bed_targets(_t, Enums.Phase.DUSK, Enums.Weather.STORM, false)
	assert_true(storm[&"cue_bed_storm"] > _t.silent_db)
	assert_true(storm[&"cue_bed_outdoor_dusk"] < clear[&"cue_bed_outdoor_dusk"])


func test_drone_stacks_one_to_shadow() -> void:
	for s: int in range(1, 7):
		var d: Dictionary[StringName, float] = AudioRules.drone_targets(_t, s)
		var power: float = 0.0
		for i: int in range(1, 7):
			var db: float = d[AudioRules.drone_id(i)]
			if i <= s:
				power += pow(10.0, db / 10.0)
			else:
				assert_eq(db, _t.silent_db, "stem %d silent at Shadow %d" % [i, s])
		assert_almost(10.0 * log(power) / log(10.0), _t.drone_sum_db, 0.01, "stack sum at Shadow %d" % s)
		assert_eq(d[AudioRules.RUMBLE] > _t.silent_db, s >= _t.rumble_min_shadow)


func test_drone_never_below_shadow_one() -> void:
	var d: Dictionary[StringName, float] = AudioRules.drone_targets(_t, 0)
	assert_true(d[&"cue_drone_1"] > _t.silent_db)
	assert_eq(d[&"cue_drone_2"], _t.silent_db)


func test_pick_no_repeat_covers_all_and_never_repeats() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var last: int = -1
	var seen: Dictionary[int, bool] = {}
	for i: int in range(500):
		var idx: int = AudioRules.pick_no_repeat(4, last, rng)
		assert_true(idx >= 0 and idx < 4)
		assert_ne(idx, last)
		seen[idx] = true
		last = idx
	assert_eq(seen.size(), 4)
	assert_eq(AudioRules.pick_no_repeat(1, 0, rng), 0)


func test_accents() -> void:
	assert_eq(AudioRules.accent_cue(Enums.Phase.DAY, Enums.Weather.CLEAR, false), &"cue_crow")
	assert_eq(AudioRules.accent_cue(Enums.Phase.NIGHT, Enums.Weather.CLEAR, false), &"cue_dog_bark")
	assert_eq(AudioRules.accent_cue(Enums.Phase.DAY, Enums.Weather.RAIN, false), &"")
	assert_eq(AudioRules.accent_cue(Enums.Phase.DAY, Enums.Weather.CLEAR, true), &"")
