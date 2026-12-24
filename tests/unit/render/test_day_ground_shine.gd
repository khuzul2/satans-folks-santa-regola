extends TestCase
## P3-84: by day the wet mud keeps a broad shine instead of white sparks, and the crossroads' wheel tracks are not two
## ruled lines. Both rules hold by day only: the nights are approved as they were. The ribbons' sums are done here over
## the same noise as the shader's.

const GROUND_PATH: String = "res://shaders/master_world.gdshader"
const FLOOR: String = "uniform float mire_day_rough : hint_range(0.0, 1.0) = "
const LEAST_FLOOR: float = 0.45
const RUN_M: float = 30.0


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


func test_the_ribbons_compile_and_wear_by_day_only() -> void:
	var shader: Shader = Shader.new()
	shader.code = CrossroadsRuts.SHADER_CODE
	assert_true(shader.get_shader_uniform_list().size() >= 5, "the ribbon shader compiles")
	var code: String = CrossroadsRuts.SHADER_CODE
	for line: String in ["vec2 along = vec2(UV.y + COLOR.r * 97.0, step(0.0, UV.x) * 31.7);",
			"float side_k = smoothstep(0.0, 0.3, abs(UV.x)) * day_k;",
			"mix(1.0, 0.55 + 1.2 * nz_value(along * 0.8 + 29.0), side_k)",
			"smoothstep(0.3, 0.68, nz_fbm2(along * 0.45 + 11.0)) * (0.5 + 0.8 * nz_value(along * 2.0 + 3.0)), side_k)",
			"float damp = wet * day_k;", "mix(groove_col, mud_col, damp)", "mix(1.0, 0.4, damp)"]:
		assert_true(code.contains(line), "crossroads_ruts.gd: %s" % line)


func test_each_side_of_a_ribbon_wears_and_comes_back() -> void:
	for side: float in [0.0, 31.7] as Array[float]:
		var least: float = 10.0
		var most: float = 0.0
		var least_width: float = 10.0
		var most_width: float = 0.0
		var run: float = 0.0
		while run <= RUN_M:
			var along: Vector2 = Vector2(run, side)
			var kept: float = _kept(along, 1.0)
			var width: float = 0.55 + 1.2 * _value(along * 0.8 + Vector2(29.0, 29.0))
			least = minf(least, kept)
			most = maxf(most, kept)
			least_width = minf(least_width, width)
			most_width = maxf(most_width, width)
			assert_eq(_kept(along, 0.0), 1.0, "by night the track is whole")
			run += 0.1
		assert_true(least < 0.1 and most > 0.6, "side %.1f: the track is between %.2f and %.2f" % [side, least, most])
		assert_true(most_width > 1.5 * least_width, "side %.1f: the groove swells and thins" % side)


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
