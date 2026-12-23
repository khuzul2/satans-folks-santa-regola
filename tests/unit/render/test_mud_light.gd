extends TestCase
## MOOD-6: what the drizzle and the mud do to the light: nothing to the night air in a drizzle, and the far ground takes
## the same night gains as the near.


func test_a_drizzle_is_lighter_by_day_only() -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.new()
	env.tuning = load(WorldEnvironmentController.TUNING_PATH)
	var day: float = env.tuning.drizzle_day_ambient_mul
	assert_true(day > 1.0)
	assert_almost(env.drizzle_ambient_mul(12.0), 1.0, 0.0001, "no drizzle, no lift")
	env.set("_weather_from", Enums.Weather.DRIZZLE)
	env.set("_weather_to", Enums.Weather.DRIZZLE)
	env.set("_weather_t", 1.0)
	assert_almost(env.drizzle_ambient_mul(12.0), day, 0.0001)
	for hour: float in [23.0, 0.0, 3.0]:
		assert_almost(env.drizzle_ambient_mul(hour), 1.0, 0.0001, "the night is the overcast night at %.0f" % hour)
	env.free()


func test_near_and_far_ground_share_the_night_gains() -> void:
	var near: String = FileAccess.get_file_as_string("res://shaders/master_world.gdshader")
	var far: String = FileAccess.get_file_as_string("res://shaders/far_terrain.gdshader")
	var tone: String = FileAccess.get_file_as_string("res://shaders/inc/mud_tone.gdshaderinc")
	for gain: String in ["road_night_gain", "road_night_rain_gain", "mire_night_rain_gain"]:
		assert_true(tone.contains("uniform float %s" % gain), "%s is declared once, in the include" % gain)
		for code: String in [near, far]:
			assert_false(code.contains("uniform float %s" % gain))
			assert_true(code.contains(gain), "%s is used near and far" % gain)
