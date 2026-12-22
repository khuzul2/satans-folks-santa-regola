extends TestCase
## VIS-1: the iron of the forged props is the world's mat_iron, never the raw material inside the model file (which read as blue),
## in the prop scenes and in the places baked from them (tools/import/prop_materials.py, tools/world/bake_buildings.gd).

const PROPS_DIR: String = "res://scenes/props/forged/"
const BAKED_DIR: String = "res://scenes/world/buildings/"
const IRON: String = "res://assets/forged/materials/mat_iron.tres"
## glTF material names that must have been replaced on a prop. `wayside_iron` is overridden by the cross's own painted iron.
const RAW: Array[String] = ["held_iron", "held_rust", "wayside_iron"]
const WITH_IRON: Array[String] = ["brazier", "hanging_chains", "pillory"]


func _materials(n: Node, out: Array[Material]) -> void:
	var mi: MeshInstance3D = n as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s: int in range(mi.mesh.get_surface_count()):
			out.append(mi.get_active_material(s))
	for c: Node in n.get_children():
		_materials(c, out)


func _scene_materials(id: String) -> Array[Material]:
	var found: Array[Material] = []
	var node: Node = (load(PROPS_DIR + id + ".tscn") as PackedScene).instantiate()
	_materials(node, found)
	node.free()
	return found


func test_no_forged_prop_wears_raw_model_iron() -> void:
	var seen: int = 0
	for file: String in DirAccess.get_files_at(PROPS_DIR):
		if not file.ends_with(".tscn") or file == "lineup.tscn":
			continue
		seen += 1
		for mat: Material in _scene_materials(file.get_basename()):
			assert_true(mat == null or not RAW.has(mat.resource_name), "%s wears %s" % [file, mat.resource_name if mat != null else ""])
	assert_true(seen >= 8, "forged prop scenes found, got %d" % seen)


func test_iron_props_wear_the_world_iron() -> void:
	for id: String in WITH_IRON:
		var wears: bool = false
		for mat: Material in _scene_materials(id):
			wears = wears or (mat != null and mat.resource_path == IRON)
		assert_true(wears, "%s wears mat_iron" % id)


func test_baked_places_hold_no_raw_model_iron() -> void:
	var seen: int = 0
	for file: String in DirAccess.get_files_at(BAKED_DIR):
		if not file.ends_with("_mesh.res"):
			continue
		seen += 1
		var mesh: ArrayMesh = load(BAKED_DIR + file) as ArrayMesh
		for s: int in range(mesh.get_surface_count()):
			var mat: Material = mesh.surface_get_material(s)
			assert_true(mat == null or not RAW.has(mat.resource_name), "%s holds %s: rebake it" % [file, mat.resource_name if mat != null else ""])
	assert_true(seen > 0, "baked places found")
