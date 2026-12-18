class_name HeightField
extends RefCounted
## The valley heightmap on the 1 m grid, plus the hole mask (architecture.md 8.2).
## Sample (i, j) is the height at x = i - 512, z = j - 512. Holes keep their height
## here; collision and mesh cut them.

var heights: PackedFloat32Array = PackedFloat32Array()
var hole_vertex: PackedByteArray = PackedByteArray()
var hole_ids: Array[String] = []
var hole_is_test: Array[bool] = []
var hole_rects: Array[Rect2] = []  # x, z, width, height in world metres


static func load_files(height_path: String, holes_path: String, extra_holes_path: String = "") -> HeightField:
	var field: HeightField = HeightField.new()
	var file: FileAccess = FileAccess.open(height_path, FileAccess.READ)
	if file == null:
		push_error("HeightField: cannot open %s" % height_path)
		return null
	field.heights = file.get_buffer(file.get_length()).to_float32_array()
	file.close()
	if field.heights.size() != TerrainConsts.SAMPLES * TerrainConsts.SAMPLES:
		push_error("HeightField: unexpected sample count %d" % field.heights.size())
		return null
	field.hole_vertex.resize(field.heights.size())
	field.hole_vertex.fill(0)
	if not field._apply_holes(holes_path):
		return null
	if extra_holes_path != "" and not field._apply_holes(extra_holes_path):
		return null
	return field


static var _shared: HeightField = null


## One cached read-only default field (no test holes) for runtime callers; `load_default` gives a fresh copy.
static func shared() -> HeightField:
	if _shared == null:
		_shared = load_default()
	return _shared


## `include_test_holes` adds test_holes.json; only the physics proofs ask for it.
static func load_default(include_test_holes: bool = false) -> HeightField:
	var extra: String = TerrainConsts.TEST_HOLES_PATH if include_test_holes else ""
	return load_files(TerrainConsts.HEIGHT_PATH, TerrainConsts.HOLES_PATH, extra)


func _apply_holes(holes_path: String) -> bool:
	var text: String = FileAccess.get_file_as_string(holes_path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("HeightField: bad holes file %s" % holes_path)
		return false
	var root: Dictionary = parsed
	var list: Array = root["holes"]
	for entry: Dictionary in list:
		var x0: float = entry["x0"]
		var z0: float = entry["z0"]
		var x1: float = entry["x1"]
		var z1: float = entry["z1"]
		var is_test: bool = entry["test"]
		var hole_id: String = entry["id"]
		hole_ids.append(hole_id)
		hole_is_test.append(is_test)
		hole_rects.append(Rect2(x0, z0, x1 - x0, z1 - z0))
		var i0: int = roundi(x0 + TerrainConsts.WORLD_HALF)
		var i1: int = roundi(x1 + TerrainConsts.WORLD_HALF)
		var j0: int = roundi(z0 + TerrainConsts.WORLD_HALF)
		var j1: int = roundi(z1 + TerrainConsts.WORLD_HALF)
		for j: int in range(j0, j1 + 1):
			for i: int in range(i0, i1 + 1):
				hole_vertex[j * TerrainConsts.SAMPLES + i] = 1
	return true


## Collision of chunk (ix, iz): heights on the 65x65 vertices, NAN at hole vertices.
func collision_shape(ix: int, iz: int) -> HeightMapShape3D:
	var size: int = TerrainConsts.CHUNK_CELLS + 1
	var data: PackedFloat32Array = PackedFloat32Array()
	data.resize(size * size)
	for l: int in range(size):
		for k: int in range(size):
			var fi: int = ix * TerrainConsts.CHUNK_CELLS + k
			var fj: int = iz * TerrainConsts.CHUNK_CELLS + l
			data[l * size + k] = NAN if is_hole_vertex(fi, fj) else vertex_height(fi, fj)
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = size
	shape.map_depth = size
	shape.map_data = data
	return shape


func vertex_height(i: int, j: int) -> float:
	var n: int = TerrainConsts.SAMPLES - 1
	return heights[clampi(j, 0, n) * TerrainConsts.SAMPLES + clampi(i, 0, n)]


func is_hole_vertex(i: int, j: int) -> bool:
	return hole_vertex[j * TerrainConsts.SAMPLES + i] != 0


## True when the quad whose lower corner is vertex (i, j) has a hole vertex: it is cut.
func is_hole_quad(i: int, j: int) -> bool:
	return is_hole_vertex(i, j) or is_hole_vertex(i + 1, j) \
		or is_hole_vertex(i, j + 1) or is_hole_vertex(i + 1, j + 1)


func is_hole_at(x: float, z: float) -> bool:
	var i: int = clampi(floori(x + TerrainConsts.WORLD_HALF), 0, TerrainConsts.SAMPLES - 2)
	var j: int = clampi(floori(z + TerrainConsts.WORLD_HALF), 0, TerrainConsts.SAMPLES - 2)
	return is_hole_quad(i, j)


## Height of the mesh at (x, z): triangles (a, b, c) and (b, d, c) of each quad.
func height_at(x: float, z: float) -> float:
	var u: float = clampf(x + TerrainConsts.WORLD_HALF, 0.0, TerrainConsts.SAMPLES - 1.001)
	var v: float = clampf(z + TerrainConsts.WORLD_HALF, 0.0, TerrainConsts.SAMPLES - 1.001)
	var i: int = floori(u)
	var j: int = floori(v)
	var fu: float = u - i
	var fv: float = v - j
	var a: float = vertex_height(i, j)
	var b: float = vertex_height(i + 1, j)
	var c: float = vertex_height(i, j + 1)
	var d: float = vertex_height(i + 1, j + 1)
	if fu + fv <= 1.0:
		return a + (b - a) * fu + (c - a) * fv
	return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)
