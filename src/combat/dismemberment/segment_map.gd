class_name SegmentMap
extends RefCounted
## What a segmented body mesh says about its 13 segments, read once from its arrays (UV2 as in architecture.md 6.4) and
## cached per mesh: which bind (bone) each segment follows, where each segment and each stump cap sits at rest, and the
## skinning data to pose any set of segments on the CPU (for the collision box of a severed limb).

static var _cache: Dictionary[int, SegmentMap] = {}

var vertex_count: int = 0
var vertices: PackedVector3Array = PackedVector3Array()
var indices: PackedInt32Array = PackedInt32Array()         # the triangles (BloodFx moves a wound onto them)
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
## The triangles in small patches (one bone, one PATCH_M cell at rest), so that only those near a blow are looked at (BloodFx). Built at the
## first blow on the mesh.
var patch_tris: Array[PackedInt32Array] = []               # where each triangle of the patch starts in `indices`
var patch_bind: PackedInt32Array = PackedInt32Array()      # the bone the patch goes with
var patch_centre: PackedVector3Array = PackedVector3Array()   # mesh space, at rest
var patch_radius: PackedFloat32Array = PackedFloat32Array()
var patch_others: Array[PackedInt32Array] = []             # the other bones that move corners of the patch
var patch_loose: PackedFloat32Array = PackedFloat32Array()    # the greatest share those have on a corner of it
var patch_share: Array[PackedFloat32Array] = []            # ... and per triangle
## The patches by the bone they go with, each with a ball round all of its patches, so that a blow passes over the far
## limbs without looking at their patches.
var group_bind: PackedInt32Array = PackedInt32Array()
var group_patches: Array[PackedInt32Array] = []
var group_centre: PackedVector3Array = PackedVector3Array()   # mesh space, at rest
var group_radius: PackedFloat32Array = PackedFloat32Array()
var group_loose: PackedFloat32Array = PackedFloat32Array()    # the greatest patch_loose among them
var patch_mid: Array[PackedVector3Array] = []              # per triangle of a patch: its middle at rest ...
var patch_reach: Array[PackedFloat32Array] = []            # ... and how far its corners stand from it

const PATCH_M: float = 0.1
const OWN: StringName = &"segment_map"        # meta of a mesh cut for one body: its map, so that it is neither read back nor cached


static func for_mesh(mesh: Mesh, skin: Skin) -> SegmentMap:
	if mesh.has_meta(OWN):
		var own: SegmentMap = mesh.get_meta(OWN)
		return own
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
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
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
	build_patches()


## Groups the triangles for the skin search of a wound. Done as the body is read, so no blow pays for it.
func build_patches() -> void:
	if not patch_bind.is_empty() or indices.is_empty() or weights.size() < vertex_count * stride:
		return
	var found: Dictionary[Vector4i, int] = {}
	for t: int in range(0, indices.size() - 2, 3):
		var v: int = indices[t]
		var top: int = v * stride
		for j: int in range(v * stride + 1, v * stride + stride):
			if weights[j] > weights[top]:
				top = j
		var cell: Vector3i = Vector3i((vertices[v] / PATCH_M).floor())
		var key: Vector4i = Vector4i(bones[top], cell.x, cell.y, cell.z)
		if not found.has(key):
			found[key] = patch_tris.size()
			patch_tris.append(PackedInt32Array())
			patch_bind.append(bones[top])
		patch_tris[found[key]].append(t)
	for p: int in range(patch_tris.size()):
		var box: AABB = AABB(vertices[indices[patch_tris[p][0]]], Vector3.ZERO)
		for t: int in patch_tris[p]:
			for k: int in range(3):
				box = box.expand(vertices[indices[t + k]])
		patch_centre.append(box.get_center())
		var loosest: float = 0.0
		var others: PackedInt32Array = PackedInt32Array()
		var shares: PackedFloat32Array = PackedFloat32Array()
		var mids: PackedVector3Array = PackedVector3Array()
		var reaches: PackedFloat32Array = PackedFloat32Array()
		for t: int in patch_tris[p]:
			var a: Vector3 = vertices[indices[t]]
			var b: Vector3 = vertices[indices[t + 1]]
			var c: Vector3 = vertices[indices[t + 2]]
			var mid: Vector3 = (a + b + c) / 3.0
			mids.append(mid)
			var loose: float = 0.0
			for k: int in range(3):
				var i: int = indices[t + k] * stride
				var own: float = 0.0
				var whole: float = 0.0
				for j: int in range(i, i + stride):
					whole += weights[j]
					if bones[j] == patch_bind[p]:
						own += weights[j]
					elif weights[j] > 0.0 and not others.has(bones[j]):
						others.append(bones[j])
				loose = maxf(loose, 1.0 - own / maxf(whole, 0.001))
			loosest = maxf(loosest, loose)
			shares.append(loose)
			reaches.append(sqrt(maxf(mid.distance_squared_to(a), maxf(mid.distance_squared_to(b), mid.distance_squared_to(c)))))
		patch_mid.append(mids)
		patch_reach.append(reaches)
		patch_radius.append(box.size.length() * 0.5)
		patch_others.append(others)
		patch_loose.append(loosest)
		patch_share.append(shares)
	_build_groups()


func _build_groups() -> void:
	var found: Dictionary[int, PackedInt32Array] = {}
	for p: int in range(patch_bind.size()):
		var of_bind: PackedInt32Array = found.get(patch_bind[p], PackedInt32Array())
		of_bind.append(p)
		found[patch_bind[p]] = of_bind
	for bind: int in found:
		var members: PackedInt32Array = found[bind]
		var box: AABB = AABB(patch_centre[members[0]], Vector3.ZERO)
		for p: int in members:
			box = box.expand(patch_centre[p])
		var radius: float = 0.0
		var loose: float = 0.0
		for p: int in members:
			radius = maxf(radius, box.get_center().distance_to(patch_centre[p]) + patch_radius[p])
			loose = maxf(loose, patch_loose[p])
		group_bind.append(bind)
		group_patches.append(members)
		group_centre.append(box.get_center())
		group_radius.append(radius)
		group_loose.append(loose)


## True when the mesh has at least two segments (a child recipe keeps every face in segment 0).
func is_segmented() -> bool:
	return present_mask != 0 and (present_mask & (present_mask - 1)) != 0


## Bind pose of a bind index (identity when the mesh has no skin).
func bind_pose(index: int) -> Transform3D:
	if index >= 0 and index < binds.size():
		return binds[index]
	return Transform3D.IDENTITY
