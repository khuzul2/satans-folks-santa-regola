class_name CrossroadsRuts
extends Node3D
## Wheel ruts of poi_crossroads (art-direction.md 7: two ruts crossing): a pair of dark ribbons along every
## road that meets at the crossing, laid on the terrain. Built at load from roads.json and the height field.

const ROADS_PATH: String = "res://content_src/world/roads.json"
const ROAD_IDS: Array[String] = ["south_road", "track_se", "track_west"]
const MUD_PATH: String = "res://assets/forged/materials/mat_ground_mud.tres"
const REACH: float = 15.0
const RUT_OFFSET: float = 0.9
const RUT_WIDTH: float = 0.45
const LIFT: float = 0.035           # above the terrain: just enough not to z-fight; the groove is the shading
const SINK: float = 0.02            # the middle of the ribbon dips this far (m), so the rut has a profile
const UV_PER_M: float = 0.5
const STEP: float = 1.0

var ribbon_count: int = 0


func _ready() -> void:
	build()


func build() -> void:
	if ribbon_count > 0:
		return
	var field: HeightField = HeightField.shared()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	if field == null or not parsed is Dictionary:
		return
	var root: Dictionary = parsed
	var origin: Vector3 = global_position if is_inside_tree() else position
	var centre: Vector2 = Vector2(origin.x, origin.z)
	var material: Material = null
	var base: ShaderMaterial = load(MUD_PATH) as ShaderMaterial
	if base != null:
		var wet: ShaderMaterial = base.duplicate() as ShaderMaterial
		wet.set_shader_parameter(&"tint", Color(0.42, 0.37, 0.33))     # churned wet mud, darker than the road
		wet.set_shader_parameter(&"normal_scale", 1.2)
		material = wet
	else:
		var fallback: StandardMaterial3D = StandardMaterial3D.new()
		fallback.albedo_color = Color(0.16, 0.12, 0.09)
		material = fallback
	for entry: Variant in JsonUtil.get_array(root, "roads"):
		var road: Dictionary = entry
		if not ROAD_IDS.has(JsonUtil.get_string(road, "id")):
			continue
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pa: Array = p
			pts.append(Vector2(JsonUtil.to_float(pa[0]), JsonUtil.to_float(pa[1])))
		var curve: PackedVector2Array = VegetationScatter.catmull(pts, STEP)
		var near: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in curve:
			if q.distance_to(centre) <= REACH:
				near.append(q)
		if near.size() < 2:
			continue
		for side: float in [-1.0, 1.0]:
			_add_ribbon(near, side * RUT_OFFSET, field, origin, material)


func _add_ribbon(line: PackedVector2Array, offset: float, field: HeightField, origin: Vector3, material: Material) -> void:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var run: float = 0.0
	# three vertices across: edge, groove, edge; the groove is SINK lower than the edges
	for i: int in range(line.size()):
		var prev: Vector2 = line[maxi(i - 1, 0)]
		var next: Vector2 = line[mini(i + 1, line.size() - 1)]
		var dir: Vector2 = (next - prev).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x)
		if i > 0:
			run += line[i].distance_to(line[i - 1])
		for k: int in range(3):
			var edge: float = float(k - 1) * 0.5
			var w: Vector2 = line[i] + side * (offset + edge * RUT_WIDTH)
			var dip: float = SINK * (1.0 - absf(edge) * 2.0)
			verts.append(Vector3(w.x - origin.x, field.height_at(w.x, w.y) + LIFT - dip - origin.y, w.y - origin.z))
			normals.append(Vector3.UP)
			uvs.append(Vector2(float(k) * 0.5, run * UV_PER_M))
	for i: int in range(line.size() - 1):
		var a: int = i * 3
		for k: int in range(2):
			var b: int = a + k
			indices.append_array([b, b + 3, b + 1, b + 1, b + 3, b + 4])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Rut%d" % ribbon_count
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	ribbon_count += 1
