extends TestCase
## P3-84: by day the wet mud keeps a broad shine instead of white sparks, and the crossroads' wheel tracks are not two
## ruled lines. P3-96: by night too the tracks break off and the wet track's sheen lies in patches; the day stays as it
## was. The sums are done here over the same noise as the shaders'.

const GROUND_PATH: String = "res://shaders/inc/master_world.gdshaderinc"
const FLOOR: String = "uniform float mire_day_rough : hint_range(0.0, 1.0) = "
const LEAST_FLOOR: float = 0.45
const RUN_M: float = 30.0
const PUDDLE_PATH: String = "res://shaders/inc/puddle.gdshaderinc"
const NIGHT: String = "float night = 1.0 - day_k;"
const DAY_K: String = "float day_k = smoothstep("
const RIBBONS: int = 6                  # as build() lays them: two passes along each of three roads
const SIDE_K: String = "float side_k = smoothstep(0.0, 0.3, abs(UV.x));"


func test_the_day_has_a_roughness_floor_and_the_night_none() -> void:
	var code: String = FileAccess.get_file_as_string(GROUND_PATH)
	var from: int = code.find(FLOOR)
	assert_true(from >= 0, "the floor is a uniform")
	if from < 0:
		return
	var least: float = code.substr(from + FLOOR.length()).get_slice(";", 0).to_float()
	assert_true(least >= LEAST_FLOOR, "the floor is %.2f" % least)
	var block: int = code.find("if (splat_mode && day_k > 0.0 && (mire > 0.0 || wet > 0.0)) {")
	assert_true(block >= 0, "only by day, on mud or wet ground")
	assert_true(code.find("vec3 turn_x = splat_mode ? dFdx(NORMAL)") >= 0 and code.find("vec3 turn_x") < block,
			"the derivatives are read before the branch")
	var body: String = code.substr(block).get_slice("ROUGHNESS = ", 0)
	assert_true(body.contains("float calm = max(rough, mire_day_rough);"), "a floor, not a new roughness")
	assert_true(body.contains("day_k * (1.0 - puddle));"), "faded out with the day, and never on water")
	assert_true(code.contains("rock_w = bw.b;") and body.contains("wet * clamp(1.0 - cobble_w - rock_w, 0.0, 1.0)"),
			"rock and paving take no floor")


func test_the_rain_rings_sum_the_two_muds_as_the_ground_does() -> void:
	var code: String = FileAccess.get_file_as_string(PUDDLE_PATH)
	assert_true(code.contains("float mire = mix(max(plaza, road.x * (1.0 - yard)), min(plaza + road.x * (1.0 - yard), 1.0), day_k);"),
			"water_at adds them up by day")


func test_the_ribbons_compile_and_wear() -> void:
	var shader: Shader = Shader.new()
	shader.code = CrossroadsRuts.SHADER_CODE
	var names: PackedStringArray = PackedStringArray()
	for u: Dictionary in shader.get_shader_uniform_list():
		names.append(str(u["name"]))
	for uniform_name: String in ["albedo_tex", "mud_col", "groove_col", "crown_col", "gauge_half"]:
		assert_true(names.has(uniform_name), "the ribbon shader compiles with %s" % uniform_name)
	var code: String = CrossroadsRuts.SHADER_CODE
	for line: String in ["vec2 along = vec2(UV.y + COLOR.r * 97.0, step(0.0, UV.x) * 31.7);", SIDE_K,
			"float shore = nz_value(along * 0.6 + 91.0) + (nz_value(vec2(x, UV.y) * 7.0) - 0.5) * 0.22;",
			"float water = smoothstep(0.45, 0.6, groove) * smoothstep(0.6, 0.63, shore) * smoothstep(0.2, 0.6, kept) * damp * edge * COLOR.a;",
			"mix(1.0, 0.55 + 1.2 * nz_value(along * 0.8 + 29.0), side_k)",
			"smoothstep(0.3, 0.68, nz_fbm2(along * 0.45 + 11.0)) * (0.5 + 0.8 * nz_value(along * 2.0 + 3.0)), side_k)",
			"float damp = wet * day_k;", "mix(groove_col, mud_col, damp)", "mix(1.0, 0.4, damp)"]:
		assert_true(code.contains(line), "crossroads_ruts.gd: %s" % line)


func test_noon_is_day_and_only_the_night_gets_the_mud_on_the_strip() -> void:
	var code: String = CrossroadsRuts.SHADER_CODE
	assert_true(code.contains(NIGHT), "night is what day is not")
	assert_true(code.contains("float worn = max(creep, patchy * night_patch) * night_worn * night * edge * COLOR.a * (1.0 - groove * kept);"),
			"the creeping mud is the night's")
	assert_true(code.contains("col = mix(col, vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), night);"), "the grey earth is the night's")
	var from: int = code.find(DAY_K)
	assert_true(from >= 0, "the day's rule")
	if from < 0:
		return
	# "smoothstep(a, b, g_time_of_day) * (1.0 - smoothstep(c, d, g_time_of_day));"
	var rule: String = code.substr(from + DAY_K.length()).get_slice(";", 0)
	var rise: PackedStringArray = rule.get_slice(", g_time_of_day", 0).split(",")
	var fall: PackedStringArray = rule.get_slice("smoothstep(", 1).get_slice(", g_time_of_day", 0).split(",")
	assert_true(rise.size() == 2 and fall.size() == 2, "the day's hours")
	if rise.size() != 2 or fall.size() != 2:
		return
	for hour: float in [12.0, 23.0] as Array[float]:
		var day_k: float = smoothstep(rise[0].to_float(), rise[1].to_float(), hour) * (1.0 - smoothstep(fall[0].to_float(), fall[1].to_float(), hour))
		assert_eq(day_k, 1.0 if hour == 12.0 else 0.0, "day_k at %.0f h" % hour)
		assert_eq(1.0 - day_k, 0.0 if hour == 12.0 else 1.0, "night at %.0f h" % hour)


func test_by_night_the_tracks_break_off() -> void:
	var code: String = CrossroadsRuts.SHADER_CODE
	assert_true(code.contains(NIGHT), "night is what day is not")
	assert_true(code.contains("kept *= 1.0 - night_break * night * side_k * smoothstep(0.5, 0.72, nz_value(along * night_break_freq + 37.0));"),
			"the tracks break off by night")
	var share: float = _uniform(code, "uniform float night_break : hint_range(0.0, 1.0) = ")
	var freq: float = _uniform(code, "uniform float night_break_freq = ")
	assert_true(share >= 0.4 and freq > 0.0, "a break takes %.2f of the track" % share)
	for ribbon: int in range(RIBBONS):
		var offset: float = roundf(fposmod(float(ribbon) * 0.381966, 1.0) * 255.0) / 255.0 * 97.0
		for side: float in [0.0, 31.7] as Array[float]:
			var broken: float = 0.0
			var whole: float = 0.0
			var run: float = 0.0
			while run <= RUN_M:
				var cut: float = smoothstep(0.5, 0.72, _value(Vector2(run + offset, side) * freq + Vector2(37.0, 37.0)))
				broken = maxf(broken, cut)
				whole = maxf(whole, 1.0 - cut)
				run += 0.1
			assert_true(broken > 0.9 and whole > 0.9, "offset %.1f side %.1f: it breaks and comes back" % [offset, side])


func test_by_night_the_wet_sheen_lies_in_patches_and_by_day_as_it_was() -> void:
	var code: String = FileAccess.get_file_as_string(GROUND_PATH)
	assert_true(code.contains("sheen_k *= mix(min(mix(1.0, patches, night_sheen_break), 1.0), 1.0, day_k);"),
			"never stronger than the band was, and untouched by day")
	var share: float = _uniform(code, "uniform float night_sheen_break : hint_range(0.0, 1.0) = ")
	var freq: float = _uniform(code, "uniform float night_sheen_patch_freq = ")
	var grain: float = _uniform(code, "uniform float night_sheen_grain_freq = ")
	assert_true(share > 0.0 and freq > 0.0 and grain > 0.0, "the sheen breaks")
	assert_true(code.contains("if (day_k < 1.0 && sheen_k > 0.0) {"), "read only where there is a night sheen")
	var head: String = "uniform vec2 night_sheen_patch = vec2("
	var from: int = code.find(head)
	assert_true(from >= 0, "the patches' levels are a uniform")
	if from < 0:
		return
	var levels: PackedStringArray = code.substr(from + head.length()).get_slice(")", 0).split(",")
	var least: float = 10.0
	var most: float = 0.0
	var run: float = 0.0
	while run <= RUN_M:
		var at: Vector2 = Vector2(0.3, run) * freq + Vector2(71.0, 71.0)
		var fbm: float = _value(at) * 0.62 + _value(at * 2.13 + Vector2(7.7, 3.1)) * 0.38
		var patches: float = smoothstep(levels[0].to_float(), levels[1].to_float(), fbm) * (0.5 + _value(Vector2(0.3, run) * grain))
		var factor: float = minf(lerpf(1.0, patches, share), 1.0)
		least = minf(least, factor)
		most = maxf(most, factor)
		run += 0.1
	assert_true(least < 0.3 and most > 0.95, "along %.0f m of rut the sheen is between %.2f and %.2f" % [RUN_M, least, most])


func _uniform(code: String, head: String) -> float:
	var from: int = code.find(head)
	return 0.0 if from < 0 else code.substr(from + head.length()).get_slice(";", 0).to_float()


func test_each_side_of_every_ribbon_wears_and_comes_back() -> void:
	for ribbon: int in range(RIBBONS):
		# as build() writes it into the 8-bit vertex colour
		var own: float = roundf(fposmod(float(ribbon) * 0.381966, 1.0) * 255.0) / 255.0
		_check_ribbon(own * 97.0)


func _check_ribbon(offset: float) -> void:
	for side: float in [0.0, 31.7] as Array[float]:
		var least: float = 10.0
		var most: float = 0.0
		var least_width: float = 10.0
		var most_width: float = 0.0
		var run: float = 0.0
		while run <= RUN_M:
			var along: Vector2 = Vector2(run + offset, side)
			var kept: float = _kept(along, 1.0)
			var width: float = 0.55 + 1.2 * _value(along * 0.8 + Vector2(29.0, 29.0))
			least = minf(least, kept)
			most = maxf(most, kept)
			least_width = minf(least_width, width)
			most_width = maxf(most_width, width)
			run += 0.1
		assert_true(least < 0.1 and most > 0.6, "offset %.1f side %.1f: the track is between %.2f and %.2f" % [offset, side, least, most])
		assert_true(most_width > 1.5 * least_width, "offset %.1f side %.1f: the groove swells and thins" % [offset, side])


func _kept(along: Vector2, side_k: float) -> float:
	var at: Vector2 = along * 0.45 + Vector2(11.0, 11.0)
	var fbm: float = _value(at) * 0.62 + _value(at * 2.13 + Vector2(7.7, 3.1)) * 0.38
	return lerpf(1.0, smoothstep(0.3, 0.68, fbm) * (0.5 + 0.8 * _value(along * 2.0 + Vector2(3.0, 3.0))), side_k)


# noise.gdshaderinc: nz_value without the lattice texture.
func _value(p: Vector2) -> float:
	var i: Vector2 = p.floor()
	var f: Vector2 = p - i
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	var top: float = lerpf(_hash(i), _hash(i + Vector2(1.0, 0.0)), f.x)
	return lerpf(top, lerpf(_hash(i + Vector2(0.0, 1.0)), _hash(i + Vector2(1.0, 1.0)), f.x), f.y)


func _hash(p: Vector2) -> float:
	var x: float = fposmod(p.x * 0.1031, 1.0)
	var y: float = fposmod(p.y * 0.1031, 1.0)
	var z: float = x
	var d: float = x * (y + 33.33) + y * (z + 33.33) + z * (x + 33.33)
	return fposmod((x + d + y + d) * (z + d), 1.0)
