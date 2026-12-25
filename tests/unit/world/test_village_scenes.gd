extends TestCase
## The scenes of the village as files: no resource id twice, and the iron lantern on every post.

const POSTS: Dictionary[String, int] = {"poi_square": 3, "poi_church__yard": 2, "poi_smith": 1}


## The fault that hid the wall: two resources of one scene with the same id, so that a small window got the large pane.
func test_no_scene_has_two_resources_of_one_id() -> void:
	for dir: String in ["res://content_src/buildings", "res://scenes/world/buildings"]:
		for file: String in DirAccess.get_files_at(dir):
			if not file.ends_with(".tscn"):
				continue
			var ids: Dictionary[String, bool] = {}
			for line: String in FileAccess.get_file_as_string(dir + "/" + file).split("\n"):
				if line.begins_with("[sub_resource") or line.begins_with("[ext_resource"):
					var id: String = line.get_slice(" id=\"", 1).get_slice("\"", 0)
					assert_true(not ids.has(id), "%s: %s twice" % [file, id])
					ids[id] = true


## Every post and arm (the square's three, the churchyard gate's two, the smithy's one) carries the iron lantern of the inn: amber glass
## that the hour lights, the lamp inside it, and no kit lantern left.
func test_iron_lanterns_hang_on_every_post() -> void:
	for id: String in POSTS:
		var place: Node3D = (load("res://content_src/buildings/%s.tscn" % id) as PackedScene).instantiate() as Node3D
		var irons: Array[Node] = place.find_children("iron_lantern_*", "MeshInstance3D", false, false)
		assert_eq(irons.size(), POSTS[id], id)
		assert_eq(place.find_children("gy_lantern-candle*", "", false, false).size(), 0, "%s: no kit lantern" % id)
		for node: Node in irons:
			var iron: MeshInstance3D = node as MeshInstance3D
			var inside: int = 0
			for lamp: Node in place.find_children("*", "OmniLight3D", false, false):
				if (iron.transform * iron.mesh.get_aabb()).has_point((lamp as OmniLight3D).position):
					inside += 1
			assert_eq(inside, 1, "%s: one lamp burns inside %s" % [id, iron.name])
		place.free()
		var baked: Node = (load("res://scenes/world/buildings/%s.tscn" % id) as PackedScene).instantiate()
		var mesh: Mesh = (baked.get_node("Glow") as MeshInstance3D).mesh
		var glass: int = 0
		for surface: int in range(mesh.get_surface_count()):
			if mesh.surface_get_material(surface).resource_path.ends_with("iron_lantern_glow.tres"):
				glass += 1
		assert_eq(glass, 1, "%s: the panes go by the hour with the place's other lights" % id)
		baked.free()
