extends TestCase
## M1-01 / M1-19: the master world shader family loads, the material builder wires texture sets, and the terrain
## material carries the splat map and the four ground sets. (Shader compilation itself is proven by the look-dev
## captures: headless has no GPU.)

const SHADERS: Array[String] = [
	"res://shaders/master_world.gdshader",
	"res://shaders/water.gdshader",
	"res://shaders/flame.gdshader",
	"res://shaders/billboard_tree.gdshader",
]


func test_shaders_load_with_code() -> void:
	for path: String in SHADERS:
		var shader: Shader = load(path) as Shader
		assert_not_null(shader, path)
		if shader != null:
			assert_true(shader.code.length() > 200, path + " has code")


func test_master_declares_the_art_direction_uniforms() -> void:
	var code: String = (load("res://shaders/master_world.gdshader") as Shader).code
	for name_part: String in ["use_triplanar", "triplanar_object_space", "tile_metres", "blend_sharpness", "porosity",
			"splat_map", "saturation", "g_wetness", "mud_line_height", "soot_amount", "puddle_edge",
			"puddle_body", "puddle_roughness", "puddle_sky_day", "puddle_sky_low", "puddle_sky_underfoot", "puddle_sky_power", "puddle_treeline",
			"puddle_body_night", "puddle_sky_evening", "puddle_line", "puddle_ripple"]:
		assert_true(code.contains(name_part), name_part)
	var woodcut: String = FileAccess.get_file_as_string("res://shaders/inc/woodcut.gdshaderinc")
	for name_part: String in ["hatch_strength", "hatch_scale", "ink_crevice", "ink_fade_start", "ink_fade_end", "tex_hatch"]:
		assert_true(woodcut.contains(name_part), name_part)


## VIS-3: the ground and the rain rings decide where water stands with the same code, so no ring lands on dry stone.
func test_ground_and_rain_rings_share_the_puddle_code() -> void:
	for path: String in ["res://shaders/master_world.gdshader", "res://src/world/weather/rain_splash_draw.gdshader"]:
		var code: String = (load(path) as Shader).code
		assert_true(code.contains("#include \"res://shaders/inc/puddle.gdshaderinc\""), path + " includes puddle")
		assert_true(code.contains("puddle_noise("), path + " reads puddle_noise")
		assert_true(code.contains("puddle_level(g_wetness)"), path + " reads puddle_level")


func test_make_world_material_wires_the_set() -> void:
	var mat: ShaderMaterial = MakeWorldMaterial.make("tex_cobble", {"use_triplanar": true, "tile_metres": 2.5})
	assert_not_null(mat.get_shader_parameter(&"albedo_tex"))
	assert_not_null(mat.get_shader_parameter(&"normal_tex"))
	assert_not_null(mat.get_shader_parameter(&"roughness_tex"))
	assert_not_null(mat.get_shader_parameter(&"ao_tex"))
	assert_not_null(mat.get_shader_parameter(&"tex_hatch"))
	var tile: float = mat.get_shader_parameter(&"tile_metres")
	assert_almost(tile, 2.5)


func test_flat_material_has_no_maps() -> void:
	var mat: ShaderMaterial = MakeWorldMaterial.make("", {})
	assert_null(mat.get_shader_parameter(&"albedo_tex"))
	assert_not_null(mat.get_shader_parameter(&"tex_hatch"))


func test_terrain_master_has_splat_and_four_sets() -> void:
	var mat: ShaderMaterial = load("res://scenes/world/terrain_master.tres") as ShaderMaterial
	assert_not_null(mat)
	if mat == null:
		return
	assert_not_null(mat.get_shader_parameter(&"splat_map"))
	var on: bool = mat.get_shader_parameter(&"splat_mode")
	assert_true(on)
	for layer: String in ["mud", "forest_floor", "rock", "cobble"]:
		for key: String in ["albedo", "normal", "roughness", "ao"]:
			assert_not_null(mat.get_shader_parameter(StringName("tex_%s_%s" % [layer, key])), layer + " " + key)


## VIS-9: a lamp's glint follows the material's own specular (master_skin does the same), not only the light's factor.
func test_lamp_specular_uses_the_material_specular() -> void:
	var code: String = (load("res://shaders/master_world.gdshader") as Shader).code
	assert_true(code.contains("v_specular = SPECULAR;"), "fragment hands light() its own specular")
	assert_true(code.contains("mix(spec, viewmodel_old_specular, v_old_specular) * SPECULAR_AMOUNT,"), "light() scales it by the light's factor")
	assert_true(code.contains("uniform float viewmodel_old_specular : hint_range(0.0, 1.0) = 1.0;"), "first person keeps the old value")
	var trees: String = (load("res://shaders/billboard_tree.gdshader") as Shader).code
	assert_false(trees.contains("METALLIC, SPECULAR_AMOUNT,"), "the tree cards have no specular of their own")
