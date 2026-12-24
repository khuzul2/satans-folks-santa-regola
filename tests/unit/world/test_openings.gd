extends TestCase
## No light and no sky beside a door, a window or their panes: rays on a fine grid through every opening of the kit walls, straight and
## at 45 degrees, from outside and from inside, end on a leaf, a frame or a pane. And a lit pane sits in its window, not before it.

const SOURCES: String = "res://content_src/buildings/"
const FINE: float = 0.05
const COARSE: float = 0.08            # the church's arches are four metres wide
const REACH_OUT: float = 0.7
const REACH_IN: float = 0.6
const SLOPES: Array[float] = [0.0, 1.0, -1.0]
## Places whose inside can be seen: there a face must also look the right way. The other houses are shut.
const SEEN_INSIDE: Array[String] = ["poi_smith", "poi_church"]

var _seen: Dictionary[String, String] = {}


func test_no_gap_at_any_door_or_window() -> void:
	var openings: int = 0
	for file: String in DirAccess.get_files_at(SOURCES):
		if not file.ends_with(".tscn"):
			continue
		var root: Node3D = (load(SOURCES + file) as PackedScene).instantiate() as Node3D
		var id: String = file.get_basename()
		for child: Node in root.get_children():
			if not _is_opening(child):
				continue
			openings += 1
			var fault: String = _gaps(root, child as Node3D, SEEN_INSIDE.has(id) and not _in_tower(id, child as Node3D))
			assert_eq(fault, "", "%s/%s: %s" % [id, child.name, fault])
		root.free()
	assert_true(openings > 60, "%d openings were found" % openings)


func test_lit_panes_sit_in_their_windows() -> void:
	var panes: int = 0
	for file: String in DirAccess.get_files_at(SOURCES):
		if not file.ends_with(".tscn"):
			continue
		var root: Node3D = (load(SOURCES + file) as PackedScene).instantiate() as Node3D
		for wall: Node in root.get_children():
			if not _is_opening(wall) or _in_tower(file.get_basename(), wall as Node3D):
				continue
			var wide: float = 1.3 if wall.scene_file_path.contains("wall-arch") else 0.62
			for node: Node in root.get_children():
				var pane: MeshInstance3D = node as MeshInstance3D
				if pane == null or pane.material_override == null or not pane.material_override.resource_path.ends_with("window_glow.tres"):
					continue
				var box: AABB = ((wall as Node3D).transform.affine_inverse() * pane.transform) * pane.mesh.get_aabb()
				var centre: Vector3 = box.get_center()
				if absf(centre.x) > 0.5 or absf(centre.z) > 0.6 or centre.y < 0.3 or centre.y > 3.0:
					continue
				panes += 1
				var where: String = "%s/%s" % [file.get_basename(), pane.name]
				assert_true(box.end.z <= 0.05, "%s stands %.2f m before its wall" % [where, box.end.z])
				assert_true(box.position.x >= -wide and box.end.x <= wide, "%s is wider than its window: %.2f m" % [where, box.size.x])
		root.free()
	assert_true(panes > 10, "%d lit panes were found" % panes)


## The tower's own windows come new with the new bell tower: its panes are not judged here, its gaps are. The nave is built of arch walls.
static func _in_tower(id: String, wall: Node3D) -> bool:
	return id == "poi_church" and not wall.scene_file_path.contains("wall-arch")


static func _is_opening(node: Node) -> bool:
	var piece: String = node.scene_file_path
	return piece.contains("wall-arch-gothic") or (piece.contains("_wall-") and (piece.contains("-window-") or piece.contains("-door-")))


## What is wrong with the opening of `wall`, "" when every ray is stopped.
func _gaps(root: Node3D, wall: Node3D, seen_inside: bool) -> String:
	var arch: bool = wall.scene_file_path.contains("wall-arch")
	var size: Vector2 = Vector2(3.6, 3.85) if arch else Vector2(1.8, 2.8)
	var room: AABB = AABB(Vector3(-size.x * 0.5, 0.0, -REACH_IN), Vector3(size.x, size.y, REACH_IN + REACH_OUT))
	var to_wall: Transform3D = wall.transform.affine_inverse()
	var own: PackedVector3Array = PackedVector3Array()
	_collect(wall, Transform3D.IDENTITY, own)
	var all: PackedVector3Array = own.duplicate()
	var key: String = "%s %s" % [wall.scene_file_path, seen_inside]
	for node: Node in root.get_children():
		var other: Node3D = node as Node3D
		if other == null or other == wall or _is_opening(other):
			continue
		var faces: PackedVector3Array = PackedVector3Array()
		var xf: Transform3D = to_wall * other.transform
		_collect(other, xf, faces)
		if faces.is_empty() or not _bounds(faces).intersects(room):
			continue
		all.append_array(faces)
		key += "|%s %s %s %d" % [other.scene_file_path, xf.origin.snappedf(0.01), xf.basis.z.snappedf(0.01), faces.size()]
	if _seen.has(key):
		return _seen[key]
	var step: float = COARSE if arch else FINE
	var out: String = ""
	var bare: TriangleMesh = _mesh(own)
	for from_inside: bool in [false, true]:
		for slope: float in SLOPES:
			var dir: Vector3 = Vector3(slope, 0.0, 1.0 if from_inside else -1.0)
			var full: TriangleMesh = _mesh(all if from_inside and not seen_inside else _facing(all, dir))
			var before: float = REACH_IN if from_inside else REACH_OUT
			var after: float = REACH_OUT if from_inside else REACH_IN
			var rays: int = 0
			var free: int = 0
			var spot: Vector3 = Vector3.ZERO
			for ix: int in range(1, int(size.x / step)):
				for iy: int in range(1, int(size.y / step)):
					var p: Vector3 = Vector3(ix * step - size.x * 0.5, iy * step, 0.0)
					if not bare.intersect_segment(p - dir * before, p + dir * after).is_empty():
						continue
					rays += 1
					if full.intersect_segment(p - dir * before, p + dir * after).is_empty():
						free += 1
						spot = p
			if rays == 0:
				out += " no ray finds the opening;"
			if free > 0:
				out += " %d of %d rays go through (%s, slope %.0f), one at %s;" % [free, rays, "from inside" if from_inside else "from outside", slope, spot]
	_seen[key] = out
	return out


static func _mesh(faces: PackedVector3Array) -> TriangleMesh:
	var mesh: TriangleMesh = TriangleMesh.new()
	mesh.create_from_faces(faces)
	return mesh


## Only the triangles a camera that looks along `dir` can see (front faces run clockwise).
static func _facing(faces: PackedVector3Array, dir: Vector3) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in range(0, faces.size(), 3):
		if (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).dot(dir) < 0.0:
			out.append_array(faces.slice(i, i + 3))
	return out


static func _bounds(faces: PackedVector3Array) -> AABB:
	var box: AABB = AABB(faces[0], Vector3.ZERO)
	for p: Vector3 in faces:
		box = box.expand(p)
	return box


static func _collect(node: Node, xf: Transform3D, into: PackedVector3Array) -> void:
	var shown: Node3D = node as Node3D
	if shown != null and not shown.visible:
		return
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		into.append_array(xf * mesh_node.mesh.get_faces())
	for child: Node in node.get_children():
		var inner: Node3D = child as Node3D
		_collect(child, xf * inner.transform if inner != null else xf, into)
