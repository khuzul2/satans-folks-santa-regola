class_name NavSolids
extends RefCounted
## P3-103: the solids of the instanced slice world, read from the real colliders on layer `world` (houses, fences,
## dressing, rocks, trunks, boundary walls), as input for the navigation bake. Doors are on layer `door` and are not
## solids. The terrain itself comes from the HeightField (BakeNav).
##
## Two kinds of input per shape:
## - faces (concave shapes and boxes): floors, walls, what is overhead;
## - a projected obstruction (box, convex, cylinder): the footprint where no body can stand. Without it a hollow trunk
##   or boulder leaves walkable ground inside, and a fence thinner than a voxel may leave none blocked.
## A thin or flush shape is a floor, not an obstacle, and gets no obstruction.

const FLUSH_TOP: float = 0.15       # a shape whose top is this little above the ground is walked over
const THIN: float = 0.15            # a shape this thin is a plank floor
const BURIED: float = 0.5           # a face this far under the ground is not a floor on it
const HEAD_ROOM: float = 1.8        # anything with its underside below this over the ground blocks the way
const FOOTPRINT_GROW: float = 0.13  # about half a voxel: a thin wall still marks its cells
## Trunks and rocks get more: a walker cuts a corner by up to its 0.5 m corner distance (CombatActor), and on a round
## solid in the open that left it pushing against the rock, its path turning left and right of it (P3-103).
const ROUND_GROW: float = 0.3
const CIRCLE_SIDES: int = 10
const CIRCLE_SIDES_SMALL: int = 6   # a trunk: fewer corners, far fewer polygons in the woods
const WIDE_ROUND_M: float = 0.8
const ROUND_META: StringName = &"round_solid"   # set on a convex shape that stands in the open like a trunk: a boulder

## One entry per shape: {box: AABB (world), faces: PackedVector3Array (world), hull: PackedVector3Array, from: float, height: float}
var entries: Array[Dictionary] = []
var shape_count: int = 0
var obstruction_count: int = 0
var walls: Array[AABB] = []        # the boxes of the concave shapes: the houses' walls
var _field: HeightField


func _init(field: HeightField) -> void:
	_field = field


func collect(root: Node) -> void:
	for n: Node in root.find_children("*", "StaticBody3D", true, false):
		var body: StaticBody3D = n as StaticBody3D
		if body.collision_layer & Layers.WORLD == 0:
			continue
		for id: int in body.get_shape_owners():
			if body.is_shape_owner_disabled(id):
				continue
			for i: int in range(body.shape_owner_get_shape_count(id)):
				_add(body.shape_owner_get_shape(id, i), body.global_transform * body.shape_owner_get_transform(id))


func _add(shape: Shape3D, xf: Transform3D) -> void:
	var faces: PackedVector3Array = PackedVector3Array()
	var points: PackedVector3Array = PackedVector3Array()
	if shape is ConcavePolygonShape3D:
		for v: Vector3 in (shape as ConcavePolygonShape3D).get_faces():
			faces.append(xf * v)
	elif shape is BoxShape3D:
		var half: Vector3 = (shape as BoxShape3D).size * 0.5
		for k: int in range(8):
			points.append(xf * Vector3(half.x if k & 1 else -half.x, half.y if k & 2 else -half.y, half.z if k & 4 else -half.z))
		faces = _box_faces(points)
	elif shape is ConvexPolygonShape3D:
		for v: Vector3 in (shape as ConvexPolygonShape3D).points:
			points.append(xf * v)
	elif shape is CylinderShape3D:
		var cyl: CylinderShape3D = shape as CylinderShape3D
		var sides: int = CIRCLE_SIDES if cyl.radius >= WIDE_ROUND_M else CIRCLE_SIDES_SMALL
		for k: int in range(sides):
			var a: float = TAU * float(k) / float(sides)
			# circumscribed polygon, so that the whole round is inside it
			var r: float = cyl.radius / cos(PI / float(sides))
			points.append(xf * Vector3(cos(a) * r, -cyl.height * 0.5, sin(a) * r))
			points.append(xf * Vector3(cos(a) * r, cyl.height * 0.5, sin(a) * r))
	else:
		push_error("NavSolids: unknown shape %s" % shape.get_class())
		return
	var all: PackedVector3Array = points if not points.is_empty() else faces
	faces = _without_flush(faces)
	if all.is_empty():
		return
	shape_count += 1
	var box: AABB = AABB(all[0], Vector3.ZERO)
	for v: Vector3 in all:
		box = box.expand(v)
	if shape is ConcavePolygonShape3D:
		walls.append(box)
	var entry: Dictionary = {"box": box.grow(ROUND_GROW), "faces": faces, "hull": PackedVector3Array(), "from": 0.0, "height": 0.0}
	if not points.is_empty():
		_obstruction(entry, points, box, ROUND_GROW if shape is CylinderShape3D or shape.has_meta(ROUND_META) else FOOTPRINT_GROW)
	entries.append(entry)


func _obstruction(entry: Dictionary, points: PackedVector3Array, box: AABB, grow: float) -> void:
	var flat: PackedVector2Array = PackedVector2Array()
	for v: Vector3 in points:
		flat.append(Vector2(v.x, v.z))
	var hull: PackedVector2Array = Geometry2D.convex_hull(flat)
	if hull.size() < 4:
		return
	hull.remove_at(hull.size() - 1)
	var lo: float = INF
	var hi: float = -INF
	var centre: Vector2 = Vector2.ZERO
	for p: Vector2 in hull:
		centre += p / float(hull.size())
	for p: Vector2 in hull + PackedVector2Array([centre]):
		var h: float = _field.height_at(p.x, p.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	if box.size.y <= THIN or box.end.y - hi <= FLUSH_TOP:
		return
	var grown: Array[PackedVector2Array] = Geometry2D.offset_polygon(hull, grow)
	if grown.is_empty():
		return
	var out: PackedVector3Array = PackedVector3Array()
	for p: Vector2 in grown[0]:
		out.append(Vector3(p.x, 0.0, p.y))
	var from: float = lo - 0.3 if box.position.y - lo < HEAD_ROOM else box.position.y - 0.1
	entry["hull"] = out
	entry["from"] = from
	entry["height"] = box.end.y + 0.35 - from                # over its own top, whatever the voxel rounding
	obstruction_count += 1


## Triangles that lie flush with the ground (plank and brick floors) are left out: the terrain carries the walker
## there, and two surfaces a few centimetres apart confuse the voxels (half the inn floor came out unwalkable).
func _without_flush(faces: PackedVector3Array) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for k: int in range(0, faces.size(), 3):
		var flush: bool = true
		for j: int in range(3):
			var v: Vector3 = faces[k + j]
			var over: float = v.y - _field.height_at(v.x, v.z)
			if over > FLUSH_TOP or over < -BURIED:
				flush = false
				break
		if not flush:
			out.append_array(faces.slice(k, k + 3))
	return out


static func _box_faces(c: PackedVector3Array) -> PackedVector3Array:
	var centre: Vector3 = (c[0] + c[7]) * 0.5
	var out: PackedVector3Array = PackedVector3Array()
	for q: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		var i0: int = q[0]
		var i1: int = q[1]
		var i2: int = q[2]
		var i3: int = q[3]
		for tri: Array in [[i0, i1, i2], [i0, i2, i3]]:
			var a: int = tri[0]
			var b: int = tri[1]
			var d: int = tri[2]
			var outward: Vector3 = (c[a] + c[b] + c[d]) / 3.0 - centre
			# Godot's front face is clockwise: the cross product of its edges points inward.
			if (c[b] - c[a]).cross(c[d] - c[a]).dot(outward) > 0.0:
				out.append_array(PackedVector3Array([c[a], c[d], c[b]]))
			else:
				out.append_array(PackedVector3Array([c[a], c[b], c[d]]))
	return out


## Adds what stands inside `area` (world) to `data`, in coordinates relative to `origin`.
func feed(data: NavigationMeshSourceGeometryData3D, area: AABB, origin: Vector3) -> void:
	var faces: PackedVector3Array = PackedVector3Array()
	for entry: Dictionary in entries:
		var box: AABB = entry["box"]
		if not area.intersects(box):
			continue
		var tris: PackedVector3Array = entry["faces"]
		for v: Vector3 in tris:
			faces.append(v - origin)
		var hull: PackedVector3Array = entry["hull"]
		if hull.is_empty():
			continue
		var local: PackedVector3Array = PackedVector3Array()
		for v: Vector3 in hull:
			local.append(v - origin)
		var from: float = entry["from"]
		var height: float = entry["height"]
		data.add_projected_obstruction(local, from - origin.y, height, false)
	if not faces.is_empty():
		data.add_faces(faces, Transform3D.IDENTITY)
