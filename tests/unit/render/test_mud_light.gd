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


func test_rain_is_lighter_by_day_only() -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.new()
	env.tuning = load(WorldEnvironmentController.TUNING_PATH)
	var day: float = env.tuning.rain_day_ambient_mul
	assert_true(day > 1.0)
	assert_almost(env.rain_ambient_mul(12.0), 1.0, 0.0001, "no rain, no lift")
	env.set("_weather_from", Enums.Weather.RAIN)
	env.set("_weather_to", Enums.Weather.RAIN)
	env.set("_weather_t", 1.0)
	assert_almost(env.rain_ambient_mul(12.0), day, 0.0001)
	assert_almost(env.drizzle_ambient_mul(12.0), 1.0, 0.0001, "rain is not drizzle")
	for hour: float in [23.0, 0.0, 3.0]:
		assert_almost(env.rain_ambient_mul(hour), 1.0, 0.0001, "the night is the rain night at %.0f" % hour)
	env.free()


## By day the eye opens up outdoors, most in rain, whose light comes from the whole sky; dawn, dusk and night keep their own.
func test_the_day_is_brighter_to_the_eye_outdoors() -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.new()
	env.tuning = load(WorldEnvironmentController.TUNING_PATH)
	env.set("_weather_t", 1.0)
	for weather: Enums.Weather in [Enums.Weather.CLEAR, Enums.Weather.FOG, Enums.Weather.RAIN, Enums.Weather.STORM, Enums.Weather.DRIZZLE]:
		env.set("_weather_from", weather)
		env.set("_weather_to", weather)
		assert_almost(env.day_exposure(12.0), env.tuning.day_exposure[weather], 0.0001, "noon in weather %d" % weather)
		assert_true(env.day_exposure(12.0) > 1.0)
		for hour: float in [18.5, 23.0, 0.0, 3.0, 6.0]:
			assert_almost(env.day_exposure(hour), 1.0, 0.0001, "the approved light at %.1f" % hour)
			if weather != Enums.Weather.RAIN:
				assert_almost(env.rain_sky_mul(hour), 1.0, 0.0001)
	env.set("_weather_from", Enums.Weather.RAIN)
	env.set("_weather_to", Enums.Weather.RAIN)
	assert_almost(env.rain_sky_mul(12.0), env.tuning.rain_day_sky_mul, 0.0001)
	assert_almost(env.rain_sky_mul(23.0), 1.0, 0.0001, "the approved rain night")
	env.free()


func test_the_mud_reads_the_road_in_one_place() -> void:
	var map: String = FileAccess.get_file_as_string("res://shaders/inc/road_map.gdshaderinc")
	assert_true(map.contains("uniform sampler2D ground_ctl") and map.contains("uniform sampler2D road_mud"))
	for path: String in ["res://shaders/inc/master_world.gdshaderinc", "res://shaders/far_terrain.gdshader",
			"res://shaders/inc/puddle.gdshaderinc"]:
		var code: String = FileAccess.get_file_as_string(path)
		assert_false(code.contains("uniform sampler2D ground_ctl"), path)
		assert_false(code.contains("(ground_ctl,"), "%s asks road_texel" % path)
		assert_true(code.contains("road_texel("), path)


## The approved nights: a road outside the square keeps its gloss, its flat face and no relief of mud.
func test_a_road_by_night_takes_no_gloss_or_relief_of_the_mud() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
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
	assert_true(FileAccess.get_file_as_string("res://shaders/inc/road_map.gdshaderinc").contains('#include "res://shaders/inc/day_k.gdshaderinc"'))
	var shared: String = FileAccess.get_file_as_string("res://shaders/inc/day_k.gdshaderinc")
	assert_true(shared.contains("return smoothstep(5.2, 7.5, hour) * (1.0 - smoothstep(18.0, 20.0, hour));"))
	assert_almost(GrassField.TURF_DAY_FROM_H, 5.2, 0.001)
	assert_almost(GrassField.TURF_DAY_TO_H, 20.0, 0.001)


## MOOD-6: a pool that spills into the stone-mud transition (mire .3 to .5) keeps its share of the sky by day. Below .5
## it used to get 16 % of the ground's colour and no reflection: a black hole.
func test_no_pool_between_stone_and_mud_lies_without_sky() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	for mire: float in [0.31, 0.4, 0.49, 0.6]:
		for day_k: float in [0.05, 0.5, 1.0]:
			var muddy: float = smoothstep(0.3, 0.7, mire)
			assert_true(muddy > 0.0, "a pool can lie here")
			var here: bool = _rhs(code, "bool mud_water_here = ", {"mire": mire, "day_k": day_k, "pool": muddy, "jointed": 0.0})
			assert_true(here, "mire %.2f at day_k %.2f mirrors the sky" % [mire, day_k])
	assert_true(code.contains("if (mud_water_here && puddle > 0.0) {"), "the sky is drawn by that rule")
	assert_true(code.contains("mix(puddle_body, mire_water_body, float(mud_water_here)), day_k)"), "and the body by the same")
	assert_true(code.contains("float muddy = max(smoothstep(0.3, 0.7, mire), day_k * smoothstep(0.15, 0.38, mire));"))


## MOOD-6: the day's water and stone changes all vanish at day_k 0, where the nights were approved.
func test_the_days_water_leaves_the_night_alone() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	var night: Dictionary = {"day_k": 0.0, "cobble_w": 1.0, "mire": 0.4, "yard_k": 1.0, "pool": 1.0, "jointed": 0.0,
			"hollow": 0.0, "level": 0.6, "shore": 0.009, "cart_rut": 0.4, "cart_fray": 0.9, "g_wetness": 1.0,
			"mire_shore_day": 0.022, "square_stone_darken": 0.55, "yard_stone_darken": 0.4}
	var paved: float = _rhs(code, "float paved = ", night)
	var mud_here: bool = _rhs(code, "bool mud_water_here = ", night)
	var creep: float = _rhs(code, "float creep = ", night)
	assert_almost(paved, 0.0, 0.00001, "the rain puddles stay as they were")
	assert_false(mud_here, "below .5 the night's water is as before")
	assert_almost(creep, 0.0, 0.00001)
	assert_true(code.contains("* cobble_w * day_k * up * puddle_amount * wet_gate;"), "no joint water by night")
	assert_true(code.contains("max(max(0.006, fwidth(hollow) * 0.7), mire_shore_day * day_k);"), "the night's shore")
	assert_true(code.contains("smoothstep(level - mix(0.012, shore + 0.006, day_k), level - shore, hollow)"), "its lip")
	assert_true(code.contains("low_ground + mix(cart_rut, cart_fray, day_k) * mire_rut_water"), "its ruts")
	assert_true(code.contains("day_ground + (day_k > 0.0 ? cart_fray : cart_rut) * mire_rut_water"))
	assert_true(code.contains("float by_track = day_k > 0.0 ? mud_by_track(v_world_pos.xz, track_frame) : 0.0;"), "no tracks by night")
	assert_true(code.contains("float low_ground = mix(night_ground, day_ground, day_k);"))
	assert_true(code.contains("yard_stone_darken, min(2.0 * yard_k, 1.0)) * day_k * cobble_w;"))
	assert_true(code.contains("- yard_day_darken * day_k) * cobble_w * yard_k;"))
	assert_true(code.contains("mix(mix(wet_albedo_day, mire_wet_albedo_day, mire), 1.0, cobble_w), day_k), wet);"), "night wet: one half")
	assert_true(code.contains("* (1.0 - cobble_w * day_k), mix(puddle, smoothstep(0.0, 0.5, puddle), day_k));"), "night: flat where wet")
	assert_true(code.contains("rough = mix(rough, puddle_roughness, puddle * (1.0 - day_k));"), "night gloss")
	assert_true(code.contains("* day_k * smoothstep(0.7, 0.95, cobble_w);") and code.contains("albedo *= 1.0 + paving_dusk_lift * low_light;"), "no dusk lift by night")
	assert_true(code.contains("if (cobble_w * day_k * wet > 0.0) {"), "no paving sheen by night")


## The right side of a shader declaration, worked out with the given values.
func _rhs(code: String, head: String, values: Dictionary) -> Variant:
	var from: int = code.find(head)
	assert_true(from >= 0, head)
	var line: String = code.substr(from + head.length(), code.find(";", from) - from - head.length()).replace("mix(", "lerp(")
	var names: PackedStringArray = PackedStringArray()
	var given: Array = []
	for key: String in values:
		names.append(key)
		given.append(values[key])
	var formula: Expression = Expression.new()
	assert_eq(formula.parse(line, names), OK, line)
	var out: Variant = formula.execute(given)
	assert_false(formula.has_execute_failed(), line)
	return out
