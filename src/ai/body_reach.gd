class_name BodyReach
extends RefCounted
## P3-Q: where the mesh of a body lies round each joint of its skeleton, so that "the box of the nearest bone" can stand for "the nearest vertex".
## Box of bone b = the bounds, in the bone's own space (the bind pose), of every vertex that b moves by at least MIN_WEIGHT. One pass over the mesh the
## first time a body is seen, cached by mesh for every later spawn of the same variant.

const SLACK_M: float = 0.04                       # a blended vertex lies a little off every one of its bones
const MIN_WEIGHT: float = 0.45                    # a bone counts every vertex it moves by at least this much

static var _cache: Dictionary[Mesh, Dictionary] = {}      # mesh -> Dictionary[StringName, AABB]


## Skeleton bone name -> bounds of its vertices in the bone's space, over every skinned mesh under `skeleton`.
static func boxes(skeleton: Skeleton3D) -> Dictionary[StringName, AABB]:
	var out: Dictionary[StringName, AABB] = {}
	if skeleton == null:
		return out
	for node: Node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi == null or mi.mesh == null or mi.skin == null:
			continue
		if not _cache.has(mi.mesh):
			_cache[mi.mesh] = _measure(mi.mesh, mi.skin)
		var per_mesh: Dictionary[StringName, AABB] = _cache[mi.mesh]
		for key: StringName in per_mesh:
			out[key] = out[key].merge(per_mesh[key]) if out.has(key) else per_mesh[key]
	return out


## Distance from `point` (in the bone's own space) to the box, 0 inside it.
static func distance_to_box(point: Vector3, box: AABB) -> float:
	var lo: Vector3 = box.position
	var hi: Vector3 = box.end
	var d: Vector3 = Vector3(maxf(maxf(lo.x - point.x, 0.0), point.x - hi.x), maxf(maxf(lo.y - point.y, 0.0), point.y - hi.y),
			maxf(maxf(lo.z - point.z, 0.0), point.z - hi.z))
	return d.length()


static func _measure(mesh: Mesh, skin: Skin) -> Dictionary[StringName, AABB]:
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	var used: Array[bool] = []
	for b: int in range(skin.get_bind_count()):
		lo.append(Vector3(INF, INF, INF))
		hi.append(Vector3(-INF, -INF, -INF))
		used.append(false)
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		if verts.is_empty() or bones.is_empty():
			continue
		var per: int = bones.size() / verts.size()
		for i: int in range(verts.size()):
			for k: int in range(per):
				var bone: int = bones[i * per + k]
				if weights[i * per + k] >= MIN_WEIGHT and bone >= 0 and bone < lo.size():
					var local: Vector3 = skin.get_bind_pose(bone) * verts[i]
					lo[bone] = lo[bone].min(local)
					hi[bone] = hi[bone].max(local)
					used[bone] = true
	var out: Dictionary[StringName, AABB] = {}
	for b: int in range(lo.size()):
		if used[b]:
			var pad: Vector3 = Vector3.ONE * SLACK_M
			out[StringName(skin.get_bind_name(b))] = AABB(lo[b] - pad, hi[b] - lo[b] + pad * 2.0)
	return out
