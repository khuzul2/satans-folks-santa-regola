class_name BuildTerrain
extends Node
## Builds the terrain chunks of the slice from content_src/world (architecture.md 8.1, 8.2).
## Run: python tools/gd.py tool res://tools/world/build_terrain.tscn
## Output (generated, never edited by hand): scenes/world/chunks/c_{ix}_{iz}.tscn with
## binary .res meshes and shapes,
## scenes/world/slice_world.tscn (streamed) and slice_world_static.tscn (all chunks).
## Run tools/world/bake_nav.tscn after it to add the navigation regions (idempotent).

const LOD_STEPS: Array[int] = [1, 2, 4]
const SKIRT_FACTOR: float = 2.0  # skirt depth in metres per metre of grid step
## Visibility ranges {begin, begin_margin, end, end_margin} in metres per LOD.
const LOD_RANGES: Array[Vector4] = [
	Vector4(0.0, 0.0, 104.0, 0.0),
	Vector4(96.0, 0.0, 232.0, 0.0),
	Vector4(224.0, 0.0, 0.0, 0.0),
]
const ENVIRONMENT_SCENE: String = "res://scenes/world/environment.tscn"
const WEATHER_SCENE: String = "res://scenes/world/weather/weather_system.tscn"
const FOG_EDGE_DENSITY: float = 0.012
const FOG_EDGE_FADE: float = 2.0
const FOG_EDGE_THICKNESS: float = 90.0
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

const BACKDROP_HEIGHTS: String = "res://content_src/world/out/backdrop.r32"
const BACKDROP_COLOURS: String = "res://content_src/world/out/backdrop_col.png"
const BACKDROP_N: int = 257            # samples per side, 16 m apart, x and z from -2048 to 2048
const BACKDROP_STEP: float = 16.0
const BACKDROP_HALF: float = 2048.0
const BACKDROP_NEAR_HALF: int = 48     # cells (of 16 m) of the fine ring: 768 m
const BACKDROP_FAR_STRIDE: int = 4     # the far ring is 64 m
const BACKDROP_TILE_M: float = 380.0   # metres per tile of the canopy detail texture

var _field: HeightField
var _backdrop_heights: PackedFloat32Array = PackedFloat32Array()
var _backdrop_image: Image
var _backdrop_nodes: Array[MeshInstance3D] = []
var _splat: PackedByteArray = PackedByteArray()
var _material: Material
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
	_material = load("res://scenes/world/terrain_master.tres") as Material
	var packed_chunks: Array[PackedScene] = []
	var chunks: Array[Vector2i] = TerrainConsts.slice_chunks()
	for key: Vector2i in chunks:
		var packed: PackedScene = _build_chunk(key.x, key.y)
		if packed == null:
			return false
		packed_chunks.append(packed)
	return _build_slice_world(chunks, packed_chunks, false) and _build_slice_world(chunks, packed_chunks, true)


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
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	root.add_child(body)
	body.owner = root
	var shape: HeightMapShape3D = _field.collision_shape(ix, iz)
	_save_res(shape, "%s%s_shape.res" % [TerrainConsts.CHUNK_DIR, cname])
	var col: CollisionShape3D = CollisionShape3D.new()
	col.name = "Shape"
	col.shape = shape
	col.position = Vector3(TerrainConsts.CHUNK_SIZE * 0.5, 0.0, TerrainConsts.CHUNK_SIZE * 0.5)
	body.add_child(col)
	col.owner = root
	ChunkNav.add_region_if_baked(root, ix, iz)
	var packed: PackedScene = PackedScene.new()
	packed.pack(root)
	_save_scene(packed, "%s%s.tscn" % [TerrainConsts.CHUNK_DIR, cname])
	root.free()
	print("[BUILD] %s %s" % [cname, " ".join(tri_text)])
	return packed


func _save_scene(packed: PackedScene, path: String) -> void:
	packed.take_over_path(path)
	ResourceSaver.save(packed, path)
	ChunkNav.normalise_scene_text(path)


## static_all: every chunk instanced (slice_world_static.tscn, for captures and tests);
## otherwise a WorldStreamer node that streams chunks around its target (slice_world.tscn).
func _build_slice_world(chunks: Array[Vector2i], packed_chunks: Array[PackedScene], static_all: bool) -> bool:
	var root: Node3D = Node3D.new()
	root.name = "SliceWorld"
	if static_all:
		var holder: Node3D = Node3D.new()
		holder.name = "Chunks"
		root.add_child(holder)
		holder.owner = root
		for k: int in range(chunks.size()):
			var inst: Node3D = packed_chunks[k].instantiate() as Node3D
			inst.position = TerrainConsts.chunk_origin(chunks[k].x, chunks[k].y)
			holder.add_child(inst)
			inst.owner = root
	else:
		var streamer: WorldStreamer = WorldStreamer.new()
		streamer.name = "Streamer"
		root.add_child(streamer)
		streamer.owner = root
	# One environment in the game: the controller scene owns the WorldEnvironment, the sun and the moon.
	var env_scene: PackedScene = load(ENVIRONMENT_SCENE) as PackedScene
	var env_inst: Node = env_scene.instantiate()
	env_inst.name = "Environment"
	root.add_child(env_inst)
	env_inst.owner = root
	var weather_inst: Node = (load(WEATHER_SCENE) as PackedScene).instantiate()
	weather_inst.name = "Weather"
	root.add_child(weather_inst)
	weather_inst.owner = root
	# Authored places (scenes/world/poi/<poi id>.tscn) are instanced at run time by PlaceLoader.
	var places: PlaceLoader = PlaceLoader.new()
	places.name = "Places"
	root.add_child(places)
	places.owner = root
	_add_boundary(root)
	_add_backdrop(root)
	var packed: PackedScene = PackedScene.new()
	packed.pack(root)
	_save_scene(packed, TerrainConsts.SLICE_STATIC_PATH if static_all else TerrainConsts.SLICE_WORLD_PATH)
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
	# AD 2.2: the edge reads as thickening pale fog. The box is centred on the wall (densest there), tall
	# enough that its top is never in view, with a soft power-law fade inwards and a pale albedo.
	fog_material.density = FOG_EDGE_DENSITY
	fog_material.albedo = Color(0.43, 0.48, 0.53)
	fog_material.emission = Color(0.0, 0.0, 0.0)
	fog_material.edge_fade = FOG_EDGE_FADE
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
		wall.collision_layer = Layers.WORLD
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
		var thickness: float = FOG_EDGE_THICKNESS
		fog.size = Vector3(length + 40.0, 300.0, thickness) if horizontal else Vector3(thickness, 300.0, length + 40.0)
		fog.material = fog_material
		fog.position = Vector3(wc.x, 100.0, wc.y)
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


# ---- The far mountains (no collision): the natural terrain continued beyond the slice ----------------

func _in_slice_cell(cx: float, cz: float) -> bool:
	return _in_slice(Vector2(cx, cz))


func _bd_height(i: int, j: int) -> float:
	return _backdrop_heights[clampi(j, 0, BACKDROP_N - 1) * BACKDROP_N + clampi(i, 0, BACKDROP_N - 1)]


## One ring of the backdrop: cells `stride` samples wide, between `inner` (excluded, in cells of 16 m, 0 = the slice
## only) and `outer` cells from the centre. Skirts hang under every border so ring seams never show a crack.
func _backdrop_ring(stride: int, outer: int, inner: int, skirt: float) -> ArrayMesh:
	var centre: int = (BACKDROP_N - 1) / 2
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colours: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var lookup: Dictionary = {}
	var cells: Dictionary = {}
	var lo: int = centre - outer
	var hi: int = centre + outer
	for j: int in range(lo, hi, stride):
		for i: int in range(lo, hi, stride):
			var cx: float = (i + stride * 0.5 - centre) * BACKDROP_STEP
			var cz: float = (j + stride * 0.5 - centre) * BACKDROP_STEP
			if inner > 0 and absf(cx) < inner * BACKDROP_STEP and absf(cz) < inner * BACKDROP_STEP:
				continue
			if inner == 0 and _in_slice_cell(cx, cz):
				continue
			cells[Vector2i(i, j)] = true
	var corner: Callable = func(i: int, j: int) -> int:
		var key: Vector2i = Vector2i(i, j)
		if lookup.has(key):
			return lookup[key]
		var x: float = (i - centre) * BACKDROP_STEP
		var z: float = (j - centre) * BACKDROP_STEP
		var s: int = stride
		var nx: float = _bd_height(i - s, j) - _bd_height(i + s, j)
		var nz: float = _bd_height(i, j - s) - _bd_height(i, j + s)
		var idx: int = verts.size()
		verts.append(Vector3(x, _bd_height(i, j), z))
		normals.append(Vector3(nx, 2.0 * s * BACKDROP_STEP, nz).normalized())
		colours.append(_backdrop_image.get_pixel(clampi(i, 0, BACKDROP_N - 1), clampi(j, 0, BACKDROP_N - 1)))
		lookup[key] = idx
		return idx
	for key: Vector2i in cells:
		var a: int = corner.call(key.x, key.y)
		var b: int = corner.call(key.x + stride, key.y)
		var c: int = corner.call(key.x, key.y + stride)
		var d: int = corner.call(key.x + stride, key.y + stride)
		_add_tri(indices, verts, a, b, c, Vector3.UP)
		_add_tri(indices, verts, b, d, c, Vector3.UP)
		var sides: Array[Array] = [
			[Vector2i(0, -1), a, b], [Vector2i(0, 1), c, d], [Vector2i(-1, 0), a, c], [Vector2i(1, 0), b, d],
		]
		for side: Array in sides:
			var dir: Vector2i = side[0]
			if cells.has(key + dir * stride):
				continue
			var v0: int = side[1]
			var v1: int = side[2]
			var base: int = verts.size()
			verts.append(verts[v0] - Vector3(0, skirt, 0))
			verts.append(verts[v1] - Vector3(0, skirt, 0))
			normals.append(normals[v0])
			normals.append(normals[v1])
			colours.append(colours[v0])
			colours.append(colours[v1])
			var outward: Vector3 = Vector3(dir.x, 0, dir.y)
			_add_tri(indices, verts, v0, v1, base, outward)
			_add_tri(indices, verts, v1, base + 1, base, outward)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A seamless dark canopy mottle: tree crowns and clumps, mean about 0.75. Multiplies the vertex colours.
func _canopy_texture() -> ImageTexture:
	var size: int = 256
	var crowns: FastNoiseLite = FastNoiseLite.new()
	crowns.noise_type = FastNoiseLite.TYPE_CELLULAR
	crowns.frequency = 0.07
	crowns.seed = 4411
	crowns.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var clumps: FastNoiseLite = FastNoiseLite.new()
	clumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	clumps.frequency = 0.012
	clumps.fractal_octaves = 4
	clumps.seed = 902
	var a: Image = crowns.get_seamless_image(size, size, false, false, 0.2, true)
	var b: Image = clumps.get_seamless_image(size, size, false, false, 0.2, true)
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGB8)
	for y: int in range(size):
		for x: int in range(size):
			var crown: float = a.get_pixel(x, y).r
			var clump: float = b.get_pixel(x, y).r
			var v: float = clampf(0.50 + 0.55 * (1.0 - crown) * 0.5 + 0.40 * clump - 0.12, 0.2, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _backdrop_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_texture = _canopy_texture()
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / BACKDROP_TILE_M
	m.roughness = 1.0
	m.metallic_specular = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _load_backdrop() -> bool:
	var file: FileAccess = FileAccess.open(BACKDROP_HEIGHTS, FileAccess.READ)
	if file == null:
		push_error("BuildTerrain: cannot open backdrop.r32")
		return false
	_backdrop_heights = file.get_buffer(file.get_length()).to_float32_array()
	file.close()
	_backdrop_image = Image.load_from_file(ProjectSettings.globalize_path(BACKDROP_COLOURS))
	if _backdrop_heights.size() != BACKDROP_N * BACKDROP_N or _backdrop_image == null:
		push_error("BuildTerrain: bad backdrop files")
		return false
	_backdrop_image.convert(Image.FORMAT_RGB8)
	return true


func _add_backdrop(root: Node3D) -> void:
	if _backdrop_nodes.is_empty():
		if not _load_backdrop():
			return
		var material: StandardMaterial3D = _backdrop_material()
		var specs: Array[Dictionary] = [
			{"name": "BackdropNear", "stride": 1, "outer": BACKDROP_NEAR_HALF, "inner": 0, "skirt": 30.0},
			{"name": "BackdropFar", "stride": BACKDROP_FAR_STRIDE, "outer": (BACKDROP_N - 1) / 2, "inner": BACKDROP_NEAR_HALF, "skirt": 120.0},
		]
		for spec: Dictionary in specs:
			var stride: int = spec["stride"]
			var outer: int = spec["outer"]
			var inner: int = spec["inner"]
			var skirt: float = spec["skirt"]
			var mesh: ArrayMesh = _backdrop_ring(stride, outer, inner, skirt)
			mesh.surface_set_material(0, material)
			var node_name: String = spec["name"]
			var mesh_path: String = "%s%s.res" % [TerrainConsts.CHUNK_DIR, node_name.to_snake_case()]
			_save_res(mesh, mesh_path)
			print("[BUILD] %s tris=%d" % [node_name, mesh.surface_get_array_index_len(0) / 3])
			var inst: MeshInstance3D = MeshInstance3D.new()
			inst.name = node_name
			inst.mesh = mesh
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_backdrop_nodes.append(inst)
	var holder: Node3D = Node3D.new()
	holder.name = "Backdrop"
	root.add_child(holder)
	holder.owner = root
	for node: MeshInstance3D in _backdrop_nodes:
		var copy: MeshInstance3D = MeshInstance3D.new()
		copy.name = node.name
		copy.mesh = node.mesh
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(copy)
		copy.owner = root
