extends TestCase
## MOOD-9: the wooden crosses and the open grave load, keep their size and budget, wear the shared materials and leave no gap to the ground.

const PROPS: String = "res://assets/forged/props/"
const CROSSES: Array[String] = ["grave_cross_a", "grave_cross_b", "grave_cross_c", "grave_cross_d", "grave_cross_e", "grave_cross_f"]
const OPEN_GRAVE: String = "open_grave"
const MATERIALS: Array[String] = ["mat_timber.tres", "mat_ground_mud.tres", "mat_grave_pit.tres"]


## Every mesh of a piece, in the frame of the piece: x = its bounds, and its materials and triangles are checked on the way.
func _bounds(id: String) -> AABB:
	var scene: Node3D = (load(PROPS + id + ".glb") as PackedScene).instantiate() as Node3D
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROPS + id + ".json"))
	var out: AABB = AABB()
	var triangles: int = 0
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
	assert_true(triangles > 0 and triangles <= JsonUtil.get_int(recipe, "budget_triangles"), "%s: %d triangles" % [id, triangles])
	scene.free()
	return out


func test_the_wooden_crosses() -> void:
	for id: String in CROSSES:
		var box: AABB = _bounds(id)
		assert_true(box.end.y > 0.8 and box.end.y < 1.7, "%s stands %.2f m high" % [id, box.end.y])
		assert_true(box.position.y < -0.05, "%s reaches into the ground (%.2f)" % [id, box.position.y])
		assert_true(box.size.x < 1.4, "%s is %.2f m wide" % [id, box.size.x])
		assert_true(box.position.z > -0.6 and box.end.z < 2.4, "%s: its grave runs to +Z (%.2f to %.2f)" % [id, box.position.z, box.end.z])


func test_the_open_grave() -> void:
	var box: AABB = _bounds(OPEN_GRAVE)
	assert_true(box.size.z > 3.0 and box.size.z < 4.0, "2.2 m of pit and its rim: %.2f m long" % box.size.z)
	assert_true(box.position.x > -1.3 and box.end.x > 1.8 and box.end.x < 2.5, "the heap lies on +X (%.2f to %.2f)" % [box.position.x, box.end.x])
	assert_true(box.position.y < -0.1, "rim and heap reach into the ground (%.2f)" % box.position.y)
	assert_true(box.end.y > 1.4 and box.end.y < 1.9, "a spade stands in the heap (%.2f)" % box.end.y)
