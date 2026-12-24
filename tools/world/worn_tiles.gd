class_name WornTiles
extends RefCounted
## MOOD-7: breaks the perfect zigzag of a kit roof's eaves. The kit's tiles are one corrugated sheet that rests on boards, so its
## columns can be shortened (the last tile is gone, the boards show) or drawn out (a tile slipped) without a hole into the loft.
## A few loose tiles lie crooked on the lowest slope. Used by tools/world/build_inn.gd; the same input gives the same mesh.

const ROOF: String = "roof-round-tiles-6x10"
## The crowns of the sheet's columns along the eave.
const CROWNS: Array[float] = [-5.41, -4.92, -4.41, -3.91, -3.41, -2.90, -2.40, -1.89, -1.38, -0.84, -0.32, 0.20, 0.73, 1.25, 1.77, 2.30,
		2.82, 3.35, 3.87, 4.39, 4.92, 5.44]
const EAVE: float = 3.75                  # beyond this x the lower edge of the last course
const DOWN: Vector3 = Vector3(0.59, -0.807, 0.0)   # the slope at the eave
## Column from the left end : metres down the slope (minus = up, the tile is gone). Two sides, never the same.
## The two outer columns at each end hang past the gable with no boards under them: they stay, or the sky shows through.
const MOVED: Array[Dictionary] = [
	{3: -0.34, 4: 0.05, 6: 0.05, 7: 0.21, 8: -0.07, 11: 0.06, 13: -0.30, 14: -0.36, 17: 0.17, 18: -0.08, 19: 0.19},
	{2: 0.08, 3: -0.32, 5: 0.20, 6: -0.08, 9: -0.33, 10: -0.24, 12: 0.07, 15: 0.23, 16: 0.05, 18: -0.28}]
## Loose tiles: metres along the eave, metres up the slope from its edge, turn in degrees.
const LOOSE: Array[Dictionary] = [
	{"z": -3.62, "up": -0.06, "turn": 21.0}, {"z": 1.52, "up": 0.42, "turn": -27.0}, {"z": 4.1, "up": -0.12, "turn": 13.0}]
const TILE_SIZE: Vector2 = Vector2(0.27, 0.44)


## Surface `s` of the kit roof as a mesh of its own, worn along both eaves (at x = +4 and -4 of the roof's frame).
static func worn(mesh: Mesh, s: int) -> ArrayMesh:
	var arrays: Array = mesh.surface_get_arrays(s)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out: SurfaceTool = SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for i: int in range(0, index.size(), 3):
		var middle: Vector3 = (verts[index[i]] + verts[index[i + 1]] + verts[index[i + 2]]) / 3.0
		var moved: float = shift_at(middle.x, middle.z)
		for k: int in range(3):
			var v: int = index[i + k]
			var at: Vector3 = verts[v]
			if absf(at.x) > EAVE:
				at += Vector3(DOWN.x * signf(at.x), DOWN.y, 0.0) * moved
			out.set_normal(normals[v])
			out.set_uv(uvs[v])
			out.set_uv2(uv2s[v])
			out.add_vertex(at)
	for tile: Dictionary in LOOSE:
		_loose(out, tile, 1.0)
		_loose(out, tile, -1.0)
	out.index()
	return out.commit()


## How far the column at `z` on the side of `x` has moved down its slope.
static func shift_at(x: float, z: float) -> float:
	var column: int = 0
	for i: int in range(CROWNS.size()):
		if absf(CROWNS[i] - z) < absf(CROWNS[column] - z):
			column = i
	return MOVED[0 if x > 0.0 else 1].get(column, 0.0)


## One round tile, lying crooked on the slope of `side_x` (the other one turned half round): a low arch, closed below.
static func _loose(out: SurfaceTool, tile: Dictionary, side_x: float) -> void:
	var z: float = tile["z"]
	var up: float = tile["up"]
	var turn: float = tile["turn"]
	var edge: Vector3 = Vector3(4.06, -0.40, z)
	var normal: Vector3 = Vector3(-DOWN.y, DOWN.x, 0.0)
	var down: Vector3 = DOWN.rotated(normal, deg_to_rad(turn))
	var side: Vector3 = down.cross(normal)
	var middle: Vector3 = edge - DOWN * (up + TILE_SIZE.y * 0.5) + normal * -0.02
	var ring: Array[Vector3] = []
	for x: float in [-0.5, -0.27, 0.0, 0.27, 0.5]:
		ring.append(side * x * TILE_SIZE.x + normal * 0.075 * (1.0 - 4.0 * x * x))
	for i: int in range(4):
		var a: Vector3 = middle + ring[i]
		var b: Vector3 = middle + ring[i + 1]
		var half: Vector3 = down * TILE_SIZE.y * 0.5
		var face: Vector3 = (b - a).cross(down).normalized()
		if face.dot(normal) < 0.0:
			face = -face
		_quad(out, [a - half, b - half, b + half, a + half], face, side_x)
	# closed at both ends and below: a tile that sticks out over the eave is seen from there
	for end: float in [-0.5, 0.5]:
		var along: Vector3 = middle + down * TILE_SIZE.y * end
		for i: int in range(1, 4):
			_triangle(out, [along + ring[0], along + ring[i], along + ring[i + 1]], down * signf(end), side_x)
	var left: Vector3 = middle + ring[0]
	var right: Vector3 = middle + ring[4]
	var length: Vector3 = down * TILE_SIZE.y * 0.5
	_quad(out, [left - length, right - length, right + length, left + length], -normal, side_x)


static func _quad(out: SurfaceTool, corners: Array[Vector3], facing: Vector3, side_x: float) -> void:
	_triangle(out, [corners[0], corners[1], corners[2]], facing, side_x)
	_triangle(out, [corners[0], corners[2], corners[3]], facing, side_x)


static func _triangle(out: SurfaceTool, corners: Array[Vector3], facing: Vector3, side_x: float) -> void:
	var half_turn: Vector3 = Vector3(side_x, 1.0, side_x)
	var normal: Vector3 = facing * half_turn
	var c: Array[Vector3] = []
	for corner: Vector3 in corners:
		c.append(corner * half_turn)
	if (c[1] - c[0]).cross(c[2] - c[0]).dot(normal) > 0.0:      # Godot's front faces run clockwise
		c.reverse()
	for corner: Vector3 in c:
		out.set_normal(normal)
		out.set_uv(Vector2(corner.z, corner.y))
		out.set_uv2(Vector2.ZERO)
		out.add_vertex(corner)
