extends TestCase
## MOOD-6: rain and mud as the normal day. The seeded rotation's shares, what it may not exceed, the drizzle's sound and
## old saves. Measured before this change (an even draw over four): clear, fog, rain and storm 25 % each, so a storm took
## 25 % of the time and washing rain (rain and storm) 50 %.

const SEEDS: int = 400
const DRAWS: int = 100
const TOLERANCE: float = 0.012
const STORM_MAX: float = 0.25
const WASHING_MAX: float = 0.50


func _shares() -> Array[float]:
	var counts: Array[int] = [0, 0, 0, 0, 0]
	for seed_value: int in range(1, SEEDS + 1):
		Game.new_game(seed_value)
		var rng: RandomNumberGenerator = Rng.stream(Clock.WEATHER_STREAM)
		for i: int in DRAWS:
			counts[int(Clock._draw_weather(rng))] += 1
	var out: Array[float] = []
	for c: int in counts:
		out.append(float(c) / float(SEEDS * DRAWS))
	return out


func _wanted() -> PackedInt32Array:
	var t: ClockTuning = Clock.tuning
	return PackedInt32Array([t.share_clear, t.share_fog, t.share_rain, t.share_storm, t.share_drizzle])


func test_shares_over_many_seeds() -> void:
	var s: Array[float] = _shares()
	var w: PackedInt32Array = _wanted()
	print("[WEATHER] clear=%.3f fog=%.3f rain=%.3f storm=%.3f drizzle=%.3f" % [s[0], s[1], s[2], s[3], s[4]])
	assert_eq(w[0] + w[1] + w[2] + w[3] + w[4], 100, "the shares add up")
	for kind: int in 5:
		assert_almost(s[kind], float(w[kind]) / 100.0, TOLERANCE, "share of weather %d" % kind)
	assert_true(s[Enums.Weather.DRIZZLE] > 0.1, "drizzle is a normal weather")
	assert_true(s[Enums.Weather.STORM] <= STORM_MAX + TOLERANCE, "storm no more frequent than before: %f" % s[3])
	assert_true(s[Enums.Weather.RAIN] + s[Enums.Weather.STORM] <= WASHING_MAX, "washing rain no more frequent than before")


## Against the even draw the game had before drizzle: no seed gets a washing rain or a storm where it had none, and a clear
## or fog spell stays what it was (while their shares are not below 25).
func test_each_draw_washes_only_where_the_first_rotation_did() -> void:
	for seed_value: int in range(1, 101):
		Game.new_game(seed_value)
		var rng: RandomNumberGenerator = Rng.stream(Clock.WEATHER_STREAM)
		var state: int = rng.state
		var before: Array[int] = []
		for i: int in 20:
			before.append(rng.randi_range(0, 3))
			rng.randf()
		rng.state = state
		for i: int in 20:
			var now: int = int(Clock._draw_weather(rng))
			rng.randf()
			var where: String = "seed %d spell %d: %d -> %d" % [seed_value, i, before[i], now]
			if before[i] == Enums.Weather.CLEAR or before[i] == Enums.Weather.FOG:
				assert_eq(now, before[i], where)
			elif now == Enums.Weather.STORM:
				assert_eq(before[i], int(Enums.Weather.STORM), where)
			elif now == Enums.Weather.RAIN:
				assert_eq(before[i], int(Enums.Weather.RAIN), where)


func _set_shares(v: PackedInt32Array) -> void:
	var t: ClockTuning = Clock.tuning
	t.share_clear = v[0]
	t.share_fog = v[1]
	t.share_rain = v[2]
	t.share_storm = v[3]
	t.share_drizzle = v[4]


func test_the_old_shares_give_the_old_rotation_back() -> void:
	var kept: PackedInt32Array = _wanted()
	_set_shares(PackedInt32Array([25, 25, 25, 25, 0]))
	var table: PackedInt32Array = Clock.weather_table()
	_set_shares(kept)
	for i: int in 100:
		@warning_ignore("integer_division")
		var kind: int = i / 25
		assert_eq(table[i], kind, "place %d" % i)


func _washing() -> Vector2:
	var t: ClockTuning = Clock.tuning
	var wet_s: float = 0.0
	var all_s: float = 0.0
	var rains: int = 0
	for seed_value: int in range(1, SEEDS + 1):
		Game.new_game(seed_value)
		var rng: RandomNumberGenerator = Rng.stream(Clock.WEATHER_STREAM)
		var washing: bool = false
		for i: int in DRAWS:
			var w: Enums.Weather = Clock._draw_weather(rng)
			var dur: float = rng.randf_range(t.weather_min_real_s, t.weather_max_real_s)
			all_s += dur
			var now: bool = w == Enums.Weather.RAIN or w == Enums.Weather.STORM
			if now:
				wet_s += dur
				if not washing:
					rains += 1
			washing = now
	return Vector2(wet_s / all_s, float(rains) / (all_s / t.cycle_real_s))


func test_rain_costs_less_often_than_before() -> void:
	var now: Vector2 = _washing()
	var kept: PackedInt32Array = _wanted()
	_set_shares(PackedInt32Array([25, 25, 25, 25, 0]))
	var before: Vector2 = _washing()
	_set_shares(kept)
	print("[WEATHER] washing rain: share of time %.3f -> %.3f, rains per game day %.2f -> %.2f" % [before.x, now.x, before.y, now.y])
	assert_true(now.x < before.x, "less of the time")
	assert_true(now.y < before.y, "less often")


func test_shares_short_of_a_hundred_leave_no_empty_place() -> void:
	var kept: PackedInt32Array = _wanted()
	_set_shares(PackedInt32Array([10, 10, 10, 10, 10]))
	var table: PackedInt32Array = Clock.weather_table()
	_set_shares(kept)
	for i: int in table.size():
		assert_true(table[i] >= 0, "place %d holds a weather" % i)


func test_same_seed_same_weather() -> void:
	var runs: Array[Array] = []
	for run: int in 2:
		Game.new_game(4711)
		var seen: Array[int] = []
		for i: int in 40:
			Game.state.time.weather_until = 0.0
			Clock.advance(1.0)
			seen.append(int(Game.state.time.weather))
		runs.append(seen)
	assert_eq(runs[0], runs[1])
	assert_true(runs[0].has(int(Enums.Weather.DRIZZLE)), "the rotation reaches drizzle")


func test_an_old_save_with_every_earlier_weather_loads_and_continues() -> void:
	# the numbers saves hold: 0 clear, 1 fog, 2 rain, 3 storm
	for old: int in 4:
		Game.new_game(9)
		Clock.set_hour(9.0)
		var saved: Dictionary = Game.state.time.to_dict()
		saved["weather"] = old
		saved["weather_until"] = Clock.absolute_hours() + 1.0
		Game.state.time = TimeState.from_dict(saved)
		Clock.advance(1.0)
		assert_eq(int(Game.state.time.weather), old, "the saved spell goes on")
		Clock.set_hour(11.5)
		var w: int = int(Game.state.time.weather)
		assert_true(w >= 0 and w < Enums.Weather.size(), "and the rotation goes on: %d" % w)
		assert_true(Game.state.time.weather_until > Clock.absolute_hours())


func test_drizzle_sounds_like_an_overcast_day_with_soft_rain() -> void:
	var t: AudioTuning = load("res://content/audio/audio_tuning.tres") as AudioTuning
	var dry: Dictionary[StringName, float] = AudioRules.bed_targets(t, Enums.Phase.DAY, Enums.Weather.CLEAR, false)
	var soft: Dictionary[StringName, float] = AudioRules.bed_targets(t, Enums.Phase.DAY, Enums.Weather.DRIZZLE, false)
	var rain: Dictionary[StringName, float] = AudioRules.bed_targets(t, Enums.Phase.DAY, Enums.Weather.RAIN, false)
	for id: StringName in dry:
		if id != AudioRules.RAIN_GROUND:
			assert_eq(soft[id], dry[id], "as overcast: %s" % id)
	assert_true(soft[AudioRules.RAIN_GROUND] > t.silent_db, "rain is heard")
	assert_true(soft[AudioRules.RAIN_GROUND] < rain[AudioRules.RAIN_GROUND] - 6.0, "softer than rain")
	assert_eq(AudioRules.accent_cue(Enums.Phase.DAY, Enums.Weather.DRIZZLE, false), &"cue_crow", "crows as on any overcast day")
