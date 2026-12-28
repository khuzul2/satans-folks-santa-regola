extends TestCase
## MOOD-9: the wooden crosses and the open grave load, keep their size and budget, wear the shared materials and leave no gap to the ground.

const PROPS: String = "res://assets/forged/props/"
const CROSSES: Array[String] = ["grave_cross_a", "grave_cross_b", "grave_cross_c", "grave_cross_d", "grave_cross_e", "grave_cross_f"]
const OPEN_GRAVE: String = "open_grave"
const RECIPES: Array[String] = ["res://content_src/models/graves.json", "res://content_src/models/mood.json"]
const MANIFEST: String = "res://content_src/assets/manifest/forge.json"
## Limits of art-direction.md, the churchyard.
const CROSS_TRIANGLES: int = 700
const MOUND_TRIANGLES: int = 400
const OPEN_GRAVE_TRIANGLES: int = 1400
const SOIL: String = "mat_grave_soil.tres"
const SOIL_DEPTH: float = -0.05          # the earth goes at least this far into the ground, or a gap shows
const MATERIALS: Array[String] = ["mat_timber.tres", "mat_house_wood.tres", "mat_grave_soil.tres", "mat_grave_pit.tres"]


## The bounds of a piece in its own frame; its materials, its triangles and the foot of its earth are checked on the way.
func _bounds(id: String, limit: int) -> AABB:
	var scene: Node3D = (load(PROPS + id + ".glb") as PackedScene).instantiate() as Node3D
	var out: AABB = AABB()
	var triangles: int = 0
	var soil_low: float = INF
	var parts: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		parts.append(scene)
	for node: Node in parts:
		var part: MeshInstance3D = node as MeshInstance3D
		out = part.get_aabb() if triangles == 0 else out.merge(part.get_aabb())
		triangles += part.mesh.get_faces().size() / 3
		for s: int in range(part.mesh.get_surface_count()):
			var mat: Material = part.mesh.surface_get_material(s)
			assert_true(mat != null and MATERIALS.has(mat.resource_path.get_file()), "%s: surface %d wears a shared material" % [id, s])
			if mat != null and mat.resource_path.get_file() == SOIL:
				var points: PackedVector3Array = part.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for p: Vector3 in points:
					soil_low = minf(soil_low, p.y)
	assert_true(triangles > 0 and triangles <= limit, "%s: %d triangles, at most %d" % [id, triangles, limit])
	if soil_low < INF:
		assert_true(soil_low < SOIL_DEPTH, "%s: its earth goes %.2f m into the ground" % [id, -soil_low])
	scene.free()
	return out


func test_the_wooden_crosses() -> void:
	for id: String in CROSSES:
		var box: AABB = _bounds(id, CROSS_TRIANGLES)
		assert_true(box.end.y > 0.8 and box.end.y < 1.7, "%s stands %.2f m high" % [id, box.end.y])
		assert_true(box.position.y < -0.05, "%s reaches into the ground (%.2f)" % [id, box.position.y])
		assert_true(box.size.x < 1.4, "%s is %.2f m wide" % [id, box.size.x])
		assert_true(box.position.z > -0.6 and box.end.z < 2.4, "%s: its grave runs to +Z (%.2f to %.2f)" % [id, box.position.z, box.end.z])


func test_the_open_grave() -> void:
	var box: AABB = _bounds(OPEN_GRAVE, OPEN_GRAVE_TRIANGLES)
	assert_true(box.size.z > 3.0 and box.size.z < 4.2, "2.2 m of pit and its rim: %.2f m long" % box.size.z)
	assert_true(box.position.x > -1.6 and box.end.x > 1.8 and box.end.x < 2.5, "the heap lies on +X (%.2f to %.2f)" % [box.position.x, box.end.x])
	assert_true(box.position.y < -0.1, "rim and heap reach into the ground (%.2f)" % box.position.y)
	assert_true(box.end.y > 1.4 and box.end.y < 1.9, "a spade stands in the heap (%.2f)" % box.end.y)


func test_the_mounds() -> void:
	for id: String in ["grave_mound_a", "grave_mound_b"]:
		var box: AABB = _bounds(id, MOUND_TRIANGLES)
		assert_true(box.end.y > 0.08 and box.end.y < 0.35, "%s is %.2f m high" % [id, box.end.y])
		assert_true(box.size.x < 1.2 and box.size.z > 1.6 and box.size.z < 2.5, "%s: %.2f x %.2f m" % [id, box.size.x, box.size.z])


## Rain stands on no heap or mound: the same mud as the ground, without its puddles and less darkened when wet.
func test_grave_earth_holds_no_puddle() -> void:
	var soil: ShaderMaterial = load("res://assets/forged/materials/" + SOIL) as ShaderMaterial
	assert_eq(soil.get_shader_parameter("puddle_amount"), 0.0, "no puddle on a heap")
	assert_true(float(str(soil.get_shader_parameter("porosity"))) < 1.0, "a wet heap is only a little darker")
	var mound: Node3D = (load("res://scenes/world/props/dressing/grave_mound.tscn") as PackedScene).instantiate() as Node3D
	var mesh: MeshInstance3D = mound.get_node("Mesh") as MeshInstance3D
	assert_eq(mesh.mesh.surface_get_material(0).resource_path.get_file(), SOIL, "the old mounds wear it too")
	# Its faces look outward (Godot's front is clockwise): inside out it was a flat black shape.
	for surface: int in range(mesh.mesh.get_surface_count()):
		var arrays: Array = mesh.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		for t: int in range(0, index.size(), 3):
			var front: Vector3 = (points[index[t + 2]] - points[index[t]]).cross(points[index[t + 1]] - points[index[t]])
			assert_true(front.dot(normals[index[t]]) > 0.0, "surface %d, triangle %d faces out" % [surface, t / 3])
	mound.free()


## Two recipes or two manifest entries with one id overwrite each other's files at the next forge run.
func test_no_id_is_there_twice() -> void:
	var seen: Dictionary[String, String] = {}
	for path: String in RECIPES:
		var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for entry: Variant in JsonUtil.get_array(recipe, "items"):
			var item: Dictionary = entry
			var id: String = JsonUtil.get_string(item, "id")
			assert_false(seen.has(id), "%s stands in %s and in %s" % [id, path.get_file(), str(seen.get(id, ""))])
			seen[id] = path.get_file()
	var listed: Dictionary[String, bool] = {}
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	for key: Variant in manifest:
		if manifest[key] is Array:
			for entry: Variant in JsonUtil.get_array(manifest, str(key)):
				if entry is Dictionary:
					var item: Dictionary = entry
					var id: String = JsonUtil.get_string(item, "id")
					assert_false(listed.has(id), "manifest: %s is there twice" % id)
					listed[id] = true
	assert_true(seen.size() > 6 and listed.size() > 6, "recipes and manifest are read")
