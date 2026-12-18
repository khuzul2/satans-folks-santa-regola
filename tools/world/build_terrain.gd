class_name BuildTerrain
extends Node
## Builds the terrain chunks of the slice from content_src/world (architecture.md 8.1, 8.2).
## Run: python tools/gd.py tool res://tools/world/build_terrain.tscn
## Output (generated, never edited by hand): scenes/world/chunks/c_{ix}_{iz}.tscn with
## binary .res meshes and shapes, scenes/world/terrain_placeholder.tres and
## scenes/world/slice_world.tscn.

const LOD_STEPS: Array[int] = [1, 2, 4]
const SKIRT_FACTOR: float = 2.0  # skirt depth in metres per metre of grid step
## Visibility ranges {begin, begin_margin, end, end_margin} in metres per LOD.
const LOD_RANGES: Array[Vector4] = [
	Vector4(0.0, 0.0, 104.0, 0.0),
	Vector4(96.0, 0.0, 232.0, 0.0),
	Vector4(224.0, 0.0, 0.0, 0.0),
]
const MUD: Color = Color(0.20, 0.13, 0.08)
const FOREST: Color = Color(0.07, 0.10, 0.04)
const ROCK: Color = Color(0.20, 0.19, 0.17)
const COBBLE: Color = Color(0.24, 0.23, 0.21)
const SLICE_RECT_SEGMENTS: Array[Vector4] = [
	# x0, z0, x1, z1, of the boundary of the built union (matches height_base.BOUNDARY)
	Vector4(-128, -128, -128, 320), Vector4(-128, -128, 256, -128), Vector4(256, -128, 256, 320),
	Vector4(-128, 320, -64, 320), Vector4(64, 320, 256, 320),
	Vector4(-64, 320, -64, 512), Vector4(64, 320, 64, 512), Vector4(-64, 512, 64, 512),
]

var _field: HeightField
var _splat: PackedByteArray = PackedByteArray()
var _material: StandardMaterial3D
var _report: PackedStringArray = PackedStringArray()
var _res_bytes: int = 0
var _tris_by_lod: Array[int] = [0, 0, 0]


func _ready() -> void:
	var started: int = Time.get_ticks_msec()
	var ok: bool = _build_all()
	print("[BUILD] terrain ok=%s time_ms=%d res_mb=%.2f" % [ok, Time.get_ticks_msec() - started, _res_bytes / 1048576.0])
	print("[BUILD] triangles total LOD0=%d LOD1=%d LOD2=%d" % [_tris_by_lod[0], _tris_by_lod[1], _tris_by_lod[2]])
	get_tree().quit(0 if ok else 1)


func _build_all() -> bool:
	_field = HeightField.load_default()
	if _field == null:
		return false
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(TerrainConsts.SPLAT_PATH))
	if image == null or image.get_width() != 1024:
		push_error("BuildTerrain: cannot load splat.png")
		return false
	image.convert(Image.FORMAT_RGBA8)
	_splat = image.get_data()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TerrainConsts.CHUNK_DIR))
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 1.0
	_material.resource_name = "terrain_placeholder"
	var mat_path: String = "res://scenes/world/terrain_placeholder.tres"
	_material.take_over_path(mat_path)
	ResourceSaver.save(_material, mat_path)
	var packed_chunks: Array[PackedScene] = []
	var chunks: Array[Vector2i] = TerrainConsts.slice_chunks()
	for key: Vector2i in chunks:
		var packed: PackedScene = _build_chunk(key.x, key.y)
		if packed == null:
			return false
		packed_chunks.append(packed)
	return _build_slice_world(chunks, packed_chunks)


func _splat_colour(x: float, z: float) -> Color:
	var u: float = clampf(x + TerrainConsts.WORLD_HALF - 0.5, 0.0, 1022.999)
	var v: float = clampf(z + TerrainConsts.WORLD_HALF - 0.5, 0.0, 1022.999)
	var i: int = floori(u)
	var j: int = floori(v)
	var fu: float = u - i
	var fv: float = v - j
	var acc: Color = Color(0, 0, 0, 0)
	var w: Array[float] = [(1.0 - fu) * (1.0 - fv), fu * (1.0 - fv), (1.0 - fu) * fv, fu * fv]
	var offs: Array[int] = [0, 1, 1024, 1025]
	var base: int = (j * 1024 + i) * 4
	for k: int in range(4):
		var o: int = base + offs[k] * 4
		acc.r += w[k] * _splat[o]
		acc.g += w[k] * _splat[o + 1]
		acc.b += w[k] * _splat[o + 2]
		acc.a += w[k] * _splat[o + 3]
	var sum: float = maxf(acc.r + acc.g + acc.b + acc.a, 0.001)
	var col: Color = MUD * (acc.r / sum) + FOREST * (acc.g / sum) + ROCK * (acc.b / sum) + COBBLE * (acc.a / sum)
	col.a = 1.0
	return col


func _normal_at(i: int, j: int, step: int) -> Vector3:
	var s: float = float(step)
	var nx: float = _field.vertex_height(i - step, j) - _field.vertex_height(i + step, j)
	var nz: float = _field.vertex_height(i, j - step) - _field.vertex_height(i, j + step)
	return Vector3(nx, 2.0 * s, nz).normalized()


func _add_tri(indices: PackedInt32Array, verts: PackedVector3Array, a: int, b: int, c: int, outward: Vector3) -> void:
	# Godot's front face is clockwise: the geometric normal must point against `outward`.
	var n: Vector3 = (verts[b] - verts[a]).cross(verts[c] - verts[a])
	indices.append(a)
	if n.dot(outward) > 0.0:
		indices.append(c)
		indices.append(b)
	else:
		indices.append(b)
		indices.append(c)


func _build_lod_mesh(ix: int, iz: int, step: int) -> ArrayMesh:
	var cells: int = TerrainConsts.CHUNK_CELLS / step
	var n: int = cells + 1
	var gi: int = ix * TerrainConsts.CHUNK_CELLS
	var gj: int = iz * TerrainConsts.CHUNK_CELLS
	var wx0: float = ix * TerrainConsts.CHUNK_SIZE - TerrainConsts.WORLD_HALF
	var wz0: float = iz * TerrainConsts.CHUNK_SIZE - TerrainConsts.WORLD_HALF
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colours: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	verts.resize(n * n)
	normals.resize(n * n)
	colours.resize(n * n)
	for l: int in range(n):
		for k: int in range(n):
			var fi: int = gi + k * step
			var fj: int = gj + l * step
			var idx: int = l * n + k
			verts[idx] = Vector3(k * step, _field.vertex_height(fi, fj), l * step)
			normals[idx] = _normal_at(fi, fj, step)
			colours[idx] = _splat_colour(wx0 + k * step, wz0 + l * step)
	for l: int in range(cells):
		for k: int in range(cells):
			if _quad_cut(gi + k * step, gj + l * step, step):
				continue
			var a: int = l * n + k
			var b: int = a + 1
			var c: int = a + n
			var d: int = c + 1
			_add_tri(indices, verts, a, b, c, Vector3.UP)
			_add_tri(indices, verts, b, d, c, Vector3.UP)
	# Skirts: a strip below every border edge hides cracks between LOD levels.
	var depth: float = SKIRT_FACTOR * step
	var edges: Array[Dictionary] = [
		{"start": 0, "stride": 1, "out": Vector3(0, 0, -1)},          # north (z = 0)
		{"start": (n - 1) * n, "stride": 1, "out": Vector3(0, 0, 1)},  # south
		{"start": 0, "stride": n, "out": Vector3(-1, 0, 0)},          # west
		{"start": n - 1, "stride": n, "out": Vector3(1, 0, 0)},        # east
	]
	for edge: Dictionary in edges:
		var start: int = edge["start"]
		var stride: int = edge["stride"]
		var outward: Vector3 = edge["out"]
		var base: int = verts.size()
		for k: int in range(n):
			var top: int = start + k * stride
			verts.append(verts[top] - Vector3(0, depth, 0))
			normals.append(normals[top])
			colours.append(colours[top])
		for k: int in range(n - 1):
			var t0: int = start + k * stride
			var t1: int = t0 + stride
			var b0: int = base + k
			var b1: int = b0 + 1
			_add_tri(indices, verts, t0, t1, b0, outward)
			_add_tri(indices, verts, t1, b1, b0, outward)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	return mesh


## A coarse quad is cut when any fine quad inside it is cut.
func _quad_cut(fi: int, fj: int, step: int) -> bool:
	for dj: int in range(step):
		for di: int in range(step):
			if _field.is_hole_quad(fi + di, fj + dj):
				return true
	return false


func _build_collision_shape(ix: int, iz: int) -> HeightMapShape3D:
	var size: int = TerrainConsts.CHUNK_CELLS + 1
	var data: PackedFloat32Array = PackedFloat32Array()
	data.resize(size * size)
	for l: int in range(size):
		for k: int in range(size):
			var fi: int = ix * TerrainConsts.CHUNK_CELLS + k
			var fj: int = iz * TerrainConsts.CHUNK_CELLS + l
			data[l * size + k] = NAN if _field.is_hole_vertex(fi, fj) else _field.vertex_height(fi, fj)
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = size
	shape.map_depth = size
	shape.map_data = data
	return shape


func _save_res(res: Resource, path: String) -> void:
	res.take_over_path(path)
	ResourceSaver.save(res, path)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file != null:
		_res_bytes += file.get_length()
		file.close()


func _build_chunk(ix: int, iz: int) -> PackedScene:
	var cname: String = TerrainConsts.chunk_name(ix, iz)
	var root: Node3D = Node3D.new()
	root.name = cname
	root.set_meta("chunk_ix", ix)
	root.set_meta("chunk_iz", iz)
	var tri_text: PackedStringArray = PackedStringArray()
	for lod: int in range(LOD_STEPS.size()):
		var mesh: ArrayMesh = _build_lod_mesh(ix, iz, LOD_STEPS[lod])
		var mesh_path: String = "%s%s_lod%d.res" % [TerrainConsts.CHUNK_DIR, cname, lod]
		_save_res(mesh, mesh_path)
		var tris: int = mesh.surface_get_array_index_len(0) / 3
		_tris_by_lod[lod] += tris
		tri_text.append("LOD%d=%d" % [lod, tris])
		var inst: MeshInstance3D = MeshInstance3D.new()
		inst.name = "Lod%d" % lod
		inst.mesh = mesh
		var vr: Vector4 = LOD_RANGES[lod]
		inst.visibility_range_begin = vr.x
		inst.visibility_range_begin_margin = vr.y
		inst.visibility_range_end = vr.z
		inst.visibility_range_end_margin = vr.w
		inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(inst)
		inst.owner = root
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1 << (TerrainConsts.LAYER_WORLD_BIT - 1)
	body.collision_mask = 0
	root.add_child(body)
	body.owner = root
	var shape: HeightMapShape3D = _build_collision_shape(ix, iz)
	_save_res(shape, "%s%s_shape.res" % [TerrainConsts.CHUNK_DIR, cname])
	var col: CollisionShape3D = CollisionShape3D.new()
	col.name = "Shape"
	col.shape = shape
	col.position = Vector3(TerrainConsts.CHUNK_SIZE * 0.5, 0.0, TerrainConsts.CHUNK_SIZE * 0.5)
	body.add_child(col)
	col.owner = root
	var packed: PackedScene = PackedScene.new()
	packed.pack(root)
	_save_scene(packed, "%s%s.tscn" % [TerrainConsts.CHUNK_DIR, cname])
	root.free()
	print("[BUILD] %s %s" % [cname, " ".join(tri_text)])
	return packed


func _save_scene(packed: PackedScene, path: String) -> void:
	packed.take_over_path(path)
	ResourceSaver.save(packed, path)
	_normalise_scene_text(path)


## Godot writes random resource ids and node unique ids; strip them so rebuilds are byte-identical.
func _normalise_scene_text(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var uid_re: RegEx = RegEx.new()
	uid_re.compile(" unique_id=\\d+")
	text = uid_re.sub(text, "", true)
	var id_re: RegEx = RegEx.new()
	id_re.compile("id=\"(\\d+)_[a-z0-9]+\"")
	text = id_re.sub(text, "id=\"$1\"", true)
	var ref_re: RegEx = RegEx.new()
	ref_re.compile("ExtResource\\(\"(\\d+)_[a-z0-9]+\"\\)")
	text = ref_re.sub(text, "ExtResource(\"$1\")", true)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _build_slice_world(chunks: Array[Vector2i], packed_chunks: Array[PackedScene]) -> bool:
	var root: Node3D = Node3D.new()
	root.name = "SliceWorld"
	var holder: Node3D = Node3D.new()
	holder.name = "Chunks"
	root.add_child(holder)
	holder.owner = root
	for k: int in range(chunks.size()):
		var inst: Node3D = packed_chunks[k].instantiate() as Node3D
		inst.position = TerrainConsts.chunk_origin(chunks[k].x, chunks[k].y)
		holder.add_child(inst)
		inst.owner = root
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.light_energy = 1.2
	root.add_child(sun)
	sun.owner = root
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.47, 0.52, 0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.5, 0.56)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.47, 0.52, 0.55)
	env.fog_depth_begin = 60.0
	env.fog_depth_end = 420.0
	env.fog_depth_curve = 1.5
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(0.55, 0.6, 0.64)
	env.volumetric_fog_length = 80.0
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	root.add_child(world_env)
	world_env.owner = root
	_add_boundary(root)
	var packed: PackedScene = PackedScene.new()
	packed.pack(root)
	_save_scene(packed, TerrainConsts.SLICE_WORLD_PATH)
	root.free()
	return true


## Soft wall: an invisible collision wall on the edge of the built area and a fog volume
## just inside it. Walkers are turned back by the wall; the fog hides it.
func _add_boundary(root: Node3D) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "Boundary"
	root.add_child(holder)
	holder.owner = root
	var fog_material: FogMaterial = FogMaterial.new()
	fog_material.density = 0.09
	fog_material.albedo = Color(0.6, 0.64, 0.68)
	fog_material.edge_fade = 0.4
	for k: int in range(SLICE_RECT_SEGMENTS.size()):
		var seg: Vector4 = SLICE_RECT_SEGMENTS[k]
		var a: Vector2 = Vector2(seg.x, seg.y)
		var b: Vector2 = Vector2(seg.z, seg.w)
		var mid: Vector2 = (a + b) * 0.5
		var along: Vector2 = b - a
		var length: float = along.length()
		var horizontal: bool = absf(along.x) > absf(along.y)
		var inward: Vector2 = _inward_normal(mid, along)
		var wall: StaticBody3D = StaticBody3D.new()
		wall.name = "Wall%d" % k
		wall.collision_layer = 1 << (TerrainConsts.LAYER_WORLD_BIT - 1)
		wall.collision_mask = 0
		var wc: Vector2 = mid - inward * 1.0
		wall.position = Vector3(wc.x, 60.0, wc.y)
		holder.add_child(wall)
		wall.owner = root
		var wshape: BoxShape3D = BoxShape3D.new()
		wshape.size = Vector3(length + 4.0, 240.0, 2.0) if horizontal else Vector3(2.0, 240.0, length + 4.0)
		var wcol: CollisionShape3D = CollisionShape3D.new()
		wcol.name = "Shape"
		wcol.shape = wshape
		wall.add_child(wcol)
		wcol.owner = root
		var fog: FogVolume = FogVolume.new()
		fog.name = "Fog%d" % k
		fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		var thickness: float = 40.0
		fog.size = Vector3(length + 40.0, 80.0, thickness) if horizontal else Vector3(thickness, 80.0, length + 40.0)
		fog.material = fog_material
		var fc: Vector2 = mid + inward * (thickness * 0.5 - 2.0)
		fog.position = Vector3(fc.x, 25.0, fc.y)
		holder.add_child(fog)
		fog.owner = root


func _inward_normal(mid: Vector2, along: Vector2) -> Vector2:
	var normal: Vector2 = Vector2(-along.y, along.x).normalized()
	if _in_slice(mid + normal * 8.0):
		return normal
	return -normal


func _in_slice(p: Vector2) -> bool:
	var in_a: bool = p.x >= -128.0 and p.x <= 256.0 and p.y >= -128.0 and p.y <= 320.0
	var in_b: bool = p.x >= -64.0 and p.x <= 64.0 and p.y >= 320.0 and p.y <= 512.0
	return in_a or in_b
