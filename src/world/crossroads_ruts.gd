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
const LIFT: float = 0.045
const STEP: float = 1.0

var ribbon_count: int = 0


func _ready() -> void:
	build()


func build() -> void:
	if ribbon_count > 0:
		return
	var field: HeightField = HeightField.load_default()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	if field == null or not parsed is Dictionary:
		return
	var root: Dictionary = parsed
	var origin: Vector3 = global_position if is_inside_tree() else position
	var centre: Vector2 = Vector2(origin.x, origin.z)
	var material: StandardMaterial3D = null
	var base: Material = load(MUD_PATH) as Material
	if base != null:
		material = base.duplicate() as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.5, 0.45)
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
	var indices: PackedInt32Array = PackedInt32Array()
	for i: int in range(line.size()):
		var prev: Vector2 = line[maxi(i - 1, 0)]
		var next: Vector2 = line[mini(i + 1, line.size() - 1)]
		var dir: Vector2 = (next - prev).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x)
		for edge: float in [-0.5, 0.5]:
			var w: Vector2 = line[i] + side * (offset + edge * RUT_WIDTH)
			verts.append(Vector3(w.x - origin.x, field.height_at(w.x, w.y) + LIFT - origin.y, w.y - origin.z))
			normals.append(Vector3.UP)
	for i: int in range(line.size() - 1):
		var a: int = i * 2
		indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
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
