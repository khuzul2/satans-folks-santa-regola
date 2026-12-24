class_name ExactDent
extends RefCounted
## Real geometry of a club blow (trial "exact cuts"): the body's mesh is pushed in round the hit, and a broken limb is bent
## beyond the break, both in mesh (rest) space, so that they follow the skin however the body moves, in a ragdoll too, and
## cost nothing after the blow. Pure functions of a MeshSlicer.Source; gear over the place moves with the flesh.
## Where the mesh is coarser than the dent, the triangles round it are split first (every triangle that shares a split edge
## splits it, so that no crack opens).


class Dent extends RefCounted:
	var centre: Vector3 = Vector3.ZERO      # rest, on the skin
	var out: Vector3 = Vector3.BACK         # rest, outward normal there
	var radius: float = 0.08
	var depth: float = 0.02
	var over: float = OVER_M                # what lies this far above the skin moves in full ...
	var over_end: float = OVER_END_M        # ... and nothing above this
	var flat: bool = false                  # a broad flat floor and a steep side (a skull), not a bowl
	var face: Plane = Plane()               # nothing below this is pushed (a face under a caved crown); zero normal: none


class Bend extends RefCounted:
	var point: Vector3 = Vector3.ZERO       # rest, the break, on the bone
	var along: Vector3 = Vector3.DOWN       # rest, the bone, from its joint outward
	var turn: Basis = Basis.IDENTITY        # rest, what lies beyond the break is turned by this about `point`
	var binds: PackedInt32Array = PackedInt32Array()   # the struck bone's binds (its own subtree without the next joint's)


const EDGE_M: float = 0.022                # an edge longer than this inside the dent is split ...
const LEVELS: int = 3                      # ... at most this many times over
const LONGEST_M: float = 0.4               # no edge of a body is longer
const OVER_M: float = 0.04                 # what lies this far above the skin moves in full (straps, a hat) ...
const OVER_END_M: float = 0.085            # ... and nothing above this
const UNDER_SHARE: float = 2.2             # x depth: how far under the skin the push still reaches
const UNEVEN: float = 0.3                  # share of the depth that varies over the place (crushed, not a smooth bowl)
const FACE_BLEND_M: float = 0.045          # the dent comes to full over this far above the face
const BEND_BLEND_M: float = 0.022          # the break spreads this far either way along the bone
const BEND_REACH_M: float = 0.17           # nothing farther from the bone than this is bent


## The dent's push (rest space) at `p`: a function of the place alone, so that vertices that share a place stay together.
static func push_at(d: Dent, p: Vector3) -> Vector3:
	var v: Vector3 = p - d.centre
	var h: float = v.dot(d.out)
	var x2: float = (v - d.out * h).length_squared() / (d.radius * d.radius)
	if x2 >= 1.0:
		return Vector3.ZERO
	var under: float = maxf(d.depth * UNDER_SHARE, 0.03)
	var z: float = 1.0 - smoothstep(d.over, d.over_end, h) if h > 0.0 else 1.0 - smoothstep(under * 0.5, under, -h)
	if d.face.normal != Vector3.ZERO:
		z *= smoothstep(0.0, FACE_BLEND_M, d.face.distance_to(p))
	if z <= 0.0:
		return Vector3.ZERO
	var uneven: float = 1.0 + UNEVEN * sin(p.x * 173.0 + 1.3) * sin(p.y * 211.0) * sin(p.z * 157.0 + 0.7)
	var bowl: float = 1.0 - smoothstep(0.45, 1.0, sqrt(x2)) if d.flat else (1.0 - x2) * (1.0 - x2)
	return -d.out * (d.depth * bowl * z * uneven)


## `src` dented. A new Source; `src` is left as it is.
static func dented(src: MeshSlicer.Source, d: Dent) -> MeshSlicer.Source:
	var out: MeshSlicer.Source = _copy(src)
	var welds: Dictionary[Vector3i, int] = {}
	for level: int in range(LEVELS):
		if not _split(out, d.centre, d.radius, welds):
			break
	for v: int in range(out.verts.size()):
		var p: Vector3 = out.verts[v]
		var push: Vector3 = push_at(d, p)
		if push == Vector3.ZERO:
			continue
		out.verts[v] = p + push
		# the normal leans as the bowl's side does
		var away: Vector3 = p - d.centre
		away -= d.out * away.dot(d.out)
		var r: float = away.length()
		if r > 0.0005:
			var x: float = r / d.radius
			var slope: float = 4.0 * d.depth * x * maxf(1.0 - x * x, 0.0) / d.radius
			var n: Vector3 = out.normals[v]
			out.normals[v] = (n - away / r * slope * signf(n.dot(d.out))).normalized()
	return out


## `src` with what lies beyond the break turned (the skin of the struck bone; the joints past it are turned by their bones).
static func bent(src: MeshSlicer.Source, b: Bend) -> MeshSlicer.Source:
	var out: MeshSlicer.Source = _copy(src)
	var welds: Dictionary[Vector3i, int] = {}
	for level: int in range(LEVELS):
		if not _split(out, b.point, 0.07, welds):
			break
	for v: int in range(out.verts.size()):
		var p: Vector3 = out.verts[v]
		# by the place first: most of the body is nowhere near the break, and its weights need no look
		var rel: Vector3 = p - b.point
		var s: float = rel.dot(b.along)
		var off: float = (rel - b.along * s).length()
		if s <= -BEND_BLEND_M or off >= BEND_REACH_M:
			continue
		var share: float = 0.0
		var total: float = 0.0
		for j: int in range(out.stride):
			var w: float = out.weights[v * out.stride + j]
			total += w
			if b.binds.has(out.bones[v * out.stride + j]):
				share += w
		if share <= 0.0:
			continue
		var k: float = smoothstep(-BEND_BLEND_M, BEND_BLEND_M, s) * share / maxf(total, 0.0001) * (1.0 - smoothstep(BEND_REACH_M * 0.8, BEND_REACH_M, off))
		if k <= 0.0:
			continue
		out.verts[v] = p.lerp(b.point + b.turn * rel, k)
		out.normals[v] = out.normals[v].lerp(b.turn * out.normals[v], k).normalized()
	return out


## The mesh of `src` (its cut faces, if it has any, as they were).
static func mesh_of(src: MeshSlicer.Source, skin_material: Material, cut_material: Material) -> ArrayMesh:
	var skin: Dictionary = {"v": src.verts, "n": src.normals, "t": src.tangents, "c": src.colors, "uv": src.uv, "uv2": src.uv2,
			"b": src.bones, "w": src.weights, "r": src.rest, "i": src.indices}
	var mesh: ArrayMesh = MeshSlicer.build([skin, src.caps], skin_material, cut_material)
	MeshSlicer.remember(mesh, src)
	return mesh


static func _copy(src: MeshSlicer.Source) -> MeshSlicer.Source:
	var out: MeshSlicer.Source = MeshSlicer.Source.new()
	out.verts = src.verts.duplicate()
	out.normals = src.normals.duplicate()
	out.tangents = src.tangents.duplicate()
	out.colors = src.colors.duplicate()
	out.uv = src.uv.duplicate()
	out.uv2 = src.uv2.duplicate()
	out.bones = src.bones.duplicate()
	out.weights = src.weights.duplicate()
	out.rest = src.rest.duplicate()
	out.indices = src.indices.duplicate()
	out.stride = src.stride
	out.caps = src.caps
	# what MeshSlicer worked out about the triangles carries over to the splits (classifying the whole mesh anew cost as
	# much as the blow's whole budget)
	out.weld = src.weld.duplicate()
	out.weld_count = src.weld_count
	out.tri_seg = src.tri_seg.duplicate()
	out.tri_cap = src.tri_cap.duplicate()
	out.tri_comp = src.tri_comp.duplicate()
	out.comp_kind = src.comp_kind.duplicate()
	return out


## Whether the edge a..b is split: long and inside the dent. By the places alone, so that both sides of a seam agree.
static func _wants(a: Vector3, b: Vector3, centre: Vector3, reach: float) -> bool:
	return a.distance_squared_to(b) > EDGE_M * EDGE_M \
			and Geometry3D.get_closest_point_to_segment(centre, a, b).distance_squared_to(centre) < reach * reach


## One round of splitting; false when nothing was split.
static func _split(src: MeshSlicer.Source, centre: Vector3, reach: float, welds: Dictionary[Vector3i, int]) -> bool:
	# only a triangle with a corner near enough can have an edge to split
	var near: PackedByteArray = PackedByteArray()
	near.resize(src.verts.size())
	# (an edge that comes within reach has a corner within reach and half its length)
	var far: float = (reach + LONGEST_M * 0.5) * (reach + LONGEST_M * 0.5)
	for v: int in range(src.verts.size()):
		near[v] = 1 if src.verts[v].distance_squared_to(centre) < far else 0
	var mids: Dictionary[Vector2i, int] = {}
	var split: bool = false
	for t: int in range(floori(float(src.indices.size()) / 3.0)):
		var i0: int = src.indices[t * 3]
		var i1: int = src.indices[t * 3 + 1]
		var i2: int = src.indices[t * 3 + 2]
		# (the others stay as and where they are: copying each of them was most of the cost)
		if near[i0] == 0 and near[i1] == 0 and near[i2] == 0:
			continue
		var tri: Array[int] = [i0, i1, i2]
		var mid: Array[int] = [-1, -1, -1]           # of the edges 0-1, 1-2, 2-0
		var count: int = 0
		for e: int in range(3):
			var a: int = tri[e]
			var b: int = tri[(e + 1) % 3]
			if not _wants(src.verts[a], src.verts[b], centre, reach):
				continue
			var key: Vector2i = Vector2i(mini(a, b), maxi(a, b))
			if not mids.has(key):
				mids[key] = _midpoint(src, key.x, key.y, welds)
			mid[e] = mids[key]
			count += 1
		if count == 0:
			continue
		var indices: PackedInt32Array = PackedInt32Array()
		if count == 3:
			split = true
			indices.append_array([tri[0], mid[0], mid[2], mid[0], tri[1], mid[1], mid[2], mid[1], tri[2], mid[0], mid[1], mid[2]])
		else:
			split = true
			_split_some(indices, tri, mid, count)
		# the first piece takes the triangle's place, the others go to the end
		for k: int in range(3):
			src.indices[t * 3 + k] = indices[k]
		for k: int in range(1, floori(float(indices.size()) / 3.0)):
			src.indices.append(indices[k * 3])
			src.indices.append(indices[k * 3 + 1])
			src.indices.append(indices[k * 3 + 2])
			src.tri_seg.append(src.tri_seg[t])
			src.tri_cap.append(src.tri_cap[t])
			src.tri_comp.append(src.tri_comp[t])
	return split


## A triangle with one or two of its edges split (`count` of them, at `mid`), appended to `indices`.
static func _split_some(indices: PackedInt32Array, tri: Array[int], mid: Array[int], count: int) -> void:
	# turn the triangle so that the first edge is split and, with two, the second as well
	var turn: int = 0
	while not (mid[turn] >= 0 and (count == 1 or mid[(turn + 1) % 3] >= 0)):
		turn += 1
	var p0: int = tri[turn]
	var p1: int = tri[(turn + 1) % 3]
	var p2: int = tri[(turn + 2) % 3]
	var m01: int = mid[turn]
	if count == 1:
		indices.append_array([p0, m01, p2, m01, p1, p2])
	else:
		var m12: int = mid[(turn + 1) % 3]
		indices.append_array([m01, p1, m12, p0, m01, m12, p0, m12, p2])


static func _midpoint(src: MeshSlicer.Source, a: int, b: int, welds: Dictionary[Vector3i, int]) -> int:
	var at: int = src.verts.size()
	src.verts.append((src.verts[a] + src.verts[b]) * 0.5)
	src.normals.append((src.normals[a] + src.normals[b]).normalized())
	if src.tangents.size() >= (maxi(a, b) + 1) * 4:
		for j: int in range(4):
			src.tangents.append(src.tangents[a * 4 + j])
	if not src.colors.is_empty():
		var colour: Color = src.colors[a].lerp(src.colors[b], 0.5)
		colour.a = src.colors[a].a                        # gear or flesh, never half
		src.colors.append(colour)
	if not src.uv.is_empty():
		src.uv.append((src.uv[a] + src.uv[b]) * 0.5)
	var u: Vector2 = src.uv2[a]
	var same: bool = floori(u.x * 16.0) == floori(src.uv2[b].x * 16.0) and (u.y > 0.95) == (src.uv2[b].y > 0.95)
	src.uv2.append((u + src.uv2[b]) * 0.5 if same else u)
	for j: int in range(3):
		src.rest.append((src.rest[a * 3 + j] + src.rest[b * 3 + j]) * 0.5)
	# the two sides of a seam make their midpoint at one rest place: one position id for both
	var at_rest: Vector3 = Vector3(src.rest[at * 3], src.rest[at * 3 + 1], src.rest[at * 3 + 2])
	var key: Vector3i = Vector3i((at_rest * MeshSlicer.WELD_PER_M).round())
	if not welds.has(key):
		welds[key] = src.weld_count
		src.weld_count += 1
	src.weld.append(welds[key])
	# mostly both ends hang on the same bones in the same order: their weights are just halved together
	var same_bones: bool = true
	for j: int in range(src.stride):
		if src.bones[a * src.stride + j] != src.bones[b * src.stride + j]:
			same_bones = false
			break
	if same_bones:
		for j: int in range(src.stride):
			src.bones.append(src.bones[a * src.stride + j])
			src.weights.append((src.weights[a * src.stride + j] + src.weights[b * src.stride + j]) * 0.5)
		return at
	# the heaviest `stride` of both ends' bones
	var share: Dictionary[int, float] = {}
	for v: int in [a, b]:
		for j: int in range(src.stride):
			var w: float = src.weights[v * src.stride + j]
			if w > 0.0:
				var bone: int = src.bones[v * src.stride + j]
				share[bone] = share.get(bone, 0.0) + w * 0.5
	var ranked: Array[Vector2] = []
	for bone: int in share:
		ranked.append(Vector2(share[bone], bone))
	ranked.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x > y.x)
	var total: float = 0.0
	for j: int in range(mini(ranked.size(), src.stride)):
		total += ranked[j].x
	for j: int in range(src.stride):
		var used: bool = j < ranked.size()
		src.bones.append(int(ranked[j].y) if used else 0)
		src.weights.append(ranked[j].x / total if used and total > 0.0 else 0.0)
	return at
