extends TestCase
## A tinted body duplicates the skin it wears. A whole number written without a decimal point in the .tres is an int on a
## float uniform, and ShaderMaterial.duplicate() then drops it from the copy AND from the loaded original: every villager
## lost the day look of the cloth once such a body had spawned. The forge writers keep the point; this holds them to it.

const DIRS: Array[String] = ["res://assets/forged/materials/characters", "res://assets/forged/materials/creatures",
		"res://assets/forged/materials/held"]


func _all() -> Array[String]:
	var out: Array[String] = []
	for dir: String in DIRS:
		for file: String in ResourceLoader.list_directory(dir):
			if file.ends_with(".tres"):
				out.append("%s/%s" % [dir, file])
	return out


func _numbers(mat: ShaderMaterial) -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for u: Dictionary in mat.shader.get_shader_uniform_list():
		var key: String = u["name"]
		var v: Variant = mat.get_shader_parameter(key)
		if v is float or v is int or v is Color:
			out[key] = str(v)
	return out


func test_a_copy_and_its_original_keep_every_number() -> void:
	var seen: int = 0
	for path: String in _all():
		var mat: ShaderMaterial = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as ShaderMaterial
		if mat == null:
			continue
		var before: Dictionary[String, String] = _numbers(mat)
		var copy: ShaderMaterial = mat.duplicate() as ShaderMaterial
		assert_eq(_numbers(mat), before, "%s after a copy was made" % path.get_file())
		assert_eq(_numbers(copy), before, "the copy of %s" % path.get_file())
		seen += 1
	assert_true(seen >= 30, "materials found: %d" % seen)
