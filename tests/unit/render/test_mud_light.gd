extends TestCase
## MOOD-6: the drizzle lightens nothing of the night air, and the ground, the rain rings and the far ground read the road
## in one place.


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


func test_the_mud_reads_the_road_in_one_place() -> void:
	var map: String = FileAccess.get_file_as_string("res://shaders/inc/road_map.gdshaderinc")
	assert_true(map.contains("uniform sampler2D ground_ctl") and map.contains("uniform sampler2D road_mud"))
	for path: String in ["res://shaders/master_world.gdshader", "res://shaders/far_terrain.gdshader",
			"res://shaders/inc/puddle.gdshaderinc"]:
		var code: String = FileAccess.get_file_as_string(path)
		assert_false(code.contains("uniform sampler2D ground_ctl"), path)
		assert_false(code.contains("(ground_ctl,"), "%s asks road_texel" % path)
		assert_true(code.contains("road_texel("), path)
