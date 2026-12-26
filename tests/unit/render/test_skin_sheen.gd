extends TestCase
## Skin sheen and wet eyes: the same block in master_skin and exact_skin, for the living up close, all scaled by
## skin_sheen. (The look itself is proven by captures: headless has no GPU.)

const SHADERS: Array[String] = [SkinMaterial.SHADER_PATH, ExactWounds.SHADER_PATH]


## The block, comment-free, without exact_skin's own marked lines.
func _block(path: String) -> String:
	var code: String = FileAccess.get_file_as_string(path)
	var from: int = code.find("float face_near")
	var to: int = code.find("NORMAL_MAP = texture(normal_tex, UV).rgb;")
	assert_true(from > 0 and to > from, path + ": the block sits before NORMAL_MAP")
	var out: PackedStringArray = PackedStringArray()
	var marked: bool = false
	for raw: String in code.substr(from, to - from).split("\n"):
		var line: String = raw.strip_edges()
		if line == "//[exact]" or line == "//[/exact]":
			marked = line == "//[exact]"
		elif not marked and not line.is_empty():
			out.append(line)
	return "\n".join(out)


func test_both_skin_shaders_carry_the_same_block_and_uniforms() -> void:
	var master: String = _block(SHADERS[0])
	assert_eq(_block(SHADERS[1]), master)
	for part: String in ["vm_params.x <= 0.0", "v_cap < 0.5", "day_warmth > 0.0", "part == 1 || part == 5 || part == 8",
			"* skin_sheen;", "if (face_near > 0.0)", "(1.0 - blood_cov)"]:
		assert_true(master.contains(part), part)
	for path: String in SHADERS:
		var code: String = FileAccess.get_file_as_string(path)
		for part: String in ["uniform float skin_sheen : hint_range(0.0, 1.0) = 1.0;", "uniform vec2 sheen_fade_m = vec2(4.0, 7.0);",
				"uniform float skin_spec : hint_range(0.0, 1.0) = 0.3;", "uniform float eye_rough : hint_range(0.0, 1.0) = 0.12;",
				"uniform float eye_spec : hint_range(0.0, 1.0) = 0.6;", "uniform float eye_albedo : hint_range(0.0, 1.0) = 0.7;",
				"uniform float skin_grime : hint_range(0.0, 1.0) = 0.55;"]:
			assert_true(code.contains(part), "%s: %s" % [path, part])


## An exact wound keeps its own surface under the sheen.
func test_an_exact_wound_takes_no_sheen() -> void:
	assert_true(FileAccess.get_file_as_string(ExactWounds.SHADER_PATH).contains("face_near *= 1.0 - ew.cover;"))


## The head's eyes are told from skin by the class mask: a living body without one would get a glass head.
func test_every_living_skin_material_has_its_mask() -> void:
	var folder: String = "res://assets/forged/materials/characters"
	var living: int = 0
	for file: String in DirAccess.get_files_at(folder):
		if not file.ends_with("_skin.tres"):
			continue
		var mat: ShaderMaterial = load(folder.path_join(file)) as ShaderMaterial
		var warmth: Variant = mat.get_shader_parameter(&"day_warmth")
		if warmth != null and JsonUtil.to_float(warmth) > 0.0:
			living += 1
			assert_not_null(mat.get_shader_parameter(&"mask_tex"), file)
	assert_true(living > 5, "the living were found")
