extends TestCase
## No light and no sky beside a door, a window or their panes: rays on a fine grid through every opening of the kit walls, straight and
## at 45 degrees, from outside and from inside, end on a leaf, a frame or a pane. And a lit pane sits in its window, not before it, and no
## ivy hangs before it.

const SOURCES: String = "res://content_src/buildings/"
const FINE: float = 0.05
const COARSE: float = 0.08            # the church's arches are four metres wide
const REACH_OUT: float = 0.7
const REACH_IN: float = 0.6
const SLOPES: Array[float] = [0.0, 1.0, -1.0]
## Places whose inside can be seen: there a face must also look the right way. The other houses are shut.
const SEEN_INSIDE: Array[String] = ["poi_smith", "poi_church"]
const POIS: String = "res://content_src/world/pois.json"
const INN: String = "res://scenes/world/poi/poi_inn.tscn"
const LEAF_REACH: float = 1.3         # a leaf this far out still hangs before the pane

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
			var fault: String = _gaps(root, child as Node3D, SEEN_INSIDE.has(id) and not _in_tower(id, child as Node3D), _forged_front(id, child as Node3D))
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


## The church's great doors are closed by its forged front (tools/forge/houses/church.py: the right leaf, the stones round the arch) and by the
## left leaf hung there, so the kit's front alone has no right leaf: what the forged front has at that opening. Empty for every other wall.
static func _forged_front(id: String, wall: Node3D) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if id != "poi_church" or not wall.scene_file_path.contains("wall-arch") or not is_zero_approx(wall.position.x):
		return out
	var here: AABB = AABB(Vector3(-1.9, 0.0, wall.position.z - 1.0), Vector3(3.8, 4.2, 2.0))
	var faces: PackedVector3Array = HouseShell.of(id).mesh().get_faces()
	for i: int in range(0, faces.size(), 3):
		if here.has_point(faces[i]) and here.has_point(faces[i + 1]) and here.has_point(faces[i + 2]):
			out.append_array(faces.slice(i, i + 3))
	return out


static func _is_opening(node: Node) -> bool:
	var piece: String = node.scene_file_path
	return piece.contains("wall-arch-gothic") or (piece.contains("_wall-") and (piece.contains("-window-") or piece.contains("-door-")))


## What is wrong with the opening of `wall`, "" when every ray is stopped.
func _gaps(root: Node3D, wall: Node3D, seen_inside: bool, forged: PackedVector3Array) -> String:
	var arch: bool = wall.scene_file_path.contains("wall-arch")
	var size: Vector2 = Vector2(3.6, 3.85) if arch else Vector2(1.8, 2.8)
	var room: AABB = AABB(Vector3(-size.x * 0.5, 0.0, -REACH_IN), Vector3(size.x, size.y, REACH_IN + REACH_OUT))
	var to_wall: Transform3D = wall.transform.affine_inverse()
	var own: PackedVector3Array = PackedVector3Array()
	_collect(wall, Transform3D.IDENTITY, own)
	var all: PackedVector3Array = own.duplicate()
	all.append_array(to_wall * forged)
	var key: String = "%s %s %d" % [wall.scene_file_path, seen_inside, forged.size()]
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


## No leaf of the ivy hangs before a pane, a door or an arch: every leaf of every plant against every glass of its house, near and from afar.
func test_no_ivy_hangs_before_an_opening() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WallIvy.PLANTS_PATH))
	var plants: Array = JsonUtil.get_array(data, "plants")
	var known: Dictionary[String, Array] = {}
	for entry: Variant in plants:
		var plant: Dictionary = entry
		var id: String = JsonUtil.get_string(plant, "id")
		var house: String = JsonUtil.get_string(plant, "house")
		if not known.has(house):
			known[house] = _openings_of(house)
		var openings: Array[PackedVector3Array] = []
		openings.assign(known[house])
		assert_true(openings.size() >= 2, "%s: %d openings to look at" % [house, openings.size()])
		var mesh: ArrayMesh = load(WallIvy.MESHES % id) as ArrayMesh
		var corners: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var surface: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
		var levels: Array[PackedInt32Array] = [mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]]
		for lod: Variant in JsonUtil.get_array(surface, "lods"):
			var level: Dictionary = lod
			var raw: PackedByteArray = level["index_data"]
			levels.append(_order(raw, corners.size()))
		assert_eq(levels.size(), 4, "%s has its lighter levels" % id)
		for level: int in range(levels.size()):
			assert_true(levels[level].size() >= 60, "%s: level %d has %d corners" % [id, level, levels[level].size()])
			var turned: int = _turned_round(corners, normals, levels[level])          # a few in a stem's sharpest bends
			assert_true(turned * 200 < levels[level].size() / 3, "%s, level %d: %d faces turn their back to the light" % [id, level, turned])
			var spot: Vector3 = Vector3.INF
			for glass: PackedVector3Array in openings:
				var near: PackedVector3Array = _within(corners, levels[level], _bounds(glass).grow(LEAF_REACH + 1.0))
				if spot == Vector3.INF and not near.is_empty():
					spot = _leaf_before(near, [glass])
			assert_eq(spot, Vector3.INF, "%s, level %d: something of it hangs before the opening at %s" % [id, level, spot])
	assert_true(plants.size() >= 10, "ivy grows in the village (%d plants)" % plants.size())


## Every plant stands in the ground before its house and not in the air.
func test_ivy_is_rooted() -> void:
	var field: HeightField = HeightField.load_default()
	var poses: Dictionary[String, Vector3] = {}
	var pois: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS))
	for entry: Variant in JsonUtil.get_array(pois, "pois"):
		var poi: Dictionary = entry
		poses[JsonUtil.get_string(poi, "id")] = Vector3(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"), JsonUtil.get_float(poi, "yaw"))
	var ivy: WallIvy = WallIvy.new()
	ivy.build(poses, field, Vector3.ZERO)
	assert_true(ivy.get_child_count() >= 10, "%d plants" % ivy.get_child_count())
	for node: Node in ivy.get_children():
		var plant: MeshInstance3D = node as MeshInstance3D
		var corners: PackedVector3Array = (plant.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var lowest: Vector3 = Vector3(0.0, INF, 0.0)
		for p: Vector3 in corners:
			if p.y < lowest.y:
				lowest = p
		var at: Vector3 = plant.transform * lowest
		var over: float = at.y - field.height_at(at.x, at.z)
		assert_true(over < 0.0 and over > -0.4, "%s: its foot is %.2f m over the ground" % [plant.name, over])
	ivy.free()


## How many triangles run the wrong way round for their normals. The material draws both sides, so nothing is missing then, but the engine
## turns those normals over and a lamp before the wall leaves the leaf black.
static func _turned_round(corners: PackedVector3Array, normals: PackedVector3Array, order: PackedInt32Array) -> int:
	var out: int = 0
	for i: int in range(0, order.size(), 3):
		var a: Vector3 = corners[order[i]]
		var face: Vector3 = (corners[order[i + 2]] - a).cross(corners[order[i + 1]] - a)
		if face.dot(normals[order[i]] + normals[order[i + 1]] + normals[order[i + 2]]) < -0.0000001:
			out += 1
	return out


## The triangles with their first corner in `box`: a leaf or a far sprig is less than a metre long.
static func _within(corners: PackedVector3Array, order: PackedInt32Array, box: AABB) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in range(0, order.size(), 3):
		if box.has_point(corners[order[i]]):
			out.append_array([corners[order[i]], corners[order[i + 1]], corners[order[i + 2]]])
	return out


static func _order(data: PackedByteArray, corners: int) -> PackedInt32Array:
	if corners > 65535:
		return data.to_int32_array()
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(data.size() >> 1)
	for i: int in range(out.size()):
		out[i] = data.decode_u16(i * 2)
	return out


## The check itself: a vine laid over a window of a house is found, the same vine beside the house is not.
func test_a_vine_before_a_window_is_found() -> void:
	var path: String = VillageBuilder.module_path("mk/prop-vine1")
	var openings: Array[PackedVector3Array] = _openings_of("poi_house_2")
	assert_true(openings.size() >= 5, "panes and door of the house (%d)" % openings.size())
	var root: Node3D = (load(SOURCES + "poi_house_2.tscn") as PackedScene).instantiate() as Node3D
	var tried: int = 0
	for node: Node in root.get_children():
		if not node.scene_file_path.contains("_window-wide-") and not node.scene_file_path.contains("_window-thin-"):
			continue
		tried += 1
		var window: Transform3D = (node as Node3D).transform
		assert_ne(_leaf_before(_leaves(path, window * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.6, 0.06))), openings), Vector3.INF, "%s is covered" % node.name)
	assert_true(tried > 0, "windows were tried")
	assert_eq(_leaf_before(_leaves(path, Transform3D(Basis.IDENTITY, Vector3(30.0, 2.6, 0.0))), openings), Vector3.INF)
	root.free()


func _leaves(path: String, xf: Transform3D) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	_collect(node, xf * node.transform, out)
	node.free()
	return out


## The triangles of each pane and door of a place, one list for each.
func _openings_of(id: String) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	if id == "poi_inn":
		var inn: Node3D = (load(INN) as PackedScene).instantiate() as Node3D
		_glass(inn, Transform3D.IDENTITY, out)
		inn.free()
		return out
	var root: Node3D = (load(SOURCES + id + ".tscn") as PackedScene).instantiate() as Node3D
	for child: Node in root.get_children():
		var part: Node3D = child as Node3D
		if part == null:
			continue
		if child is Door or child.scene_file_path.contains("doors-gothic-arch"):
			var faces: PackedVector3Array = PackedVector3Array()
			_collect(child, Transform3D.IDENTITY, faces)
			var box: AABB = _bounds(faces)
			var a: Vector3 = part.transform * box.position
			var b: Vector3 = part.transform * (box.position + Vector3(box.size.x, 0.0, 0.0))
			var c: Vector3 = part.transform * (box.position + Vector3(box.size.x, box.size.y, 0.0))
			var d: Vector3 = part.transform * (box.position + Vector3(0.0, box.size.y, 0.0))
			out.append(PackedVector3Array([a, c, b, a, d, c]))
		else:
			_glass(child, part.transform, out)
	root.free()
	return out


## Adds the panes of a model: the surfaces of glass and of lit glass, a list for every eight triangles.
static func _glass(node: Node, xf: Transform3D, into: Array[PackedVector3Array]) -> void:
	var mesh_node: MeshInstance3D = node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh is ArrayMesh:
		for s: int in range(mesh_node.mesh.get_surface_count()):
			var mat: Material = mesh_node.material_override if mesh_node.material_override != null else mesh_node.mesh.surface_get_material(s)
			if mat == null or not (mat.resource_path.ends_with("mat_glass.tres") or mat.resource_path.ends_with("window_glow.tres")):
				continue
			var arrays: Array = mesh_node.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				indices = arrays[Mesh.ARRAY_INDEX]
			else:
				indices = PackedInt32Array(range(verts.size()))
			var part: PackedVector3Array = PackedVector3Array()
			for i: int in range(indices.size()):
				part.append(xf * verts[indices[i]])
				if part.size() == 24 or i == indices.size() - 1:
					into.append(part)
					part = PackedVector3Array()
	for child: Node in node.get_children():
		var inner: Node3D = child as Node3D
		_glass(child, xf * inner.transform if inner != null else xf, into)


## The middle of the first opening with a leaf before it, INF when there is none.
static func _leaf_before(leaves: PackedVector3Array, openings: Array[PackedVector3Array]) -> Vector3:
	var room: AABB = _bounds(leaves).grow(LEAF_REACH)
	for glass: PackedVector3Array in openings:
		if not room.intersects(_bounds(glass).grow(0.01)):
			continue
		for i: int in range(0, glass.size(), 3):
			var out_dir: Vector3 = (glass[i + 2] - glass[i]).cross(glass[i + 1] - glass[i]).normalized()
			if out_dir == Vector3.ZERO:
				continue
			var right: Vector3 = (Vector3.UP if absf(out_dir.y) < 0.9 else Vector3.RIGHT).cross(out_dir).normalized()
			var up: Vector3 = out_dir.cross(right)
			var pane: PackedVector2Array = PackedVector2Array()
			for k: int in range(3):
				pane.append(Vector2(glass[i + k].dot(right), glass[i + k].dot(up)))
			var flat: Rect2 = Rect2(pane[0], Vector2.ZERO).expand(pane[1]).expand(pane[2])
			for j: int in range(0, leaves.size(), 3):
				var leaf: PackedVector2Array = PackedVector2Array()
				var near: float = INF
				var far: float = -INF
				for k: int in range(3):
					var off: float = (leaves[j + k] - glass[i]).dot(out_dir)
					near = minf(near, off)
					far = maxf(far, off)
					leaf.append(Vector2(leaves[j + k].dot(right), leaves[j + k].dot(up)))
				if far < 0.0 or near > LEAF_REACH or not Rect2(leaf[0], Vector2.ZERO).expand(leaf[1]).expand(leaf[2]).intersects(flat):
					continue
				if not Geometry2D.intersect_polygons(pane, leaf).is_empty():
					return _bounds(glass).get_center()
	return Vector3.INF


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
		var faces: PackedVector3Array = xf * mesh_node.mesh.get_faces()
		into.append_array(faces)
		# Clear glass is drawn from both sides.
		if mesh_node.material_override != null and mesh_node.material_override.resource_path.ends_with("_window_glow.tres"):
			faces.reverse()
			into.append_array(faces)
	for child: Node in node.get_children():
		var inner: Node3D = child as Node3D
		_collect(child, xf * inner.transform if inner != null else xf, into)
