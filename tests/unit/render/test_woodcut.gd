extends TestCase
## VIS-8: the woodcut's open strokes in shade. They darken the surface's colour only (never black), keep their size on
## screen without a jump, and change nothing when switched off (WoodcutRules mirrors the shader; headless has no GPU).

const INCLUDE: String = "res://shaders/inc/woodcut_shade.gdshaderinc"
const WORLD: String = "res://shaders/master_world.gdshader"
const PROJ_Y: float = 1.428148      # 70 degrees of vertical view


func _include() -> String:
	return FileAccess.get_file_as_string(INCLUDE).replace("\r", "")


func _constant(constant: String) -> float:
	var re: RegEx = RegEx.create_from_string("const (?:float|int) " + constant + " = ([0-9.]+);")
	var found: RegExMatch = re.search(_include())
	return found.get_string(1).to_float() if found != null else -1.0


## Mean stroke cover of a square of wall seen face on from `dist` metres.
func _cover(dist: float) -> float:
	var px: float = WoodcutRules.pixel_m(dist, PROJ_Y)
	var sum: float = 0.0
	for y: int in range(120):
		for x: int in range(120):
			sum += WoodcutRules.strokes(Vector2(1.0 + float(x) * px, 2.0 + float(y) * px), px, px)
	return sum / 14400.0


func test_the_tool_side_mirrors_the_shader() -> void:
	assert_almost(_constant("SHADE_REF_LINES"), WoodcutRules.REF_LINES)
	assert_almost(_constant("SHADE_BASE_M"), WoodcutRules.BASE_M)
	assert_almost(_constant("SHADE_GAP_PX"), WoodcutRules.GAP_PX)
	assert_almost(_constant("SHADE_WIDTH_PX"), WoodcutRules.WIDTH_PX)
	assert_almost(_constant("SHADE_DASH"), WoodcutRules.DASH)
	assert_almost(_constant("SHADE_DUTY"), WoodcutRules.DUTY)
	assert_almost(_constant("SHADE_MAX_RANK"), float(WoodcutRules.MAX_RANK))
	for line: String in [
		"float level = log2(max(SHADE_GAP_PX * px / SHADE_BASE_M, 1.0));",
		"float weight = rank > whole ? 1.0 : 1.0 - smoothstep(0.3, 1.0, level - whole);",
		"float cover = clamp((0.5 * SHADE_WIDTH_PX * px - abs(u - index * gap)) / max(aa, 0.000001) + 0.5, 0.0, 1.0);",
		"return cover * dash * weight * (1.0 - smoothstep(0.25, 0.5, aa / gap));",
	]:
		assert_true(_include().contains(line), line)


func test_the_world_shader_draws_them_by_day_and_not_on_held_things() -> void:
	var code: String = (load(WORLD) as Shader).code
	assert_true(code.contains("#include \"" + INCLUDE + "\""), "included")
	assert_true(code.contains("if (hatch_shade > 0.0 && day_k > 0.0 && vm_params.x <= 0.0 &&"), "off, at night and held: not even computed")


func test_open_strokes_at_every_distance() -> void:
	for dist: float in [1.0, 1.7, 3.0, 5.0, 8.0, 10.0]:
		var cover: float = _cover(dist)
		assert_true(cover > 0.08 and cover < 0.4, "%.1f m: %.3f of the surface" % [dist, cover])


func test_no_jump_with_distance() -> void:
	var dist: float = 1.0
	var last: float = _cover(dist)
	while dist < 9.0:
		dist *= 1.03
		var now: float = _cover(dist)
		assert_true(absf(now - last) < 0.06, "%.2f m: %.3f after %.3f" % [dist, now, last])
		last = now


func test_a_stroke_is_never_black() -> void:
	assert_true(_include().contains("uniform float hatch_shade : hint_range(0.0, 1.0) = 0.55;"), "a stroke leaves 45 % of the colour")


func test_glass_and_grass_take_none() -> void:
	for path: String in ["res://assets/forged/materials/mat_glass.tres", "res://assets/forged/materials/mat_grass.tres"]:
		var shade: float = (load(path) as ShaderMaterial).get_shader_parameter(&"hatch_shade")
		assert_almost(shade, 0.0, 0.0001, path)
