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
const WANDER: float = 1.0          # slow sideways drift of a rut (m)
const WOBBLE: float = 0.3          # quick wobble (m)
const BREAK_BELOW: float = -0.12   # presence noise under this: the rut is worn away (a gap)
const TAPER_FROM: float = 8.0      # ruts thin out between here and REACH (m from the crossing)
const BRANCH_SPACING: float = 6.5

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
		var road_index: int = ROAD_IDS.find(JsonUtil.get_string(road, "id"))
		for side_i: int in range(2):
			var side: float = -1.0 if side_i == 0 else 1.0
			_lay_rut(near, side, road_index * 2 + side_i, centre, field, origin, material)


func _noise(seed_v: int, freq: float) -> FastNoiseLite:
	var n: FastNoiseLite = FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	return n


## One wheel rut of a road: it drifts off the road line, widens and narrows, deepens and fades, breaks where it has worn
## away (each piece thins to a point at both ends) and throws a short spur now and then where a cart swung wide.
func _lay_rut(line: PackedVector2Array, side: float, key: int, centre: Vector2, field: HeightField, origin: Vector3, material: Material) -> void:
	var n_drift: FastNoiseLite = _noise(101 + key * 13, 0.11)
	var n_wob: FastNoiseLite = _noise(211 + key * 13, 0.38)
	var n_here: FastNoiseLite = _noise(307 + key * 13, 0.15)
	var n_wid: FastNoiseLite = _noise(401 + key * 13, 0.22)
	var n_dep: FastNoiseLite = _noise(503 + key * 13, 0.2)
	var n_br: FastNoiseLite = _noise(601 + key * 13, 0.3)
	var n_common: FastNoiseLite = _noise(11 + (key >> 1) * 31, 0.07)     # both ruts of a road swing together: the cart took a line
	var pts: PackedVector2Array = PackedVector2Array()
	var wids: PackedFloat32Array = PackedFloat32Array()
	var deps: PackedFloat32Array = PackedFloat32Array()
	var last_branch: float = -BRANCH_SPACING
	var s: float = 0.0
	for i: int in range(line.size()):
		if i > 0:
			s += line[i].distance_to(line[i - 1])
		var prev: Vector2 = line[maxi(i - 1, 0)]
		var next: Vector2 = line[mini(i + 1, line.size() - 1)]
		var dir: Vector2 = (next - prev).normalized()
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var off: float = side * RUT_OFFSET + 2.4 * n_common.get_noise_1d(s) + WANDER * n_drift.get_noise_1d(s) + WOBBLE * n_wob.get_noise_1d(s)
		var here: float = n_here.get_noise_1d(s)
		var present: float = clampf((here - BREAK_BELOW) / 0.25, 0.0, 1.0)
		var far: float = 1.0 - smoothstep(TAPER_FROM, REACH, line[i].distance_to(centre))
		var w: float = RUT_WIDTH * (0.45 + 0.8 * (n_wid.get_noise_1d(s) * 0.5 + 0.5)) * present * far
		var d: float = (0.45 + 0.9 * (n_dep.get_noise_1d(s) * 0.5 + 0.5)) * present * far
		pts.append(line[i] + perp * off)
		wids.append(w)
		deps.append(d)
	# split at the worn-away spots into pieces of at least 4 points
	var start: int = -1
	for i: int in range(pts.size() + 1):
		var live: bool = i < pts.size() and wids[i] > 0.01
		if live and start < 0:
			start = i
		elif not live and start >= 0:
			if i - start >= 4:
				_add_ribbon(pts.slice(start, i), wids.slice(start, i), deps.slice(start, i), field, origin, material)
				# a spur where the noise peaks, leaving the rut at a shallow angle and thinning out
				for j: int in range(start + 1, i - 5):
					var at_s: float = float(j) * STEP
					if n_br.get_noise_1d(at_s) > 0.42 and at_s - last_branch >= BRANCH_SPACING and wids[j] > 0.2:
						last_branch = at_s
						_add_spur(pts[j], pts[j + 1] - pts[j], side * (1.0 if n_br.get_noise_1d(at_s + 50.0) > 0.0 else -1.0), wids[j], field, origin, material, key + j)
			start = -1


func _add_spur(from: Vector2, dir_in: Vector2, turn: float, width: float, field: HeightField, origin: Vector3, material: Material, seed_v: int) -> void:
	var n: FastNoiseLite = _noise(701 + seed_v, 0.35)
	var dir: Vector2 = dir_in.normalized()
	var pts: PackedVector2Array = PackedVector2Array()
	var wids: PackedFloat32Array = PackedFloat32Array()
	var deps: PackedFloat32Array = PackedFloat32Array()
	var count: int = 6
	var p: Vector2 = from
	var heading: float = deg_to_rad(10.0) * turn
	for k: int in range(count):
		var t: float = float(k) / float(count - 1)
		heading += deg_to_rad(4.0) * turn + 0.08 * n.get_noise_1d(float(k))
		pts.append(p)
		wids.append(width * 0.8 * (1.0 - t) * (1.0 - t * 0.2))
		deps.append(0.7 * (1.0 - t))
		p += dir.rotated(heading) * STEP
	_add_ribbon(pts, wids, deps, field, origin, material)


## A ribbon of three vertices across (edge, groove, edge); `wids` and `deps` give each point's width and depth scale.
func _add_ribbon(line: PackedVector2Array, wids: PackedFloat32Array, deps: PackedFloat32Array, field: HeightField, origin: Vector3, material: Material) -> void:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var run: float = 0.0
	for i: int in range(line.size()):
		var prev: Vector2 = line[maxi(i - 1, 0)]
		var next: Vector2 = line[mini(i + 1, line.size() - 1)]
		var dir: Vector2 = (next - prev).normalized()
		var side: Vector2 = Vector2(-dir.y, dir.x)
		if i > 0:
			run += line[i].distance_to(line[i - 1])
		for k: int in range(3):
			var edge: float = float(k - 1) * 0.5
			var w: Vector2 = line[i] + side * (edge * wids[i])
			var dip: float = SINK * deps[i] * (1.0 - absf(edge) * 2.0)
			var lift: float = LIFT - (1.0 - minf(deps[i], 1.0)) * 0.012     # a thin end lies almost in the ground
			verts.append(Vector3(w.x - origin.x, field.height_at(w.x, w.y) + lift - dip - origin.y, w.y - origin.z))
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
