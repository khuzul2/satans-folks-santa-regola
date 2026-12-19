extends TestCase
## PM1-R5-R: no interior material takes puddles or rain wetness (a flooded plank floor indoors after rain was a playtest bug).

const DIR: String = "res://assets/forged/materials/"
const INTERIOR: Array[String] = ["mat_planks", "mat_plaster", "mat_timber", "mat_brick", "mat_cloth", "mat_hay", "mat_iron", "mat_black",
		"mat_wax", "mat_paper", "mat_glass", "mat_clay", "mat_bone", "mat_brass", "mat_rust", "mat_ember"]
## The building kits floor every house, the church and the inn taproom with these stones (one mesh, inside and out).
const STONE_FLOORS: Array[String] = ["mat_church_stone", "mat_ruin_stone"]


func _param(mat: ShaderMaterial, key: StringName, fallback: float) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	if v is float:
		var out: float = v
		return out
	return fallback


func test_interior_materials_have_no_puddles() -> void:
	var dir: DirAccess = DirAccess.open(DIR)
	assert_not_null(dir)
	if dir == null:
		return
	var names: Array[String] = INTERIOR.duplicate()
	names.append_array(STONE_FLOORS)
	for file: String in dir.get_files():
		if file.begins_with("mat_inn_") and file.ends_with(".tres"):
			names.append(file.get_basename())
	assert_true(names.size() >= 20, "interior set found")
	for n: String in names:
		var sm: ShaderMaterial = load(DIR + n + ".tres") as ShaderMaterial
		assert_not_null(sm, n)
		if sm == null:
			continue
		assert_true(_param(sm, &"puddle_amount", 1.0) <= 0.0, n + " puddle_amount is 0")
		if n.begins_with("mat_inn_") or n == "mat_planks":
			assert_true(_param(sm, &"porosity", 1.0) <= 0.0, n + " porosity is 0")
