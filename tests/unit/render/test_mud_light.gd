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


## The approved nights: a road outside the square keeps its gloss, its flat face and no relief of mud.
func test_a_road_by_night_takes_no_gloss_or_relief_of_the_mud() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/master_world.gdshader")
	for line: String in ["float road_night = road_w * (1.0 - day_k) * (1.0 - smoothstep(0.1, 0.6, plaza_mud));",
			"mire * 0.8 * mire_act * (1.0 - road_night)", "mix(0.25 * (2.0 - mire), 0.5, road_night)",
			"mire_relief * mire_act * (1.0 - road_k * (1.0 - day_k) * (1.0 - smoothstep(0.1, 0.6, plaza_mud)));"]:
		assert_true(code.contains(line), line)


## Every shader, and the turf field, tells day from night alike.
func test_the_day_begins_and_ends_alike_everywhere() -> void:
	var formula: RegEx = RegEx.create_from_string(
			"^smoothstep\\(5\\.2, 7\\.5, (\\w+)\\) \\* \\(1\\.0 - smoothstep\\(18\\.0, 20\\.0, (\\w+)\\)\\)$")
	var declared: RegEx = RegEx.create_from_string("float day_k = ([^;]+);")
	var found: int = 0
	var paths: PackedStringArray = PackedStringArray()
	for folder: String in ["res://shaders", "res://shaders/inc", "res://src/world/weather", "res://src/render"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gdshader") or file.ends_with(".gdshaderinc"):
				paths.append(folder.path_join(file))
	for path: String in paths:
		for hit: RegExMatch in declared.search_all(FileAccess.get_file_as_string(path)):
			var said: String = hit.get_string(1)
			found += 1
			assert_true(said == "mud_day_k(g_time_of_day)" or formula.search(said) != null, "%s: %s" % [path, said])
	assert_true(found >= 6, "found %d" % found)
	var shared: String = FileAccess.get_file_as_string("res://shaders/inc/road_map.gdshaderinc")
	assert_true(shared.contains("return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(18.0, 20.0, hour));"))
	assert_almost(GrassField.TURF_DAY_FROM_H, 5.2, 0.001)
	assert_almost(GrassField.TURF_DAY_TO_H, 20.0, 0.001)
