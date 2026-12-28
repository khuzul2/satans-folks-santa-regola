extends TestCase
## M1-01 / M1-19: the master world shader family loads, the material builder wires texture sets, and the terrain
## material carries the splat map and the four ground sets. (Shader compilation itself is proven by the look-dev
## captures: headless has no GPU.)

const SHADERS: Array[String] = [
	"res://shaders/master_world.gdshader",
	"res://shaders/master_ground.gdshader",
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
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	for name_part: String in ["use_triplanar", "triplanar_object_space", "tile_metres", "blend_sharpness", "porosity",
			"splat_map", "saturation", "g_wetness", "mud_line_height", "soot_amount", "puddle_edge",
			"puddle_body", "puddle_roughness", "puddle_sky_day", "puddle_sky_low", "puddle_sky_underfoot", "puddle_sky_power", "puddle_treeline",
			"puddle_body_night", "g_sky_water", "puddle_line", "puddle_ripple"]:
		assert_true(code.contains(name_part), name_part)
	var woodcut: String = FileAccess.get_file_as_string("res://shaders/inc/woodcut.gdshaderinc")
	for name_part: String in ["hatch_strength", "hatch_scale", "ink_crevice", "ink_fade_start", "ink_fade_end", "tex_hatch"]:
		assert_true(woodcut.contains(name_part), name_part)


## A wall must not pay for the ground: the four layers are in the terrain's shader alone, and nothing but the ground wears that one.
func test_only_the_ground_wears_the_ground_shader() -> void:
	var switch: String = "#ifdef GROUND\nconst bool splat_mode = true;\n#else\nconst bool splat_mode = false;\n#endif"
	assert_true(FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc").contains(switch), "the body asks for GROUND")
	assert_false((load("res://shaders/master_world.gdshader") as Shader).code.contains("#define GROUND"), "walls go without")
	assert_true((load(MakeWorldMaterial.GROUND_SHADER_PATH) as Shader).code.contains("#define GROUND"), "the ground has it")
	for ground: ShaderMaterial in GroundMaterials.all():
		assert_eq(ground.shader.resource_path, MakeWorldMaterial.GROUND_SHADER_PATH, ground.resource_path)


## VIS-3: the ground and the rain rings decide where water stands with the same code, so no ring lands on dry stone.
func test_ground_and_rain_rings_share_the_puddle_code() -> void:
	for path: String in ["res://shaders/inc/master_world.gdshaderinc", "res://src/world/weather/rain_splash_draw.gdshader"]:
		var code: String = FileAccess.get_file_as_string(path)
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
	assert_eq(mat.shader.resource_path, MakeWorldMaterial.GROUND_SHADER_PATH, "the terrain has the shader with the ground layers")
	for layer: String in ["forest_floor", "rock", "cobble"]:
		for key: String in ["albedo", "normal", "roughness", "ao"]:
			assert_not_null(mat.get_shader_parameter(StringName("tex_%s_%s" % [layer, key])), layer + " " + key)
	# the terrain's mud packs its occlusion and roughness with its height in one relief picture; the paving has its height besides
	for name_part: String in ["mud_albedo", "mud_normal", "mud_relief", "cobble_height"]:
		assert_not_null(mat.get_shader_parameter(StringName("tex_" + name_part)), name_part)


## Puddles mirror only through g_puddle_mirror, which is 0 unless reflections are on: every change is scaled by it.
func test_the_puddle_mirror_is_off_by_default_and_scales_every_change() -> void:
	var setting: Dictionary = ProjectSettings.get_setting("shader_globals/g_puddle_mirror")
	assert_almost(JsonUtil.get_float(setting, "value", -1.0), 0.0, 0.0001)
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	for part: String in ["global uniform float g_puddle_mirror",
			"float mirror = g_puddle_mirror * (1.0 - day_k);", "SPECULAR = mix(SPECULAR, puddle_mirror_night, puddle * mirror);",
			"smoothstep(puddle_mirror_from.x, puddle_mirror_from.y, puddle) * mirror);"]:
		assert_true(code.contains(part), part)
