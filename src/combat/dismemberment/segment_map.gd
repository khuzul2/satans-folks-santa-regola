class_name SegmentMap
extends RefCounted
## What a segmented body mesh says about its 13 segments, read once from its arrays (UV2 as in architecture.md 6.4) and
## cached per mesh: which bind (bone) each segment follows, where each segment and each stump cap sits at rest, and the
## skinning data to pose any set of segments on the CPU (for the collision box of a severed limb).

static var _cache: Dictionary[int, SegmentMap] = {}

var vertex_count: int = 0
var vertices: PackedVector3Array = PackedVector3Array()
var seg_of: PackedInt32Array = PackedInt32Array()          # segment of each vertex
var bones: PackedInt32Array = PackedInt32Array()
var weights: PackedFloat32Array = PackedFloat32Array()
var stride: int = 4
var bind_names: PackedStringArray = PackedStringArray()
var binds: Array[Transform3D] = []
var present_mask: int = 0                                  # segments that have vertices
var main_bind: PackedInt32Array = PackedInt32Array()       # per segment: the bind with the most weight, -1 = none
var centre: PackedVector3Array = PackedVector3Array()      # per segment: mean rest position (mesh space)
var cap_pos: Dictionary[int, Vector3] = {}                 # key seg*16+partner: mean rest position of that cap
var cap_dir: Dictionary[int, Vector3] = {}                 # and its mean normal (points at the partner)


static func for_mesh(mesh: Mesh, skin: Skin) -> SegmentMap:
	var key: int = mesh.get_instance_id()
	if _cache.has(key) and _cache[key] != null:
		return _cache[key]
	var map: SegmentMap = SegmentMap.new()
	map._read(mesh, skin)
	_cache[key] = map
	return map


## The map of a mesh that is one body's alone (cut exactly): not cached, so it goes with that body.
static func of_own(mesh: Mesh, skin: Skin) -> SegmentMap:
	var map: SegmentMap = SegmentMap.new()
	map._read(mesh, skin)
	return map


## The map of arrays already on the CPU (a half made by MeshSlicer), with the binds of `like`. Safe on a worker thread.
static func of_arrays(verts: PackedVector3Array, normals: PackedVector3Array, uv2: PackedVector2Array, ids: PackedInt32Array,
		shares: PackedFloat32Array, like: SegmentMap) -> SegmentMap:
	var map: SegmentMap = SegmentMap.new()
	map.bind_names = like.bind_names
	map.binds = like.binds
	map._read_arrays(verts, normals, uv2, ids, shares)
	return map


static func clear_cache() -> void:
	_cache.clear()


static func key_of(segment: int, partner: int) -> int:
	return segment * 16 + partner


func _read(mesh: Mesh, skin: Skin) -> void:
	if skin != null:
		for i: int in range(skin.get_bind_count()):
			bind_names.append(String(skin.get_bind_name(i)))
			binds.append(skin.get_bind_pose(i))
	MeshSlicer.readbacks += 1
	var arrays: Array = mesh.surface_get_arrays(0)
	var ids: PackedInt32Array = PackedInt32Array()
	var shares: PackedFloat32Array = PackedFloat32Array()
	if arrays[Mesh.ARRAY_BONES] != null and arrays[Mesh.ARRAY_WEIGHTS] != null:
		ids = arrays[Mesh.ARRAY_BONES]
		shares = arrays[Mesh.ARRAY_WEIGHTS]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	_read_arrays(verts, normals, uv2, ids, shares)


func _read_arrays(verts: PackedVector3Array, normals: PackedVector3Array, uv2: PackedVector2Array, ids: PackedInt32Array,
		shares: PackedFloat32Array) -> void:
	vertices = verts
	vertex_count = vertices.size()
	bones = ids
	weights = shares
	if vertex_count > 0 and not bones.is_empty():
		stride = maxi(floori(float(bones.size()) / float(vertex_count)), 1)
	seg_of.resize(vertex_count)
	var sum_w: Array[Dictionary] = []
	var sum_p: PackedVector3Array = PackedVector3Array()
	var count: PackedInt32Array = PackedInt32Array()
	var cap_sum_p: Dictionary[int, Vector3] = {}
	var cap_sum_n: Dictionary[int, Vector3] = {}
	var cap_count: Dictionary[int, int] = {}
	for s: int in range(DismemberRules.SEGMENTS):
		sum_w.append({})
		sum_p.append(Vector3.ZERO)
		count.append(0)
	for v: int in range(vertex_count):
		var seg: int = clampi(floori(uv2[v].x * 16.0), 0, 15)
		seg_of[v] = seg
		if seg >= DismemberRules.SEGMENTS:
			continue
		present_mask |= 1 << seg
		if uv2[v].y > 0.95:
			var partner: int = clampi(floori((uv2[v].y - 1.0) * 16.0), 0, 15)
			var k: int = key_of(seg, partner)
			cap_sum_p[k] = cap_sum_p.get(k, Vector3.ZERO) + vertices[v]
			cap_sum_n[k] = cap_sum_n.get(k, Vector3.ZERO) + normals[v]
			cap_count[k] = cap_count.get(k, 0) + 1
			continue
		sum_p[seg] += vertices[v]
		count[seg] += 1
		var acc: Dictionary = sum_w[seg]
		for j: int in range(stride):
			var w: float = weights[v * stride + j] if weights.size() > v * stride + j else 0.0
			if w <= 0.0:
				continue
			var b: int = bones[v * stride + j]
			var prev: float = acc.get(b, 0.0)
			acc[b] = prev + w
	main_bind.resize(DismemberRules.SEGMENTS)
	centre.resize(DismemberRules.SEGMENTS)
	for s: int in range(DismemberRules.SEGMENTS):
		var best: int = -1
		var best_w: float = 0.0
		var acc2: Dictionary = sum_w[s]
		for b2: Variant in acc2:
			var bi: int = b2
			var total: float = acc2[b2]
			if total > best_w:
				best_w = total
				best = bi
		main_bind[s] = best
		centre[s] = sum_p[s] / float(maxi(count[s], 1))
	for k2: int in cap_sum_p:
		var n: float = float(cap_count[k2])
		cap_pos[k2] = cap_sum_p[k2] / n
		cap_dir[k2] = cap_sum_n[k2].normalized()


## True when the mesh has at least two segments (a child recipe keeps every face in segment 0).
func is_segmented() -> bool:
	return present_mask != 0 and (present_mask & (present_mask - 1)) != 0


## Bind pose of a bind index (identity when the mesh has no skin).
func bind_pose(index: int) -> Transform3D:
	if index >= 0 and index < binds.size():
		return binds[index]
	return Transform3D.IDENTITY
