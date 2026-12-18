class_name FarForest
extends Node3D
## The far canopy (PM1-L2): cheap three-tier conifer crowns on the valley walls and hills beyond the reach of the near
## vegetation, so that the slopes read as forest to the horizon. One MultiMesh per 64 m cell, each visible from
## BEGIN to END metres (inside the fog), a single draw call per cell and no shadows. Positions come from a hash grid
## and a noise mask over the height field at load (deterministic; nothing is baked, a reshaped terrain just works).
## Rects are world rectangles that have terrain: the slice by default; the backdrop ring joins by extending RECTS.
## Delivered as scenes/world/poi/poi_far_forest.tscn (PlaceLoader puts its origin on the ground at (0, 0)).

const RECTS: Array[Rect2] = [Rect2(-128.0, -128.0, 384.0, 448.0), Rect2(-64.0, 320.0, 128.0, 192.0)]
const STEP: float = 6.5
const CELL: float = 64.0
const BEGIN: float = 150.0
const END: float = 1400.0
const INNER_VILLAGE: float = 70.0
const MIN_SLOPE_DEG: float = 0.0
const ROAD_CLEAR: float = 12.0
const SALT: int = 7919

var instance_total: int = 0
var multimesh_total: int = 0
var _built: bool = false


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	var field: HeightField = HeightField.shared()
	if field == null:
		return
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.seed = 20261218
	noise.frequency = 0.012
	var origin: Vector3 = global_position if is_inside_tree() else position
	var cells: Dictionary = {}
	for rect: Rect2 in RECTS:
		var gx0: int = floori(rect.position.x / STEP)
		var gx1: int = ceili(rect.end.x / STEP)
		var gz0: int = floori(rect.position.y / STEP)
		var gz1: int = ceili(rect.end.y / STEP)
		for gx: int in range(gx0, gx1):
			for gz: int in range(gz0, gz1):
				var jx: float = _hash01(gx, gz, 1)
				var jz: float = _hash01(gx, gz, 2)
				var x: float = (float(gx) + jx) * STEP
				var z: float = (float(gz) + jz) * STEP
				if not rect.has_point(Vector2(x, z)):
					continue
				var d_village: float = Vector2(x, z).length()
				if d_village < INNER_VILLAGE:
					continue
				if absf(x) < ROAD_CLEAR and z > 100.0:
					continue
				var mask: float = (noise.get_noise_2d(x, z) + 1.0) * 0.5
				var dens: float = smoothstep(0.18, 0.5, mask) * smoothstep(INNER_VILLAGE, INNER_VILLAGE + 60.0, d_village)
				if _hash01(gx, gz, 3) > dens * 1.1:
					continue
				var y: float = field.height_at(x, z)
				var scl: float = 0.8 + 0.9 * _hash01(gx, gz, 4)
				var yaw: float = _hash01(gx, gz, 5) * TAU
				var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(scl, scl * (0.9 + 0.4 * _hash01(gx, gz, 6)), scl)), Vector3(x, y - 0.3, z) - origin)
				var ck: Vector2i = Vector2i(floori(x / CELL), floori(z / CELL))
				if not cells.has(ck):
					cells[ck] = []
				var list: Array = cells[ck]
				list.append(xf)
				instance_total += 1
	var mesh: ArrayMesh = _crown_mesh()
	for ck: Vector2i in cells.keys():
		var xfs: Array = cells[ck]
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i: int in range(xfs.size()):
			var xf: Transform3D = xfs[i]
			mm.set_instance_transform(i, xf)
		var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
		inst.name = "Far_%d_%d" % [ck.x, ck.y]
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_begin = BEGIN
		inst.visibility_range_begin_margin = 30.0
		inst.visibility_range_end = END
		inst.visibility_range_end_margin = 60.0
		inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(inst)
		multimesh_total += 1


static func _hash01(a: int, b: int, c: int) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (SALT * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


## Three stacked cones, 9 m high, 5 m wide at the base, 6 sides: about 50 triangles. Shared pine material.
static func _crown_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers: Array[Vector3] = [Vector3(0.0, 3.4, 2.6), Vector3(2.4, 6.2, 2.0), Vector3(4.8, 9.0, 1.3)]  # y0, y1, radius
	for t: Vector3 in tiers:
		var sides: int = 6
		var tip: Vector3 = Vector3(0.0, t.y, 0.0)
		for i: int in range(sides):
			var a0: float = TAU * float(i) / float(sides)
			var a1: float = TAU * float(i + 1) / float(sides)
			var p0: Vector3 = Vector3(cos(a0) * t.z, t.x + 0.4, sin(a0) * t.z)
			var p1: Vector3 = Vector3(cos(a1) * t.z, t.x + 0.4, sin(a1) * t.z)
			var n: Vector3 = (p1 - tip).cross(p0 - tip).normalized()
			for p: Vector3 in [tip, p1, p0]:
				st.set_normal(n)
				st.set_uv(Vector2(p.x * 0.4, p.y * 0.4))
				st.add_vertex(p)
	# a trunk stub
	for i: int in range(4):
		var a0: float = TAU * float(i) / 4.0
		var a1: float = TAU * float(i + 1) / 4.0
		var p0: Vector3 = Vector3(cos(a0) * 0.3, 0.0, sin(a0) * 0.3)
		var p1: Vector3 = Vector3(cos(a1) * 0.3, 0.0, sin(a1) * 0.3)
		var q0: Vector3 = Vector3(cos(a0) * 0.2, 3.6, sin(a0) * 0.2)
		var q1: Vector3 = Vector3(cos(a1) * 0.2, 3.6, sin(a1) * 0.2)
		var n2: Vector3 = (p1 - p0).cross(q0 - p0).normalized()
		for p: Vector3 in [p0, p1, q1, p0, q1, q0]:
			st.set_normal(n2)
			st.set_uv(Vector2(p.x, p.y))
			st.add_vertex(p)
	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, load("res://assets/forged/materials/mat_pine.tres") as Material)
	return mesh
