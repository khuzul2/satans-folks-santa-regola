extends TestCase
## MOOD-9: the church tower has no hole. A ray from outside must meet stone or wood first, on all four sides, except in its openings.

const POSTS: Dictionary[String, int] = {"poi_square": 3, "poi_church__yard": 2, "poi_smith": 1}
const CHURCH: String = "res://scenes/world/buildings/poi_church.tscn"
const TOWER: Vector3 = Vector3(-7.0, 0.0, -6.0)
const HALF: float = 3.0
const STEP: float = 0.15
const FROM_OUT: float = 0.45          # in front of panes and shutters, behind the corner stones' and the ledge's reach
const DEEP: float = 0.75              # a wall lies no deeper than this behind the ray's start
const TOP: float = 12.6               # into the ledge: the gap under it counts
## Openings, seen from outside: side, middle across, from, to, half width. Behind them the lit pane or the dark may show.
const OPENINGS: Array[Array] = [
	[0, 0.0, 0.0, 2.6, 0.75],
	[0, 0.0, 3.6, 5.8, 0.5], [0, -2.0, 6.6, 8.8, 0.5], [3, 2.0, 3.6, 5.8, 0.5], [3, 0.0, 6.6, 8.8, 0.5],
	[1, 0.0, 6.6, 8.8, 0.5], [2, 0.0, 6.6, 8.8, 0.5],
	[0, 0.0, 9.0, 11.9, 0.95], [1, 0.0, 9.0, 11.9, 0.95], [2, 0.0, 9.0, 11.9, 0.95], [3, 0.0, 9.0, 11.9, 0.95]]


func _faces(church: Node3D, node: String) -> PackedVector3Array:
	var from: MeshInstance3D = church.get_node(node) as MeshInstance3D
	var near: PackedVector3Array = PackedVector3Array()
	var box: AABB = AABB(TOWER - Vector3(4.2, 1.0, 4.2), Vector3(8.4, 16.0, 8.4))
	var all: PackedVector3Array = from.mesh.get_faces()
	for i: int in range(0, all.size(), 3):
		var a: Vector3 = from.transform * all[i]
		var b: Vector3 = from.transform * all[i + 1]
		var c: Vector3 = from.transform * all[i + 2]
		if box.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.001)):
			near.append_array([a, b, c])
	return near


func _open(side: int, across: float, up: float) -> bool:
	for o: Array in OPENINGS:
		var at: int = o[0]
		var middle: float = o[1]
		var low: float = o[2]
		var high: float = o[3]
		var wide: float = o[4]
		if at == side and absf(across - middle) <= wide and up >= low and up <= high:
			return true
	return false


func test_no_panel_is_missing_on_any_side() -> void:
	var church: Node3D = (load(CHURCH) as PackedScene).instantiate() as Node3D
	var stone: TriangleMesh = TriangleMesh.new()
	assert_true(stone.create_from_faces(_faces(church, "Mesh")), "the walls")
	var panes: TriangleMesh = TriangleMesh.new()
	assert_true(panes.create_from_faces(_faces(church, "Glow")), "the lit panes")
	church.free()
	for side: int in range(4):
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(90.0 * side))
		var holes: PackedStringArray = PackedStringArray()
		var rays: int = 0
		var up: float = 0.4
		while up < TOP:
			var across: float = -HALF + 0.1
			while across < HALF - 0.05:
				if not _open(side, across, up):
					rays += 1
					var begin: Vector3 = TOWER + turn * Vector3(across, up, HALF + FROM_OUT)
					var inward: Vector3 = turn * Vector3(0.0, 0.0, -DEEP)
					var wall: Dictionary = stone.intersect_segment(begin, begin + inward)
					var pane: Dictionary = panes.intersect_segment(begin, begin + inward)
					if wall.is_empty() or (not pane.is_empty() and _away(pane, begin) < _away(wall, begin)):
						holes.append("%.1f/%.1f%s" % [across, up, "" if wall.is_empty() else " pane"])
				across += STEP
			up += STEP
		assert_true(rays > 2000, "side %d: %d rays" % [side, rays])
		assert_true(holes.is_empty(), "side %d: %d holes, at %s" % [side, holes.size(), ", ".join(holes.slice(0, 12))])


func _away(hit: Dictionary, from: Vector3) -> float:
	var at: Vector3 = hit["position"]
	return at.distance_to(from)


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
