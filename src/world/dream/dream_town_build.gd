class_name DreamTownBuild
extends RefCounted
## The drowned village's solid things (DreamTown): the real building scenes at their true places round the well,
## rebuilt as meshes only. No script of theirs ever runs (the scenes are read outside the tree and freed). Every
## house leans toward the well and is stretched, more with height and distance, its brick chimney goes crooked and the
## church tower goes on too long; whatever lies under the water is cut away (the water is opaque, and the mirror camera
## looks up from under it). The ground floor stays true, so the collision is the buildings' own, unchanged.
##
## The game reads the town from its bake (DreamTownBake) and builds it here only when there is none.
## Town coordinates: x and z are the world's (the well is the origin), y = 0 is the water.

const POIS_PATH: String = "res://content_src/world/pois.json"
const SCENE_DIR: String = "res://scenes/world/poi/"
const GLOW_SHADER: String = "res://scenes/world/buildings/glow.gdshader"
const TERRAIN_MATERIAL: String = "res://scenes/world/terrain_master.tres"       # what the chunks' meshes wear
## The water stands this far above the ground at the well: the square is a mirror.
const WATER_ABOVE_WELL_M: float = 0.07
## Places farther than this from the well are left in the haze (the inn is 94 m out, the gate 118).
const REACH_M: float = 120.0
const SKIP_TYPES: Array[String] = ["crossroads", "dressing", "vegetation", "manor", "barracks", "crypt", "hut", "cave", "arrival"]
## Parts of a building that are only seen from inside, or are the real world's light.
const SKIP_PARTS: Array[String] = ["Room", "Shaft", "Mirror", "HearthFire", "LanternFar", "LanternGlass", "Props",
		"Fireplace", "Ceiling", "Graves"]
## Yards that are flattened down to the water, so that whoever stands there stands in it: xz, inner and outer radius.
const FLATS: Array[Vector4] = [Vector4(36.0, -44.0, 13.0, 24.0), Vector4(46.0, 22.0, 11.0, 19.0)]
const FLAT_Y: float = -0.1
## The gate lies far below: this much of it is left standing out of the water.
const GATE_OUT_M: float = 2.4
## Everything below this is cut away.
const CUT_Y: float = -0.05
## The distortion begins above the ground floor.
const TRUE_HEIGHT_M: float = 1.2
const LEAN: Vector2 = Vector2(0.14, 0.27)          # toward the well per metre of height, near it and far from it
## ...and aside, one house this way and the next that way: a lean toward the well alone does not show from the well.
const SWAY: float = 0.13
const BEND: float = 0.008                          # ...and per metre squared: the walls curve as they go
const STRETCH: Vector2 = Vector2(1.12, 1.5)
const FAR_M: float = 75.0
const TOWER_FROM_M: float = 10.5
const TOWER_STRETCH: float = 1.85
const CHIMNEY_FROM_M: float = 3.2
const GROUND_HALF: int = 112
const WINDOW_JOIN_M: float = 0.62
const SHINGLES: String = "mat_house_wood"
const INN_EAVES_M: float = 6.0                     # the inn's wood above it is its roof


## How one building is pulled out of shape.
class Warp extends RefCounted:
	var base_y: float = 0.0
	var toward: Vector3 = Vector3.ZERO      # unit, along the ground, to the well
	var lean: float = 0.0
	var sway: float = 0.0
	var bend: float = 0.0
	var stretch: float = 1.0
	var tower: float = 1.0

	func point(p: Vector3, chimney: bool) -> Vector3:
		var h: float = p.y - base_y
		var e: float = maxf(h - TRUE_HEIGHT_M, 0.0)
		var out: Vector3 = p
		out.y += (stretch - 1.0) * e
		out.y += (tower - 1.0) * maxf(h - TOWER_FROM_M, 0.0)
		# a tower leans from its own foot, not from the ground: or it would hang over the whole square
		var lean_h: float = minf(e, TOWER_FROM_M)
		out += toward * (lean * lean_h + bend * lean_h * lean_h)
		out += Vector3(-toward.z, 0.0, toward.x) * (sway * lean_h)
		if chimney and h > CHIMNEY_FROM_M:
			var up: float = h - CHIMNEY_FROM_M
			var side: Vector3 = Vector3(-toward.z, 0.0, toward.x)
			out += side * (0.16 * up + 0.3 * sin(up * 2.3))
			out.y += 0.35 * up
		return out

	func normal(n: Vector3, p: Vector3) -> Vector3:
		var e: float = clampf(p.y - base_y - TRUE_HEIGHT_M, 0.0, TOWER_FROM_M)
		var slope: float = (lean + 2.0 * bend * e) if e > 0.0 else 0.0
		var aside: float = sway if e > 0.0 else 0.0
		return Vector3(n.x, n.y - slope * n.dot(toward) - aside * n.dot(Vector3(-toward.z, 0.0, toward.x)), n.z).normalized()


## One surface being put together.
class Bucket extends RefCounted:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var t: PackedFloat32Array = PackedFloat32Array()
	var c: PackedColorArray = PackedColorArray()
	var uv: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()


## A lit window, or one that could be: the middle of its panes and the way it faces.
class Pane extends RefCounted:
	var at: Vector3
	var out: Vector3
	var place: StringName


## A building as built.
class House extends RefCounted:
	var id: StringName
	var at: Vector3                          # its origin (on its ground)
	var yaw: float = 0.0
	var mesh: ArrayMesh = null
	var panes: ArrayMesh = null              # the window panes: dark until lit
	var forge: ArrayMesh = null              # the forge's coals, always burning
	var box: AABB = AABB()                   # in its own frame, undistorted
	var far_from_well: float = 0.0


class Town extends RefCounted:
	var houses: Array[House] = []
	var windows: Array[Pane] = []
	var shapes: Array[Shape3D] = []
	var shape_at: Array[Transform3D] = []
	var ground: ArrayMesh = null
	var floor_shape: HeightMapShape3D = null
	var inn_faces: PackedVector3Array = PackedVector3Array()    # the inn's shingles, for candles on them
	var water_h: float = 0.0                 # the world height of the water (town y = 0)

	func house(id: StringName) -> House:
		for h: House in houses:
			if h.id == id:
				return h
		return null

	## True when `p` (town xz) stands inside a building's walls, `margin` wider.
	func indoors(p: Vector2, margin: float) -> bool:
		for h: House in houses:
			if h.id == &"poi_square" or h.id == &"poi_gate":
				continue
			var local: Vector3 = Basis(Vector3.UP, -h.yaw) * (Vector3(p.x, h.at.y, p.y) - h.at)
			if local.x > h.box.position.x - margin and local.x < h.box.end.x + margin \
					and local.z > h.box.position.z - margin and local.z < h.box.end.z + margin:
				return true
		return false

	## The height of the ground at town xz, above the water.
	func ground_y(x: float, z: float) -> float:
		return DreamTownBuild.height(x, z, water_h)


static var _town: Town = null
static var use_bake: bool = true              # off: the tests of the building itself
static var _reader: Thread = null             # reading the bake
## Without a display (the tests) the bake is read here first, and the thread only finds it: there the engine hands out the
## ids of meshes unguarded, and one made here meanwhile could get that of a house being read, which then came out empty.
static var _ahead: Resource = null


## The town, made once: meshes and shapes are shared by every DreamTown. All in one go.
static func town() -> Town:
	if _town == null:
		_town = load_bake()
	if _town == null:
		_town = build()
	return _town


## Starts reading the bake in a thread, for `town` or `build_spread` to take up. A thread of its own and not
## ResourceLoader.load_threaded_request: that reads on one of the engine's few pool threads. Meshes compile shaders that
## were never drawn as they are read, and wait for it; the pool does the compiling. While the first pictures are drawn
## the pool's other threads can all be waiting too, and with no shader cache (the first start of a build) the game then
## stands still for good.
static func request_bake() -> void:
	if _town == null and _reader == null and _has_bake():
		if DisplayServer.get_name() == "headless":
			_ahead = _read()
		_reader = Thread.new()
		if _reader.start(_read) != OK:
			_reader = null


static func _read() -> Resource:
	return load(DreamTownBake.PATH)


## Waits for a read that nobody has taken up: a thread may not be running when the program ends.
static func finish_reading() -> void:
	if _reader != null:
		_reader.wait_to_finish()
		_reader = null
	_ahead = null


static func _has_bake() -> bool:
	return use_bake and ResourceLoader.exists(DreamTownBake.PATH)


## The town from its bake, waiting for the thread if it is at it; null when there is none to be read.
static func load_bake() -> Town:
	if not _has_bake():
		return null
	var read: Resource = null
	if _reader != null:
		read = _reader.wait_to_finish()
		_reader = null
	else:
		read = load(DreamTownBake.PATH)
	_ahead = null
	var bake: DreamTownBake = read as DreamTownBake
	if bake == null:
		return null
	return bake.to_town(pane_material(), _wet_material())


## The town built from its scenes, now (the bake tool and its test; the game only without a bake).
static func build() -> Town:
	var t: Town = _new_town()
	for poi: Dictionary in _wanted():
		_build_poi(t, poi)
	_build_ground(t)
	return t


## The same town for the loading screen: the frames go on while the bake is read, or without one there is a frame
## between one place and the next; `progress` is told the share done. False when `host` left the tree meanwhile.
static func build_spread(host: Node, progress: Callable = Callable()) -> bool:
	if _town != null:
		return true
	var tree: SceneTree = host.get_tree()
	if _has_bake():
		request_bake()
		while _reader != null and _reader.is_alive():
			await tree.process_frame
			if not is_instance_valid(host) or not host.is_inside_tree():
				return false
		if _town == null:
			_town = load_bake()
		if _town != null:
			if progress.is_valid():
				progress.call(1.0)
			return true
	var t: Town = _new_town()
	var wanted: Array[Dictionary] = _wanted()
	for i: int in range(wanted.size() + 1):
		await tree.process_frame
		if not is_instance_valid(host) or not host.is_inside_tree():
			return false
		if _town != null:
			return true                          # someone needed it at once and built it whole
		if i < wanted.size():
			_build_poi(t, wanted[i])
		else:
			_build_ground(t)
		if progress.is_valid():
			progress.call(float(i + 1) / float(wanted.size() + 1))
	_town = t
	return true


static func _new_town() -> Town:
	var t: Town = Town.new()
	t.water_h = HeightField.shared().height_at(0.0, 0.0) + WATER_ABOVE_WELL_M
	return t


## The points of interest that stand in the village.
static func _wanted() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	var root: Dictionary = data
	for poi: Dictionary in JsonUtil.get_array(root, "pois"):
		var id: String = JsonUtil.get_string(poi, "id")
		var at: Vector2 = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
		if at.length() > REACH_M or SKIP_TYPES.has(JsonUtil.get_string(poi, "type")) \
				or not ResourceLoader.exists(SCENE_DIR + id + ".tscn"):
			continue
		out.append(poi)
	return out


static func _build_poi(t: Town, poi: Dictionary) -> void:
	var at: Vector2 = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
	_build_place(t, StringName(JsonUtil.get_string(poi, "id")), Vector3(at.x, height(at.x, at.y, t.water_h), at.y),
			deg_to_rad(JsonUtil.get_float(poi, "yaw")))


static func height(x: float, z: float, water_h: float) -> float:
	var h: float = HeightField.shared().height_at(x, z) - water_h
	for f: Vector4 in FLATS:
		h = lerpf(FLAT_Y, h, smoothstep(f.z, f.w, Vector2(x - f.x, z - f.y).length()))
	return h


static func _build_place(t: Town, id: StringName, at: Vector3, yaw: float) -> void:
	var packed: PackedScene = load(SCENE_DIR + String(id) + ".tscn") as PackedScene
	var scene: Node3D = packed.instantiate() as Node3D
	if id == &"poi_gate":
		at.y = GATE_OUT_M - 5.2
	var house: House = House.new()
	house.id = id
	house.at = at
	house.yaw = yaw
	var flat: Vector3 = Vector3(at.x, 0.0, at.z)
	house.far_from_well = flat.length()
	var warp: Warp = Warp.new()
	warp.base_y = at.y
	var share: float = clampf(house.far_from_well / FAR_M, 0.0, 1.0)
	# the square's stalls and well stand round the middle: they keep their shape
	if id != &"poi_square" and id != &"poi_gate":
		warp.toward = -flat.normalized()
		warp.lean = lerpf(LEAN.x, LEAN.y, share)
		warp.bend = BEND
		warp.sway = SWAY if String(id).hash() % 2 == 0 else -SWAY
		warp.stretch = lerpf(STRETCH.x, STRETCH.y, share)
	if id == &"poi_church":
		warp.lean = 0.035
		warp.bend = 0.0015
		warp.sway = 0.0
		warp.stretch = 1.05
		warp.tower = TOWER_STRETCH
	var solid: Dictionary[Material, Bucket] = {}
	var panes: Dictionary[Material, Bucket] = {}
	var forge: Dictionary[Material, Bucket] = {}
	var found: Array[Pane] = []
	_walk(t, scene, Transform3D(Basis(Vector3.UP, yaw), at), house, warp, solid, panes, forge, found)
	scene.free()
	house.mesh = _commit(solid)
	house.panes = _commit(panes)
	house.forge = _commit(forge)
	var middle: Vector3 = Transform3D(Basis(Vector3.UP, yaw), at) * house.box.get_center()
	for w: Pane in found:
		w.place = id
		w.out = w.out.normalized()
		var away: Vector3 = Vector3(w.at.x - middle.x, 0.0, w.at.z - middle.z)
		if w.out.dot(away) < 0.0:
			w.out = -w.out
		t.windows.append(w)
	t.houses.append(house)


static func _walk(t: Town, node: Node, parent_xf: Transform3D, house: House, warp: Warp, solid: Dictionary[Material, Bucket],
		panes: Dictionary[Material, Bucket], forge: Dictionary[Material, Bucket], found: Array[Pane]) -> void:
	for child: Node in node.get_children():
		var n3: Node3D = child as Node3D
		var xf: Transform3D = parent_xf if n3 == null else parent_xf * n3.transform
		var skip: bool = false
		for part: String in SKIP_PARTS:
			skip = skip or String(child.name).contains(part)
		var shape: CollisionShape3D = child as CollisionShape3D
		if shape != null and shape.shape != null and not shape.disabled and node is StaticBody3D:
			t.shapes.append(shape.shape)
			t.shape_at.append(xf)
		if skip:
			continue
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi != null and mi.mesh != null and mi.visible and mi.visibility_range_end <= 0.0 \
				and not (mi.name == &"Mesh" and node is CollisionObject3D and _placeholder(mi.mesh)):
			var own: Transform3D = house_frame(house).affine_inverse() * xf
			var box: AABB = own * mi.mesh.get_aabb()
			house.box = box if house.box.size == Vector3.ZERO else house.box.merge(box)
			for s: int in range(mi.mesh.get_surface_count()):
				_surface(t, mi, s, xf, house, warp, solid, panes, forge, found)
		_walk(t, child, xf, house, warp, solid, panes, forge, found)


static func house_frame(h: House) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, h.yaw), h.at)


static func _placeholder(mesh: Mesh) -> bool:
	return mesh.get_faces().size() <= 36


static func _surface(t: Town, mi: MeshInstance3D, s: int, xf: Transform3D, house: House, warp: Warp,
		solid: Dictionary[Material, Bucket], panes: Dictionary[Material, Bucket], forge: Dictionary[Material, Bucket],
		found: Array[Pane]) -> void:
	var mat: Material = mi.get_active_material(s)
	if mat == null:
		return
	var file: String = mat.resource_path.get_file().get_basename()
	if file == "iron_lantern_glow" or file == "belfry_glow" or mat.resource_path.contains("poi_inn.tscn"):
		return                                  # the real world's lamps
	var into: Dictionary[Material, Bucket] = solid
	var pane: bool = false
	if file == "forge_glow":
		into = forge
	elif file.ends_with("window_glow") or file.ends_with("glow") and String(mi.name).contains("Glow"):
		into = panes
		pane = true
	var key: Material = pane_material() if pane else mat
	if not into.has(key):
		into[key] = Bucket.new()
	var arrays: Array = mi.mesh.surface_get_arrays(s)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var chimney: bool = file.begins_with("mat_brick")
	var basis: Basis = xf.basis.orthonormalized()
	for i: int in range(verts.size()):
		var p: Vector3 = xf * verts[i]
		normals[i] = warp.normal(basis * normals[i], p)
		verts[i] = warp.point(p, chimney)
	if pane:
		var panes_index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		_find_panes(verts, normals, panes_index, found)
	if house.id == &"poi_inn" and String(mi.name) == "Outside" and file == SHINGLES:
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var upright: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]       # not bent yet
		for i: int in range(0, index.size(), 3):
			if upright[index[i]].y > INN_EAVES_M:
				t.inn_faces.append_array([verts[index[i]], verts[index[i + 1]], verts[index[i + 2]]])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	_append(into[key], arrays)


static var _pane: ShaderMaterial = null


## Every window of the dream village: dark glass, amber when its building's `night_level` says so.
static func pane_material() -> ShaderMaterial:
	if _pane == null:
		_pane = ShaderMaterial.new()
		_pane.shader = load(GLOW_SHADER) as Shader
		_pane.set_shader_parameter(&"glow_color", Color(1.0, 0.47, 0.12))
		_pane.set_shader_parameter(&"glow_energy", 1.7)     # more and the mirror, which clips, turns it yellow-green
	return _pane


static func _find_panes(verts: PackedVector3Array, normals: PackedVector3Array, index: PackedInt32Array,
		found: Array[Pane]) -> void:
	var sums: PackedVector3Array = PackedVector3Array()
	var counts: PackedInt32Array = PackedInt32Array()
	var outs: PackedVector3Array = PackedVector3Array()
	for k: int in range(0, index.size(), 3):
		var mid: Vector3 = (verts[index[k]] + verts[index[k + 1]] + verts[index[k + 2]]) / 3.0
		var n: Vector3 = normals[index[k]]
		if absf(n.y) > 0.6:
			continue
		var j: int = 0
		while j < sums.size() and mid.distance_to(sums[j] / counts[j]) > WINDOW_JOIN_M:
			j += 1
		if j == sums.size():
			sums.append(Vector3.ZERO)
			counts.append(0)
			outs.append(Vector3(n.x, 0.0, n.z))
		sums[j] += mid
		counts[j] += 1
	for j: int in range(sums.size()):
		var w: Pane = Pane.new()
		w.at = sums[j] / counts[j]
		w.out = outs[j]
		found.append(w)


## Adds a surface to its bucket, cutting away what is under the water.
static func _append(b: Bucket, arrays: Array) -> void:
	var src: Bucket = Bucket.new()
	src.v = arrays[Mesh.ARRAY_VERTEX]
	src.n = arrays[Mesh.ARRAY_NORMAL]
	if arrays[Mesh.ARRAY_TANGENT] != null:
		src.t = arrays[Mesh.ARRAY_TANGENT]
	if arrays[Mesh.ARRAY_COLOR] != null:
		src.c = arrays[Mesh.ARRAY_COLOR]
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		src.uv = arrays[Mesh.ARRAY_TEX_UV]
	if arrays[Mesh.ARRAY_TEX_UV2] != null:
		src.uv2 = arrays[Mesh.ARRAY_TEX_UV2]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null \
			else PackedInt32Array(range(src.v.size()))
	var moved: PackedInt32Array = PackedInt32Array()      # where each source vertex went, or -1
	moved.resize(src.v.size())
	moved.fill(-1)
	for k: int in range(0, index.size(), 3):
		var a: int = index[k]
		var c: int = index[k + 1]
		var d: int = index[k + 2]
		var up_a: bool = src.v[a].y >= CUT_Y
		var up_c: bool = src.v[c].y >= CUT_Y
		var up_d: bool = src.v[d].y >= CUT_Y
		if up_a and up_c and up_d:
			for i: int in [a, c, d]:
				if moved[i] < 0:
					moved[i] = _add(b, src, i, i, 0.0)
				b.idx.append(moved[i])
		elif up_a or up_c or up_d:
			var poly: PackedInt32Array = PackedInt32Array()
			var tri: PackedInt32Array = PackedInt32Array([a, c, d])
			for e: int in range(3):
				var i: int = tri[e]
				var j: int = tri[(e + 1) % 3]
				if src.v[i].y >= CUT_Y:
					if moved[i] < 0:
						moved[i] = _add(b, src, i, i, 0.0)
					poly.append(moved[i])
				if (src.v[i].y >= CUT_Y) != (src.v[j].y >= CUT_Y):
					poly.append(_add(b, src, i, j, (CUT_Y - src.v[i].y) / (src.v[j].y - src.v[i].y)))
			for e: int in range(1, poly.size() - 1):
				b.idx.append_array(PackedInt32Array([poly[0], poly[e], poly[e + 1]]))


## Puts vertex `i` (or the point `f` of the way to `j`) into the bucket and returns where.
static func _add(b: Bucket, src: Bucket, i: int, j: int, f: float) -> int:
	var at: int = b.v.size()
	b.v.append(src.v[i].lerp(src.v[j], f))
	b.n.append(src.n[i].lerp(src.n[j], f).normalized())
	if not src.t.is_empty():
		for q: int in range(4):
			b.t.append(src.t[i * 4 + q])
	if not src.c.is_empty():
		b.c.append(src.c[i].lerp(src.c[j], f))
	if not src.uv.is_empty():
		b.uv.append(src.uv[i].lerp(src.uv[j], f))
	if not src.uv2.is_empty():
		b.uv2.append(src.uv2[i].lerp(src.uv2[j], f))
	return at


static func _commit(buckets: Dictionary[Material, Bucket]) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for mat: Material in buckets:
		var b: Bucket = buckets[mat]
		if b.idx.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b.v
		arrays[Mesh.ARRAY_NORMAL] = b.n
		if b.t.size() == b.v.size() * 4:
			arrays[Mesh.ARRAY_TANGENT] = b.t
		if b.c.size() == b.v.size():
			arrays[Mesh.ARRAY_COLOR] = b.c
		if b.uv.size() == b.v.size():
			arrays[Mesh.ARRAY_TEX_UV] = b.uv
		if b.uv2.size() == b.v.size():
			arrays[Mesh.ARRAY_TEX_UV2] = b.uv2
		arrays[Mesh.ARRAY_INDEX] = b.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh if mesh.get_surface_count() > 0 else null


## The terrain's own material, darker and wet.
static func _wet_material() -> ShaderMaterial:
	var wet: ShaderMaterial = (load(TERRAIN_MATERIAL) as ShaderMaterial).duplicate() as ShaderMaterial
	wet.set_shader_parameter(&"tint", Color(0.32, 0.36, 0.42))
	wet.set_shader_parameter(&"roughness", 0.85)
	wet.set_shader_parameter(&"specular", 0.12)
	wet.set_shader_parameter(&"roughness_min", 0.8)
	wet.set_shader_parameter(&"normal_scale", 0.55)
	# the game's rain sheen mirrors a pale sky: here it lay in white sheets on the church's shore
	for sheen: StringName in [&"paving_sheen", &"mire_sheen", &"joint_water", &"puddle_amount"]:
		wet.set_shader_parameter(sheen, 0.0)
	wet.set_shader_parameter(&"porosity", 0.0)
	return wet


## The ground that stands out of the water (the terrain's own chunk meshes, darker and wet), and the floor to walk on.
static func _build_ground(t: Town) -> void:
	var buckets: Dictionary[Material, Bucket] = {}
	var wet: ShaderMaterial = _wet_material()
	buckets[wet] = Bucket.new()
	for ix: int in range(6, 10):
		for iz: int in range(6, 10):
			var near: bool = ix >= 7 and ix <= 8 and iz >= 7 and iz <= 8
			var path: String = "%s%s_lod%d.res" % [TerrainConsts.CHUNK_DIR, TerrainConsts.chunk_name(ix, iz), 0 if near else 1]
			var mesh: Mesh = load(path) as Mesh
			var origin: Vector3 = TerrainConsts.chunk_origin(ix, iz)
			var arrays: Array = mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i: int in range(verts.size()):
				var p: Vector3 = verts[i] + origin
				var real: float = HeightField.shared().height_at(p.x, p.z) - t.water_h
				# the mesh's skirts hang below the ground: they keep their drop
				p.y = height(p.x, p.z, t.water_h) + minf(p.y - t.water_h - real, 0.0)
				verts[i] = p
			arrays[Mesh.ARRAY_VERTEX] = verts
			_append(buckets[wet], arrays)
	t.ground = _commit(buckets)
	var size: int = GROUND_HALF * 2 + 1
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	for l: int in range(size):
		for k: int in range(size):
			heights[l * size + k] = height(k - GROUND_HALF, l - GROUND_HALF, t.water_h)
	t.floor_shape = HeightMapShape3D.new()
	t.floor_shape.map_width = size
	t.floor_shape.map_depth = size
	t.floor_shape.map_data = heights
