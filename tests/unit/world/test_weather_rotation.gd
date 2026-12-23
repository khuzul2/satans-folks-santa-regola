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


func test_shares_over_many_seeds() -> void:
	var s: Array[float] = _shares()
	print("[WEATHER] clear=%.3f fog=%.3f rain=%.3f storm=%.3f drizzle=%.3f" % [s[0], s[1], s[2], s[3], s[4]])
	assert_almost(s[Enums.Weather.CLEAR], 0.25, TOLERANCE, "plain overcast")
	assert_almost(s[Enums.Weather.FOG], 0.30, TOLERANCE, "fog")
	assert_almost(s[Enums.Weather.RAIN] + s[Enums.Weather.STORM] + s[Enums.Weather.DRIZZLE], 0.45, TOLERANCE, "wet")
	assert_true(s[Enums.Weather.DRIZZLE] > 0.1, "drizzle is a normal weather")
	assert_true(s[Enums.Weather.STORM] <= STORM_MAX + TOLERANCE, "storm no more frequent than before: %f" % s[3])
	assert_true(s[Enums.Weather.RAIN] + s[Enums.Weather.STORM] <= WASHING_MAX, "washing rain no more frequent than before")


## Against the even draw the game had before drizzle: clear, fog and storm spells stay where they were, so no seed gets a
## storm or a washing rain it did not have.
func test_only_rain_spells_change() -> void:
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
			if before[i] != Enums.Weather.RAIN:
				assert_eq(now, before[i], "seed %d spell %d" % [seed_value, i])
			else:
				assert_true(now in [Enums.Weather.RAIN, Enums.Weather.DRIZZLE, Enums.Weather.FOG], "seed %d spell %d: %d" % [seed_value, i, now])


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
