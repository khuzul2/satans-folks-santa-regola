extends TestCase
## VIS-8: woodcut hatching at medium strength. The values the owner chose, every user of the include in step with it,
## and a stroke size that never jumps (WoodcutRules mirrors the shader; headless has no GPU).

const INCLUDE: String = "res://shaders/inc/woodcut.gdshaderinc"
const USERS: Array[String] = [
	"res://shaders/master_world.gdshader",
	"res://shaders/master_skin.gdshader",
	"res://shaders/raw_hide.gdshader",
	"res://shaders/billboard_tree.gdshader",
	"res://shaders/far_terrain.gdshader",
]
const VALUES: Dictionary[String, String] = {
	"hatch_strength": "1.0", "hatch_scale": "1.4", "ink_crevice": "0.65", "ink_fade_start": "26.0", "ink_fade_end": "65.0",
	"hatch_fill": "0.45", "hatch_fill_cap": "0.9", "hatch_min_px": "600.0", "hatch_deep": "0.35",
}
const PROJ_Y: float = 1.428148      # 70 degrees of vertical view
const WORLD_SCALE: float = 1.4
const BODY_SCALE: float = 0.35
const MIN_PX: float = 600.0


func _include() -> String:
	return FileAccess.get_file_as_string(INCLUDE)


func _declared(name: String) -> String:
	var re: RegEx = RegEx.create_from_string("uniform float " + name + "\\b[^=;]*=\\s*([0-9.]+)")
	var found: RegExMatch = re.search(_include())
	return found.get_string(1) if found != null else ""


func _constant(name: String) -> float:
	var re: RegEx = RegEx.create_from_string("const float " + name + " = ([0-9.]+);")
	var found: RegExMatch = re.search(_include())
	return found.get_string(1).to_float() if found != null else -1.0


func test_the_chosen_values() -> void:
	for key: String in VALUES:
		assert_eq(_declared(key), VALUES[key], key)


func test_the_tool_side_mirrors_the_shader() -> void:
	assert_almost(_constant("WOODCUT_REF_LINES"), WoodcutRules.REF_LINES)
	assert_almost(_constant("WOODCUT_BLEND_FROM"), WoodcutRules.BLEND_FROM)


## The formulas WoodcutRules copies, line by line: whoever changes one side is sent to the other.
func test_the_shader_formulas_are_the_mirrored_ones() -> void:
	var code: String = _include().replace("\r", "")
	for line: String in [
		"float need = hatch_min_px * 2.0 * dist / (max(abs(proj_y), 0.0001) * WOODCUT_REF_LINES * hatch_scale);",
		"return log2(max(need, 1.0));",
		"float whole = floor(level);",
		"float s = exp2(-whole) / hatch_scale;",
		"float k = smoothstep(WOODCUT_BLEND_FROM, 1.0, level - whole);",
		"return k > 0.0 ? mix(a, woodcut_planes(p, dx, dy, w, s * 0.5), k) : a;",
	]:
		assert_true(code.contains(line), line)


func test_every_user_is_in_step() -> void:
	for path: String in USERS:
		var code: String = (load(path) as Shader).code
		assert_true(code.contains("#include \"" + INCLUDE + "\""), path + " includes woodcut")
		assert_true(code.contains("v_hatch_plain = "), path + " says which look it takes")
		assert_true(code.contains("v_hatch, v_hatch_plain,"), path + " hands it to light()")
		for key: String in VALUES:
			assert_false(code.contains("uniform float " + key), path + " declares no own " + key)


func test_glass_grass_and_eyes_take_no_lines() -> void:
	var allowed: Dictionary[String, float] = {
		"res://assets/forged/materials/mat_inn_plaster.tres": 0.2,
		"res://assets/forged/materials/mat_glass.tres": 0.0,
		"res://assets/forged/materials/mat_grass.tres": 0.0,
		"res://assets/forged/materials/creatures/cr_dog_eye.tres": 0.0,
		"res://assets/forged/materials/creatures/cr_dog_eye_white.tres": 0.0,
		"res://assets/forged/materials/creatures/cr_dog_pupil.tres": 0.0,
		"res://assets/forged/materials/creatures/cr_hen_eye.tres": 0.0,
		"res://assets/forged/materials/creatures/cr_wolf_eye.tres": 0.0,
	}
	for path: String in allowed:
		var mat: ShaderMaterial = load(path) as ShaderMaterial
		var strength: float = mat.get_shader_parameter(&"hatch_strength")
		assert_almost(strength, allowed[path], 0.0001, path)


func test_no_doubling_close_up_or_switched_off() -> void:
	assert_almost(WoodcutRules.level(0.3, PROJ_Y, WORLD_SCALE, MIN_PX), 0.0)
	assert_almost(WoodcutRules.level(50.0, PROJ_Y, WORLD_SCALE, 0.0), 0.0)


func test_the_stroke_size_never_jumps() -> void:
	for tile: float in [0.3, BODY_SCALE, WORLD_SCALE]:
		var dist: float = 0.2
		var last: float = WoodcutRules.tile_px(dist, PROJ_Y, tile, MIN_PX)
		var worst: float = 0.0
		while dist < 70.0:
			dist *= 1.005          # a step of half a percent of the distance
			var now: float = WoodcutRules.tile_px(dist, PROJ_Y, tile, MIN_PX)
			worst = maxf(worst, absf(now / last - 1.0))
			last = now
		assert_true(worst < 0.03, "scale %.2f: a half percent step changes the tile by %.4f" % [tile, worst])


func test_the_stroke_size_stays_in_bounds() -> void:
	var dist: float = 0.2
	while dist < 70.0:
		var px: float = WoodcutRules.tile_px(dist, PROJ_Y, WORLD_SCALE, MIN_PX)
		if WoodcutRules.level(dist, PROJ_Y, WORLD_SCALE, MIN_PX) > 0.0:
			# half the minimum at the worst, never more than twice it: no finer than noise, no coarser than a plank
			assert_true(px >= MIN_PX * 0.5 - 0.01 and px <= MIN_PX * 2.0 + 0.01, "%.2f m: %.1f px" % [dist, px])
		dist *= 1.02


func test_the_level_only_grows_with_distance() -> void:
	var last: float = 0.0
	var dist: float = 0.1
	while dist < 70.0:
		var now: float = WoodcutRules.level(dist, PROJ_Y, WORLD_SCALE, MIN_PX)
		assert_true(now >= last, "level at %.2f m" % dist)
		last = now
		dist += 0.25
