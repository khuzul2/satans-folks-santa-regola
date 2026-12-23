class_name BackdropGround
extends RefCounted
## The surface of the near backdrop ring, read back from its mesh, so that trees stand exactly on what is drawn
## (tools/world/build_terrain.gd builds it: 16 m cells split along the same diagonal).

const MESH_PATH: String = "res://scenes/world/chunks/backdrop_near.res"
const CELL: float = 16.0

var _heights: Dictionary = {}            # Vector2i grid corner -> height
var _cells: Dictionary = {}              # Vector2i lower corner -> true (cells that have a surface)


static func load_near() -> BackdropGround:
	var ground: BackdropGround = BackdropGround.new()
	ground._read(load(MESH_PATH) as Mesh)
	return ground


func _read(mesh: Mesh) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for v: Vector3 in verts:
		var key: Vector2i = Vector2i(roundi(v.x / CELL), roundi(v.z / CELL))
		var best: float = _heights.get(key, -INF)
		_heights[key] = maxf(best, v.y)            # skirt vertices hang below the surface ones
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in range(0, indices.size(), 3):
		var a: Vector3 = verts[indices[i]]
		var b: Vector3 = verts[indices[i + 1]]
		var c: Vector3 = verts[indices[i + 2]]
		var lo: Vector3 = a.min(b).min(c)
		var hi: Vector3 = a.max(b).max(c)
		if hi.x - lo.x > 1.0 and hi.z - lo.z > 1.0:          # surface triangles only, not skirt walls
			_cells[Vector2i(roundi(lo.x / CELL), roundi(lo.z / CELL))] = true


## (height, normal.y) of the ring at (x, z); x is NAN where the ring has no surface.
func sample(x: float, z: float) -> Vector2:
	var cell: Vector2i = Vector2i(floori(x / CELL), floori(z / CELL))
	if not _cells.has(cell):
		return Vector2(NAN, 0.0)
	var fx: float = x / CELL - float(cell.x)
	var fz: float = z / CELL - float(cell.y)
	var h00: float = _heights[cell]
	var h10: float = _heights[cell + Vector2i(1, 0)]
	var h01: float = _heights[cell + Vector2i(0, 1)]
	var h11: float = _heights[cell + Vector2i(1, 1)]
	var dx: float = h10 - h00
	var dz: float = h01 - h00
	var y: float = h00 + dx * fx + dz * fz
	if fx + fz > 1.0:
		dx = h11 - h01
		dz = h11 - h10
		y = h11 - dx * (1.0 - fx) - dz * (1.0 - fz)
	return Vector2(y, Vector3(-dx, CELL, -dz).normalized().y)
