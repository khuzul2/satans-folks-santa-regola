class_name NavIslands
extends RefCounted
## P3-103: walkable islands of the baked chunk meshes that nobody can stand on are taken out again: roofs and table
## tops (high over the terrain), the floors of shut houses (inside the walls' box) and pockets too small to matter
## (inside a trunk or a boulder). Polygons are joined inside a chunk by shared edges and across chunk edges by
## overlapping border edges. The largest component always stays, and so does every one that holds one of
## `keep_points` (the inn, the churchyard behind its gate); open country cut off by slopes stays too.

const POCKET_M2: float = 40.0
const HIGH_M: float = 0.7          # mean height over the terrain from which an island is on something
const INDOOR_SHARE: float = 0.5    # of its area inside a house's walls: it is the floor of that house
const EDGE_EPS: float = 0.05
const BORDER_RISE_M: float = 1.0
const KEEP_POINT_M: float = 0.6

var dropped: int = 0
var dropped_area: float = 0.0
var kept_areas: Array[float] = []

var _parent: PackedInt32Array = PackedInt32Array()


func _find(i: int) -> int:
	while _parent[i] != i:
		_parent[i] = _parent[_parent[i]]
		i = _parent[i]
	return i


func _join(a: int, b: int) -> void:
	_parent[_find(a)] = _find(b)


## `meshes` maps chunk index (Vector2i) to its NavigationMesh in chunk-local coordinates; they are changed in place.
func prune(meshes: Dictionary[Vector2i, NavigationMesh], keep_points: Array[Vector3], walls: Array[AABB],
		field: HeightField) -> void:
	var polys: Array[PackedVector3Array] = []      # world vertices
	var owner: Array[Vector2i] = []
	var borders: Dictionary = {}                   # [axis, line] -> Array of [from, to, y, poly]
	for key: Vector2i in meshes:
		var mesh: NavigationMesh = meshes[key]
		var origin: Vector3 = TerrainConsts.chunk_origin(key.x, key.y)
		var verts: PackedVector3Array = mesh.get_vertices()
		var edges: Dictionary = {}
		for p: int in range(mesh.get_polygon_count()):
			var index: int = polys.size()
			var loop: PackedInt32Array = mesh.get_polygon(p)
			var world: PackedVector3Array = PackedVector3Array()
			for v: int in loop:
				world.append(verts[v] + origin)
			polys.append(world)
			owner.append(key)
			_parent.append(index)
			for k: int in range(loop.size()):
				var a: Vector3 = world[k]
				var b: Vector3 = world[(k + 1) % loop.size()]
				var ends: Array[Vector3i] = [Vector3i((a * 100.0).round()), Vector3i((b * 100.0).round())]
				ends.sort()
				if edges.has(ends):
					var other: int = edges[ends]
					_join(index, other)
				else:
					edges[ends] = index
				for axis: int in [0, 2]:
					var line: float = a[axis]
					var rel: float = line - origin[axis]
					if absf(line - b[axis]) > EDGE_EPS or (absf(rel) > EDGE_EPS and absf(rel - TerrainConsts.CHUNK_SIZE) > EDGE_EPS):
						continue
					var along: int = 2 - axis
					var at: Vector2i = Vector2i(axis, roundi(line))
					if not borders.has(at):
						borders[at] = []
					var list: Array = borders[at]
					list.append([minf(a[along], b[along]), maxf(a[along], b[along]), (a.y + b.y) * 0.5, index])
	for at: Vector2i in borders:
		var list: Array = borders[at]
		for i: int in range(list.size()):
			for j: int in range(i + 1, list.size()):
				var e: Array = list[i]
				var f: Array = list[j]
				var pi_e: int = e[3]
				var pi_f: int = f[3]
				if owner[pi_e] == owner[pi_f]:
					continue
				var e0: float = e[0]
				var e1: float = e[1]
				var f0: float = f[0]
				var f1: float = f[1]
				var ey: float = e[2]
				var fy: float = f[2]
				if minf(e1, f1) - maxf(e0, f0) > EDGE_EPS and absf(ey - fy) < BORDER_RISE_M:
					_join(pi_e, pi_f)
	_drop(meshes, polys, keep_points, walls, field)


func _drop(meshes: Dictionary[Vector2i, NavigationMesh], polys: Array[PackedVector3Array], keep_points: Array[Vector3],
		walls: Array[AABB], field: HeightField) -> void:
	var area: Dictionary[int, float] = {}
	var indoor: Dictionary[int, float] = {}
	var rise: Dictionary[int, float] = {}
	for i: int in range(polys.size()):
		var world: PackedVector3Array = polys[i]
		var sum: float = 0.0
		for k: int in range(1, world.size() - 1):
			sum += (world[k] - world[0]).cross(world[k + 1] - world[0]).length() * 0.5
		var root: int = _find(i)
		var before: float = area.get(root, 0.0)
		area[root] = before + sum
		var centre: Vector3 = Vector3.ZERO
		for v: Vector3 in world:
			centre += v / float(world.size())
		var over: float = rise.get(root, 0.0)
		rise[root] = over + sum * (centre.y - field.height_at(centre.x, centre.z))
		for box: AABB in walls:
			if box.has_point(centre):
				var inside: float = indoor.get(root, 0.0)
				indoor[root] = inside + sum
				break
	var keep: Dictionary[int, bool] = {}
	var main: int = -1
	for root: int in area:
		if main < 0 or area[root] > area[main]:
			main = root
		var within: float = indoor.get(root, 0.0)
		if area[root] >= POCKET_M2 and rise[root] / area[root] < HIGH_M and within < area[root] * INDOOR_SHARE:
			keep[root] = true
	keep[main] = true
	for point: Vector3 in keep_points:
		var found: bool = false
		for i: int in range(polys.size()):
			if _covers(polys[i], point):
				keep[_find(i)] = true
				found = true
		if not found:
			push_error("NavIslands: no walkable ground at keep point %s" % point)
	for root: int in area:
		if keep.has(root):
			kept_areas.append(area[root])
		else:
			dropped += 1
			dropped_area += area[root]
	var cursor: int = 0
	for key: Vector2i in meshes:
		var mesh: NavigationMesh = meshes[key]
		var kept: Array[PackedInt32Array] = []
		for p: int in range(mesh.get_polygon_count()):
			if keep.has(_find(cursor)):
				kept.append(mesh.get_polygon(p))
			cursor += 1
		if kept.size() == mesh.get_polygon_count():
			continue
		# only the vertices still in use, in their old order
		var verts: PackedVector3Array = mesh.get_vertices()
		var remap: Dictionary[int, int] = {}
		var used: PackedVector3Array = PackedVector3Array()
		var loops: Array[PackedInt32Array] = []
		for loop: PackedInt32Array in kept:
			var next: PackedInt32Array = PackedInt32Array()
			for v: int in loop:
				if not remap.has(v):
					remap[v] = used.size()
					used.append(verts[v])
				next.append(remap[v])
			loops.append(next)
		mesh.clear_polygons()
		mesh.set_vertices(used)
		for loop: PackedInt32Array in loops:
			mesh.add_polygon(loop)


static func _covers(world: PackedVector3Array, point: Vector3) -> bool:
	var flat: PackedVector2Array = PackedVector2Array()
	var y: float = 0.0
	for v: Vector3 in world:
		flat.append(Vector2(v.x, v.z))
		y += v.y / float(world.size())
	if absf(y - point.y) > KEEP_POINT_M + 0.5:
		return false
	return Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), flat)
