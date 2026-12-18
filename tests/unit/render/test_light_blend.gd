extends TestCase
## M1-02: the light keys blend continuously (no jumps), the night is ~0.5% of the day, fog values agree.

const KEYS: Array[String] = ["dawn", "day", "afternoon", "dusk", "dusk_end", "night"]

var _keys: Array[LightKey] = []


func before_each() -> void:
	_keys.clear()
	for k: String in KEYS:
		_keys.append(load("res://content/light/lit_%s.tres" % k) as LightKey)
	LightBlend.sort_keys(_keys)


func test_keys_and_layers_load() -> void:
	assert_eq(_keys.size(), 6)
	for name: String in ["lit_w_clear", "lit_w_fog", "lit_w_rain", "lit_w_storm", "lit_s1", "lit_s2", "lit_s3"]:
		assert_not_null(load("res://content/light/%s.tres" % name) as LightKey, name)


func test_visibility_values_of_the_art_direction() -> void:
	var by_id: Dictionary[String, float] = {"dawn": 60.0, "day": 220.0, "dusk": 120.0, "night": 45.0}
	for k: LightKey in _keys:
		var id: String = String(k.id).trim_prefix("lit_")
		if by_id.has(id):
			assert_almost(k.visibility, by_id[id], 0.01, id)
		assert_almost(k.fog_density * k.visibility, 4.0, 0.05, "density agrees with visibility " + id)


func test_moon_is_about_half_a_percent_of_day() -> void:
	var night: LightKey = LightBlend.sample(_keys, 23.0)
	var day: LightKey = LightBlend.sample(_keys, 12.0)
	var ratio: float = night.moon_energy / day.sun_energy
	assert_true(ratio > 0.003 and ratio < 0.009, "moon/day = %f" % ratio)
	assert_almost(night.sun_energy, 0.0, 0.0001)


func test_no_jumps_over_24_hours() -> void:
	# One-minute steps: every blended number moves by a tiny amount, and the wrap at midnight is seamless.
	var prev: LightKey = LightBlend.sample(_keys, 0.0)
	var worst: float = 0.0
	var minutes: int = 24 * 60
	for i: int in range(1, minutes + 1):
		var cur: LightKey = LightBlend.sample(_keys, float(i) / 60.0)
		worst = maxf(worst, absf(cur.sun_energy - prev.sun_energy))
		worst = maxf(worst, absf(cur.ambient_energy - prev.ambient_energy))
		worst = maxf(worst, absf(cur.visibility - prev.visibility) / 220.0)
		worst = maxf(worst, absf(cur.sun_color.r - prev.sun_color.r))
		prev = cur
	assert_true(worst < 0.02, "largest one-minute step %f" % worst)
	assert_almost(LightBlend.sample(_keys, 0.0).visibility, LightBlend.sample(_keys, 24.0).visibility, 0.0001)


func test_phase_plateaus_and_blend_between() -> void:
	assert_almost(LightBlend.sample(_keys, 12.0).visibility, 220.0, 0.01)
	assert_almost(LightBlend.sample(_keys, 2.0).visibility, 45.0, 0.01)
	var mid: float = LightBlend.sample(_keys, 5.0).visibility
	assert_true(mid > 45.0 and mid < 60.5, "dawn blend %f" % mid)


func test_sun_and_moon_paths() -> void:
	var noon: Vector2 = LightBlend.path_angles(12.5, 6.0, 19.0, 90.0, 270.0, 50.0, 3.0)
	assert_true(noon.y > 45.0, "sun high at noon")
	var moon: Vector2 = LightBlend.path_angles(23.0, 18.5, 29.5, 100.0, 255.0, 48.0, 4.0)
	assert_true(moon.y > 30.0, "moon up at 23:00")
	var after_midnight: Vector2 = LightBlend.path_angles(2.0, 18.5, 29.5, 100.0, 255.0, 48.0, 4.0)
	assert_true(after_midnight.y > 30.0, "moon up at 02:00 (path runs past 24)")
