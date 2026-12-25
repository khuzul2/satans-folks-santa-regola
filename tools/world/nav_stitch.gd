class_name NavStitch
extends RefCounted
## P3-103: makes neighbouring chunk meshes meet vertex for vertex. Each chunk is simplified on its own, so with many
## solids one side of a chunk edge has one long polygon edge where the other has several, at other heights, and the
## navigation server does not join them (the village came apart from the arrival wood). Here every vertex on a chunk
## edge is set on the terrain and given to the polygons of the other side as well.

const EDGE_EPS: float = 0.05
const PASSAGE_HALF_M: float = 0.08      # half the width of the strip through a gap: a body keeps to the gap's middle

var added: int = 0


## `meshes` maps chunk index to its NavigationMesh in chunk-local coordinates; they are changed in place.
func stitch(meshes: Dictionary[Vector2i, NavigationMesh], field: HeightField) -> void:
	var on_line: Dictionary[Vector2i, Array] = {}     # [axis, line] -> the positions along it
	for key: Vector2i in meshes:
		var origin: Vector3 = TerrainConsts.chunk_origin(key.x, key.y)
		for v: Vector3 in meshes[key].get_vertices():
			for at: Vector2i in _lines(v, origin):
				if not on_line.has(at):
					on_line[at] = []
				var list: Array = on_line[at]
				var along: float = v[2 - at.x] + origin[2 - at.x]
				if not list.has(along):
					list.append(along)
	for key: Vector2i in meshes:
		_apply(meshes[key], TerrainConsts.chunk_origin(key.x, key.y), on_line, field)


## The chunk edges a local vertex lies on, as [axis (0 = x, 2 = z), world line].
static func _lines(v: Vector3, origin: Vector3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for axis: int in [0, 2]:
		if absf(v[axis]) < EDGE_EPS or absf(v[axis] - TerrainConsts.CHUNK_SIZE) < EDGE_EPS:
			out.append(Vector2i(axis, roundi(v[axis] + origin[axis])))
	return out


func _apply(mesh: NavigationMesh, origin: Vector3, on_line: Dictionary[Vector2i, Array], field: HeightField) -> void:
	var verts: PackedVector3Array = mesh.get_vertices()
	for i: int in range(verts.size()):
		if not _lines(verts[i], origin).is_empty():
			verts[i].y = field.height_at(verts[i].x + origin.x, verts[i].z + origin.z)
	var index: Dictionary[Vector3i, int] = {}
	for i: int in range(verts.size()):
		index[Vector3i((verts[i] * 100.0).round())] = i
	var loops: Array[PackedInt32Array] = []
	for p: int in range(mesh.get_polygon_count()):
		var loop: PackedInt32Array = mesh.get_polygon(p)
		var out: PackedInt32Array = PackedInt32Array()
		for k: int in range(loop.size()):
			var a: Vector3 = verts[loop[k]]
			var b: Vector3 = verts[loop[(k + 1) % loop.size()]]
			out.append(loop[k])
			for at: Vector2i in _lines(a, origin):
				if not _lines(b, origin).has(at):
					continue
				var along: int = 2 - at.x
				var from: float = a[along] + origin[along]
				var to: float = b[along] + origin[along]
				var between: Array[float] = []
				for s: float in on_line[at]:
					if s > minf(from, to) + EDGE_EPS and s < maxf(from, to) - EDGE_EPS:
						between.append(s)
				between.sort()
				if to < from:
					between.reverse()
				for s: float in between:
					var v: Vector3 = a
					v[along] = s - origin[along]
					v.y = field.height_at(v.x + origin.x, v.z + origin.z)
					var id: Vector3i = Vector3i((v * 100.0).round())
					if not index.has(id):
						index[id] = verts.size()
						verts.append(v)
						added += 1
					out.append(index[id])
		loops.append(out)
	mesh.clear_polygons()
	mesh.set_vertices(verts)
	for loop: PackedInt32Array in loops:
		mesh.add_polygon(loop)


## Joins the walkable ground on the two sides of a gap that a body fits through but the bake closes (a 1 m gate: the
## mesh keeps 0.5 m from both posts). A narrow four-cornered polygon is put between the mesh edges that the line from
## `from` to `to` (world, the gap between them) runs into, and its corners are given to the polygons on those edges. A
## NavigationLink3D did not do: a walker half way through was closer to the mesh behind it than its corner distance,
## turned back, and stood in the gap. False when there is no mesh edge on one side.
static func passage(meshes: Dictionary[Vector2i, NavigationMesh], from: Vector3, to: Vector3) -> bool:
	var middle: Vector3 = (from + to) * 0.5
	var key: Vector2i = Vector2i(floori((middle.x + TerrainConsts.WORLD_HALF) / TerrainConsts.CHUNK_SIZE),
			floori((middle.z + TerrainConsts.WORLD_HALF) / TerrainConsts.CHUNK_SIZE))
	if not meshes.has(key):
		return false
	var mesh: NavigationMesh = meshes[key]
	var origin: Vector3 = TerrainConsts.chunk_origin(key.x, key.y)
	var verts: PackedVector3Array = mesh.get_vertices()
	var loops: Array[PackedInt32Array] = []
	var used: Dictionary[Vector2i, int] = {}
	for p: int in range(mesh.get_polygon_count()):
		var loop: PackedInt32Array = mesh.get_polygon(p)
		loops.append(loop)
		for k: int in range(loop.size()):
			var edge: Vector2i = _edge(loop[k], loop[(k + 1) % loop.size()])
			var n: int = used.get(edge, 0)
			used[edge] = n + 1
	var strip: PackedInt32Array = PackedInt32Array()
	for side: Array in [[from, to], [to, from]]:
		var outer: Vector3 = side[0]
		var start: Vector2 = Vector2(middle.x - origin.x, middle.z - origin.z)
		var end: Vector2 = Vector2(outer.x - origin.x, outer.z - origin.z)
		var best: float = INF
		var host: int = -1
		var corner: int = -1
		var at: Vector3 = Vector3.ZERO
		for p: int in range(loops.size()):
			var loop: PackedInt32Array = loops[p]
			for k: int in range(loop.size()):
				var a: Vector3 = verts[loop[k]]
				var b: Vector3 = verts[loop[(k + 1) % loop.size()]]
				if used.get(_edge(loop[k], loop[(k + 1) % loop.size()]), 0) != 1:
					continue
				var hit: Variant = Geometry2D.segment_intersects_segment(start, end, Vector2(a.x, a.z), Vector2(b.x, b.z))
				if hit == null:
					continue
				var point: Vector2 = hit
				if point.distance_to(start) < best:
					best = point.distance_to(start)
					host = p
					corner = k
					var t: float = point.distance_to(Vector2(a.x, a.z)) / maxf(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)), 0.001)
					at = a.lerp(b, t)
		if host < 0:
			return false
		var loop_host: PackedInt32Array = loops[host]
		var a_end: Vector3 = verts[loop_host[corner]]
		var b_end: Vector3 = verts[loop_host[(corner + 1) % loop_host.size()]]
		var along: Vector3 = (b_end - a_end).normalized()
		var first: Vector3 = at - along * minf(PASSAGE_HALF_M, at.distance_to(a_end) - 0.01)
		var second: Vector3 = at + along * minf(PASSAGE_HALF_M, at.distance_to(b_end) - 0.01)
		var i_first: int = verts.size()
		verts.append(first)
		verts.append(second)
		loop_host.insert(corner + 1, i_first)
		loop_host.insert(corner + 2, i_first + 1)
		loops[host] = loop_host
		# seen from the other side of the shared edge, the strip walks it the other way round
		strip.append(i_first + 1)
		strip.append(i_first)
	loops.append(strip)
	mesh.clear_polygons()
	mesh.set_vertices(verts)
	for loop: PackedInt32Array in loops:
		mesh.add_polygon(loop)
	return true


static func _edge(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))
