class_name MeshSlicer
extends RefCounted
## Exact cut of a skinned, segmented body mesh by a plane given in the POSED skeleton space (trial "exact cuts").
## Pure static code on arrays, no nodes: `read` and `with_rest` run on the main thread once per mesh, `slice` may run
## on a WorkerThreadPool task. Both halves keep their skin weights; VERTEX stays in mesh space and CUSTOM0 carries the
## rest position of the original mesh (for the wound and cut-face shaders).
##
## Each segment (UV2.x, architecture.md 6.4) has a mode: SPLIT (triangles are cut by the plane) or a whole side, with
## an optional sphere in which it is split anyway (a joint). The body surface is capped; open cloth is cut and left
## open; small rigid pieces of gear go whole to the side that holds most of them.

const FINGER_M: float = 0.15              # a finger is shorter than this across its box
const CAP_MARK_A: float = 0.25          # COLOR.a of a cut face (skin has 0 gear, 1 flesh)
const SEGMENTS: int = 13
const KIND_BODY: int = 0
const KIND_CLOTH: int = 1
const KIND_RIGID: int = 2
const CLEAN_GAP_M: float = 0.04     # an outline closed across a gap up to this is a clean cap
const MAX_GAP_M: float = 0.15       # beyond this the body cannot be capped: the cut fails
const RIGID_DIAG_M: float = 0.4     # a loose component smaller than this is gear, not cloth
const RIGID_ONE_BONE: float = 0.9   # ... and so is one with this share of its corners on a single bone (shield, hat)
const GEAR_ALPHA: float = 0.0       # COLOR.a of gear vertices in a mesh made by `with_rest`: the wound shader leaves them
const WELD_PER_M: float = 20000.0
const HEAD_SEGMENT: int = 1
const SQUARINGS: Array[float] = [0.5, 1.0]
const SHIFTS_M: Array[float] = [0.035, -0.035]
const CAP_NEAR_M: float = 0.12       # a limb's cut face this near the wanted point is where it was meant to be
const CAP_RINGS: Array[float] = [0.82, 0.45]


## What is read from a mesh once.
class Source extends RefCounted:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var tangents: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	var uv: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var bones: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	var rest: PackedFloat32Array = PackedFloat32Array()      # CUSTOM0
	var indices: PackedInt32Array = PackedInt32Array()
	var stride: int = 4
	var weld: PackedInt32Array = PackedInt32Array()          # per vertex: id of its position
	var weld_count: int = 0
	var tri_seg: PackedInt32Array = PackedInt32Array()
	var tri_cap: PackedInt32Array = PackedInt32Array()       # -1: skin; else the partner of a joint cap
	var tri_comp: PackedInt32Array = PackedInt32Array()
	var comp_kind: PackedInt32Array = PackedInt32Array()
	var caps: Dictionary = {}                                # cap faces of earlier cuts (same keys as `_surface`), or empty
	var _gear: PackedInt32Array = PackedInt32Array()
	var _gear_listed: bool = false

	## The triangles that are gear (hat, shield, pauldron: vertex alpha below a half), listed once and kept.
	func gear() -> PackedInt32Array:
		if not _gear_listed:
			_gear_listed = true
			for t: int in range(tri_seg.size()):
				if colors[indices[t * 3]].a < 0.5:
					_gear.append(t)
		return _gear


## One cut. Points and plane are in the posed skeleton space; the piece is on the side the plane's normal points to.
class Cut extends RefCounted:
	var pose: Array[Transform3D] = []                        # per bind: bone global pose x bind pose
	var plane: Plane = Plane(Vector3.UP, 0.0)
	var split: PackedInt32Array = PackedInt32Array()         # per segment: 1 = split by the plane
	var side: PackedInt32Array = PackedInt32Array()          # per segment not split: 1 = goes to the piece
	var near: PackedVector3Array = PackedVector3Array()      # per segment not split: split anyway within near_m of here
	var near_m: PackedFloat32Array = PackedFloat32Array()    # 0 = never
	var hidden_mask: int = 0                                 # segments already severed (never cut, never capped)
	var region: PackedInt32Array = PackedInt32Array()        # per segment: 1 = a line of crossing may run through its body skin
	var reach_m: float = 0.22                                # lines of crossing this near the centre are cut
	var chain: int = 0                                       # limb and neck cuts: the segments that may leave (0: no check)
	var struck: int = -1                                     # ... and the one the blade goes through
	var gone: int = 0                                        # segments severed before this cut: never cut, not checked
	var map: SegmentMap = null                               # of the body: set to have the kept half's map made with it
	var axis: Vector3 = Vector3.ZERO                         # of the struck bone: a refused cut is tried again squarer to it
	var centre: Vector3 = Vector3.ZERO                       # where the cut is meant to be

	func _init() -> void:
		split.resize(13)
		side.resize(13)
		near.resize(13)
		near_m.resize(13)
		region.resize(13)


class Result extends RefCounted:
	var ok: bool = false
	var clean: bool = false
	var fan_used: bool = false
	var max_gap: float = 0.0
	var loops: int = 0
	var keep: Array = []                 # [skin surface, cap surface or {}]
	var off: Array = []
	var keep_weight: PackedFloat32Array = PackedFloat32Array()   # per bind: total skin weight
	var off_weight: PackedFloat32Array = PackedFloat32Array()
	var cap_centre: Vector3 = Vector3.ZERO    # posed, of the largest outline
	var cap_radius: float = 0.0
	var cap_bind: int = -1                    # main bind of that outline
	var cap_rim: PackedVector3Array = PackedVector3Array()      # ... and its rest positions, round the skin
	var usec: Dictionary = {}
	var stray: int = -1                  # a segment that would leave or stay wrongly (the cut is refused), -1 = none
	var keep_source: Source = null       # what `read` of the built kept half gives, made here so no mesh is read back
	var keep_map: SegmentMap = null      # ... and its SegmentMap (when Cut.map was given)
	var retries: int = 0                 # how often the plane was turned before it cut (see `slice_squaring`)


## Meshes read back from the GPU side so far (surface_get_arrays): none may happen at a blow (tests read it).
static var readbacks: int = 0

# what is read is kept on the mesh itself, so that it goes when the mesh goes (a cut mesh is one body's)
const REST_META: StringName = &"exact_rest"
const SOURCE_META: StringName = &"exact_source"


## A copy of `mesh` whose CUSTOM0 carries the rest position of every vertex, cached per source mesh. A mesh that has it
## already (one made by `slice`) is returned as it is.
static func with_rest(mesh: Mesh) -> ArrayMesh:
	var own: ArrayMesh = mesh as ArrayMesh
	if own != null and _has_rest(own):
		return own
	if mesh.has_meta(REST_META):
		return mesh.get_meta(REST_META)
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in range(mesh.get_surface_count()):
		readbacks += 1
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var rest: PackedFloat32Array = PackedFloat32Array()
		rest.resize(verts.size() * 3)
		for v: int in range(verts.size()):
			rest[v * 3] = verts[v].x
			rest[v * 3 + 1] = verts[v].y
			rest[v * 3 + 2] = verts[v].z
		arrays[Mesh.ARRAY_CUSTOM0] = rest
		if s == 0:
			arrays[Mesh.ARRAY_COLOR] = _mark_gear(arrays, rest, body_name(mesh))
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _flags(verts.size(), bones.size()))
		out.surface_set_material(s, mesh.surface_get_material(s))
	mesh.set_meta(REST_META, out)
	return out


## The forged body a mesh is of: the file it was read from ("" when made in code).
static func body_name(mesh: Mesh) -> StringName:
	return StringName(mesh.resource_path.get_slice("::", 0).get_file().get_basename())


## The vertex colours of a mesh with the alpha of every gear vertex at GEAR_ALPHA: the pieces ExactCuts.gear_tris lists for
## `body` and the tiny ones; on a body it does not list, the pieces the slicer holds rigid.
static func _mark_gear(arrays: Array, rest: PackedFloat32Array, body: StringName) -> PackedColorArray:
	var src: Source = Source.new()
	src.verts = arrays[Mesh.ARRAY_VERTEX]
	var out: PackedColorArray = PackedColorArray()
	if arrays[Mesh.ARRAY_COLOR] != null:
		out = arrays[Mesh.ARRAY_COLOR]
	if out.size() != src.verts.size():
		out.resize(src.verts.size())
		out.fill(Color.WHITE)
	if arrays[Mesh.ARRAY_TEX_UV2] == null or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_INDEX] == null:
		return out
	src.uv2 = arrays[Mesh.ARRAY_TEX_UV2]
	src.bones = arrays[Mesh.ARRAY_BONES]
	src.weights = arrays[Mesh.ARRAY_WEIGHTS]
	src.indices = arrays[Mesh.ARRAY_INDEX]
	src.rest = rest
	src.stride = floori(float(src.bones.size()) / float(maxi(src.verts.size(), 1)))
	_classify(src)
	var gear: PackedByteArray = gear_components(src, body)
	for t: int in range(src.tri_seg.size()):
		var is_gear: bool = gear[src.tri_comp[t]] == 1
		for j: int in range(3):
			var v: int = src.indices[t * 3 + j]
			out[v].a = GEAR_ALPHA if is_gear else 1.0
	return out


## Per component of `src`: 1 when it takes no flesh wound.
static func gear_components(src: Source, body: StringName) -> PackedByteArray:
	var tuning: ExactCuts = ExactCuts.tuning()
	var n: int = src.comp_kind.size()
	var count: PackedInt32Array = PackedInt32Array()
	count.resize(n)
	var lo: PackedVector3Array = PackedVector3Array()
	var hi: PackedVector3Array = PackedVector3Array()
	lo.resize(n)
	hi.resize(n)
	var off_hand: PackedByteArray = PackedByteArray()      # 1: some of the piece is not on a hand
	off_hand.resize(n)
	lo.fill(Vector3(INF, INF, INF))
	hi.fill(Vector3(-INF, -INF, -INF))
	for t: int in range(src.tri_seg.size()):
		var c: int = src.tri_comp[t]
		count[c] += 1
		if src.tri_seg[t] != DismemberRules.HAND_L and src.tri_seg[t] != DismemberRules.HAND_R:
			off_hand[c] = 1
		for j: int in range(3):
			var p: Vector3 = src.verts[src.indices[t * 3 + j]]
			lo[c] = lo[c].min(p)
			hi[c] = hi[c].max(p)
	var listed: bool = tuning.gear_tris.has(body)
	var counts: PackedInt32Array = tuning.gear_tris.get(body, PackedInt32Array())
	var out: PackedByteArray = PackedByteArray()
	out.resize(n)
	for c: int in range(n):
		if src.comp_kind[c] == KIND_BODY:
			continue
		# a listed count does not take a small piece that lies wholly on a hand: the forged fingers are flesh, and one count
		# of theirs (28) is also the brigand's band
		var finger: bool = off_hand[c] == 0 and (hi[c] - lo[c]).length() < FINGER_M
		var gear: bool = counts.has(count[c]) and not finger if listed else src.comp_kind[c] == KIND_RIGID
		out[c] = 1 if gear or (hi[c] - lo[c]).length() < tuning.gear_tiny_m else 0
	return out


static func _has_rest(mesh: ArrayMesh) -> bool:
	return mesh.get_surface_count() > 0 and (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0


static func _flags(vertex_count: int, bone_count: int) -> int:
	var flags: int = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if vertex_count > 0 and floori(float(bone_count) / float(vertex_count)) == 8:
		flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	return flags


## An ArrayMesh of the surfaces of one half of a Result (surface 0 the skin, surface 1 the cut faces).
static func build(surfaces: Array, skin_material: Material, cut_material: Material) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for i: int in range(surfaces.size()):
		var s: Dictionary = surfaces[i]
		if s.is_empty():
			continue
		var idx: PackedInt32Array = s["i"]
		if idx.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		var verts: PackedVector3Array = s["v"]
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = s["n"]
		for pair: Array in [["t", Mesh.ARRAY_TANGENT], ["c", Mesh.ARRAY_COLOR], ["uv", Mesh.ARRAY_TEX_UV], ["uv2", Mesh.ARRAY_TEX_UV2],
				["b", Mesh.ARRAY_BONES], ["w", Mesh.ARRAY_WEIGHTS], ["r", Mesh.ARRAY_CUSTOM0]]:
			var name: String = pair[0]
			var slot: int = pair[1]
			var data: Variant = s[name]
			if data != null and len(data) > 0:
				arrays[slot] = data
		arrays[Mesh.ARRAY_INDEX] = idx
		if i > 0:                                             # a cut face, marked for overlays (shaders/pale_detail)
			var mark: PackedColorArray = PackedColorArray()
			mark.resize(verts.size())
			mark.fill(Color(1.0, 1.0, 1.0, CAP_MARK_A))
			arrays[Mesh.ARRAY_COLOR] = mark
		var bones: PackedInt32Array = s["b"]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _flags(verts.size(), bones.size()))
		out.surface_set_material(out.get_surface_count() - 1, skin_material if i == 0 else cut_material)
	return out


## Reads a mesh made by `with_rest` or `build` (cached per mesh).
static func read(mesh: ArrayMesh) -> Source:
	if mesh.has_meta(SOURCE_META):
		return mesh.get_meta(SOURCE_META)
	var src: Source = Source.new()
	readbacks += 1
	var a: Array = mesh.surface_get_arrays(0)
	src.verts = a[Mesh.ARRAY_VERTEX]
	src.normals = a[Mesh.ARRAY_NORMAL]
	if a[Mesh.ARRAY_TANGENT] != null:
		src.tangents = a[Mesh.ARRAY_TANGENT]
	if a[Mesh.ARRAY_COLOR] != null:
		src.colors = a[Mesh.ARRAY_COLOR]
	if a[Mesh.ARRAY_TEX_UV] != null:
		src.uv = a[Mesh.ARRAY_TEX_UV]
	src.uv2 = a[Mesh.ARRAY_TEX_UV2]
	src.bones = a[Mesh.ARRAY_BONES]
	src.weights = a[Mesh.ARRAY_WEIGHTS]
	src.rest = a[Mesh.ARRAY_CUSTOM0]
	src.indices = a[Mesh.ARRAY_INDEX]
	src.stride = floori(float(src.bones.size()) / float(maxi(src.verts.size(), 1)))
	if mesh.get_surface_count() > 1:
		readbacks += 1
		var c: Array = mesh.surface_get_arrays(1)
		src.caps = {"v": c[Mesh.ARRAY_VERTEX], "n": c[Mesh.ARRAY_NORMAL], "t": PackedFloat32Array(), "c": PackedColorArray(),
				"uv": c[Mesh.ARRAY_TEX_UV], "uv2": c[Mesh.ARRAY_TEX_UV2], "b": c[Mesh.ARRAY_BONES], "w": c[Mesh.ARRAY_WEIGHTS],
				"r": c[Mesh.ARRAY_CUSTOM0], "i": c[Mesh.ARRAY_INDEX]}
	_classify(src)
	mesh.set_meta(SOURCE_META, src)
	return src


## Gives a mesh made by `build` what `read` would read from it (Result.keep_source).
static func remember(mesh: ArrayMesh, src: Source) -> void:
	mesh.set_meta(SOURCE_META, src)


## The Source of one half of a Result, from its arrays.
static func _source_of(skin_surface: Dictionary, cap_surface: Dictionary) -> Source:
	var src: Source = Source.new()
	src.verts = skin_surface["v"]
	src.normals = skin_surface["n"]
	src.tangents = skin_surface["t"]
	src.colors = skin_surface["c"]
	src.uv = skin_surface["uv"]
	src.uv2 = skin_surface["uv2"]
	src.bones = skin_surface["b"]
	src.weights = skin_surface["w"]
	src.rest = skin_surface["r"]
	src.indices = skin_surface["i"]
	src.stride = floori(float(src.bones.size()) / float(maxi(src.verts.size(), 1)))
	var cap_index: PackedInt32Array = cap_surface["i"]
	if not cap_index.is_empty():
		src.caps = cap_surface.duplicate()
		src.caps["t"] = PackedFloat32Array()
		src.caps["c"] = PackedColorArray()
	_classify(src)
	return src


static func _classify(src: Source) -> void:
	var n: int = src.verts.size()
	src.weld.resize(n)
	var ids: Dictionary[Vector3i, int] = {}
	for v: int in range(n):
		# welded by the rest position: cuts of a cut mesh keep their seams
		var at: Vector3 = Vector3(src.rest[v * 3], src.rest[v * 3 + 1], src.rest[v * 3 + 2])
		var k: Vector3i = Vector3i((at * WELD_PER_M).round())
		if not ids.has(k):
			ids[k] = ids.size()
		src.weld[v] = ids[k]
	src.weld_count = ids.size()
	var tris: int = floori(float(src.indices.size()) / 3.0)
	src.tri_seg.resize(tris)
	src.tri_cap.resize(tris)
	src.tri_comp.resize(tris)
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(ids.size())
	for i: int in range(parent.size()):
		parent[i] = i
	for t: int in range(tris):
		var i0: int = src.indices[t * 3]
		var second: Vector2 = src.uv2[i0]
		src.tri_seg[t] = clampi(floori(second.x * 16.0), 0, 15)
		src.tri_cap[t] = clampi(floori((second.y - 1.0) * 16.0), 0, 15) if second.y > 0.95 else -1
		var root: int = _find(parent, src.weld[i0])
		for j: int in [1, 2]:
			parent[_find(parent, src.weld[src.indices[t * 3 + j]])] = root
	var comp_of_root: Dictionary[int, int] = {}
	var count: PackedInt32Array = PackedInt32Array()
	var caps: PackedInt32Array = PackedInt32Array()
	var lo: PackedVector3Array = PackedVector3Array()
	var hi: PackedVector3Array = PackedVector3Array()
	var head: PackedInt32Array = PackedInt32Array()
	var one_bone: PackedInt32Array = PackedInt32Array()     # corners wholly on one bone
	for t: int in range(tris):
		var root: int = _find(parent, src.weld[src.indices[t * 3]])
		if not comp_of_root.has(root):
			comp_of_root[root] = count.size()
			count.append(0)
			caps.append(0)
			head.append(0)
			one_bone.append(0)
			lo.append(Vector3(INF, INF, INF))
			hi.append(Vector3(-INF, -INF, -INF))
		var c: int = comp_of_root[root]
		src.tri_comp[t] = c
		count[c] += 1
		if src.tri_cap[t] >= 0:
			caps[c] += 1
		if src.tri_seg[t] == HEAD_SEGMENT:
			head[c] += 1
		for j: int in range(3):
			var p: Vector3 = src.verts[src.indices[t * 3 + j]]
			lo[c] = lo[c].min(p)
			hi[c] = hi[c].max(p)
			var corner: int = src.indices[t * 3 + j] * src.stride
			for k: int in range(src.stride):
				if src.weights[corner + k] > 0.98:
					one_bone[c] += 1
	var body: int = -1
	for c: int in range(count.size()):
		if body < 0 or (caps[c] > 0 and caps[body] == 0) or ((caps[c] > 0) == (caps[body] > 0) and count[c] > count[body]):
			body = c
	src.comp_kind.resize(count.size())
	for c: int in range(count.size()):
		var diag: float = (hi[c] - lo[c]).length()
		if c == body or caps[c] > 0:
			src.comp_kind[c] = KIND_BODY
		elif diag < RIGID_DIAG_M or head[c] * 2 > count[c] or one_bone[c] >= RIGID_ONE_BONE * count[c] * 3:
			src.comp_kind[c] = KIND_RIGID
		else:
			src.comp_kind[c] = KIND_CLOTH


static func _find(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


## CPU skinning of `src` in the pose `pose` (skeleton space).
static func skin(src: Source, pose: Array[Transform3D]) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(src.verts.size())
	var stride: int = src.stride
	for v: int in range(src.verts.size()):
		var p: Vector3 = Vector3.ZERO
		var at: Vector3 = src.verts[v]
		var base: int = v * stride
		var total: float = 0.0
		for j: int in range(stride):
			var w: float = src.weights[base + j]
			if w > 0.0:
				p += (pose[src.bones[base + j]] * at) * w
				total += w
		out[v] = p / total if total > 0.0 else at
	return out


# ------------------------------------------------------------------------------------------------ one half being made
class Half extends RefCounted:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var t: PackedFloat32Array = PackedFloat32Array()
	var c: PackedColorArray = PackedColorArray()
	var uv: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var b: PackedInt32Array = PackedInt32Array()
	var w: PackedFloat32Array = PackedFloat32Array()
	var r: PackedFloat32Array = PackedFloat32Array()
	var i: PackedInt32Array = PackedInt32Array()

	func data() -> Dictionary:
		return {"v": v, "n": n, "t": t, "c": c, "uv": uv, "uv2": uv2, "b": b, "w": w, "r": r, "i": i}


## The working state of one slice.
class Work extends RefCounted:
	var src: Source
	var cut: Cut
	var posed: PackedVector3Array
	var dist: PackedFloat32Array
	# new vertices on the plane, appended after the source's
	var nv: PackedVector3Array = PackedVector3Array()
	var nn: PackedVector3Array = PackedVector3Array()
	var nt: PackedFloat32Array = PackedFloat32Array()
	var nc: PackedColorArray = PackedColorArray()
	var nuv: PackedVector2Array = PackedVector2Array()
	var nuv2: PackedVector2Array = PackedVector2Array()
	var nb: PackedInt32Array = PackedInt32Array()
	var nw: PackedFloat32Array = PackedFloat32Array()
	var nr: PackedFloat32Array = PackedFloat32Array()
	var np: PackedVector3Array = PackedVector3Array()
	var made: Dictionary[int, int] = {}          # directed-free edge of vertex ids -> new vertex
	var halves: Array[Half] = []
	# the outline: nodes are welded edges, links are the cut lines of body triangles
	var node_of: Dictionary[int, int] = {}
	var node_vert: PackedInt32Array = PackedInt32Array()
	var links: Dictionary[int, Vector2i] = {}


## `slice`, and when a limb or neck cut is refused (its slanted outline runs out of the part that may be cut) or does not
## close cleanly, again with the plane moved a little along the bone, then turned half way and fully square across it.
## The first cut that is clean and where it was wanted is taken, else the best of them. `cut.plane` is left as used.
static func slice_squaring(src: Source, cut: Cut) -> Result:
	var result: Result = slice(src, cut)
	if cut.axis == Vector3.ZERO or _grade(result, cut) == 0.0:
		return result
	var wanted: Plane = cut.plane
	var best: Result = result
	var best_grade: float = _grade(result, cut)
	var best_plane: Plane = wanted
	var tries: int = 0
	for k: int in range(SHIFTS_M.size() + SQUARINGS.size()):
		if k < SHIFTS_M.size():
			cut.plane = Plane(wanted.normal, cut.centre + cut.axis * SHIFTS_M[k])
		else:
			cut.plane = Plane(wanted.normal.slerp(cut.axis, SQUARINGS[k - SHIFTS_M.size()]).normalized(), cut.centre)
		result = slice(src, cut)
		tries += 1
		var grade: float = _grade(result, cut)
		if grade < best_grade:
			best = result
			best_grade = grade
			best_plane = cut.plane
		if grade == 0.0:
			break
	cut.plane = best_plane
	best.retries = tries
	return best


## 0: clean and where it was wanted. Less is better; a refused cut is worst.
static func _grade(result: Result, cut: Cut) -> float:
	if not result.ok:
		return INF
	var off: float = maxf(result.cap_centre.distance_to(cut.centre) - CAP_NEAR_M, 0.0)
	return maxf(result.max_gap - CLEAN_GAP_M, 0.0) + off


static func slice(src: Source, cut: Cut) -> Result:
	var result: Result = Result.new()
	var t0: int = Time.get_ticks_usec()
	var work: Work = Work.new()
	work.src = src
	work.cut = cut
	work.posed = skin(src, cut.pose)
	var t1: int = Time.get_ticks_usec()
	var stray: int = _split(work)
	var t2: int = Time.get_ticks_usec()
	var loops: Array[PackedInt32Array] = _loops(work, result)
	var t3: int = Time.get_ticks_usec()
	var caps: Array[Half] = [Half.new(), Half.new()]
	_old_caps(work, caps)
	var best: float = INF
	for loop: PackedInt32Array in loops:
		var score: float = _cap(work, loop, caps, result, best)
		best = minf(best, score)
	var t4: int = Time.get_ticks_usec()
	result.keep = [work.halves[0].data(), caps[0].data()]
	result.off = [work.halves[1].data(), caps[1].data()]
	result.keep_weight = _bind_weight(work.halves[0], cut.pose.size(), src.stride)
	result.off_weight = _bind_weight(work.halves[1], cut.pose.size(), src.stride)
	result.ok = result.loops > 0 and result.max_gap <= MAX_GAP_M and not work.halves[0].i.is_empty() and not work.halves[1].i.is_empty()
	result.stray = stray
	result.ok = result.ok and stray < 0
	result.clean = result.ok and result.max_gap <= CLEAN_GAP_M
	var t5: int = Time.get_ticks_usec()
	if result.ok:
		var kept_skin: Dictionary = result.keep[0]
		var kept_cap: Dictionary = result.keep[1]
		result.keep_source = _source_of(kept_skin, kept_cap)
		if cut.map != null:
			var k: Source = result.keep_source
			result.keep_map = SegmentMap.of_arrays(k.verts, k.normals, k.uv2, k.bones, k.weights, cut.map)
	result.usec = {"skin": t1 - t0, "split": t2 - t1, "loops": t3 - t2, "caps": t4 - t3, "source": Time.get_ticks_usec() - t5,
			"total": Time.get_ticks_usec() - t0}
	return result


## Returns the stray segment (see `_stray`), -1 when the right parts leave.
static func _split(work: Work) -> int:
	var src: Source = work.src
	var cut: Cut = work.cut
	var n: int = src.verts.size()
	work.dist.resize(n)
	var dist: PackedFloat32Array = work.dist
	var normal: Vector3 = cut.plane.normal
	var offset: float = cut.plane.d
	for v: int in range(n):
		var d: float = normal.dot(work.posed[v]) - offset
		dist[v] = d if absf(d) > 0.00001 else 0.00001
	work.dist = dist
	for h: int in range(2):
		work.halves.append(Half.new())
	var indices: PackedInt32Array = src.indices
	var weld: PackedInt32Array = src.weld
	var tri_seg: PackedInt32Array = src.tri_seg
	var tri_comp: PackedInt32Array = src.tri_comp
	var tri_cap: PackedInt32Array = src.tri_cap
	var comp_kind: PackedInt32Array = src.comp_kind
	var tris: int = tri_seg.size()
	# what each triangle is: 0 whole, 1 crossed by the plane, 2 a buried joint cap, 3 gear, 4 hidden
	var kind: PackedByteArray = PackedByteArray()
	kind.resize(tris)
	var signs: PackedByteArray = PackedByteArray()
	signs.resize(tris)
	var vote: PackedInt32Array = PackedInt32Array()
	vote.resize(comp_kind.size())
	for t: int in range(tris):
		var i0: int = indices[t * 3]
		var i1: int = indices[t * 3 + 1]
		var i2: int = indices[t * 3 + 2]
		var bits: int = (1 if dist[i0] > 0.0 else 0) | (2 if dist[i1] > 0.0 else 0) | (4 if dist[i2] > 0.0 else 0)
		signs[t] = bits
		var seg: int = tri_seg[t]
		if comp_kind[tri_comp[t]] == KIND_RIGID:
			kind[t] = 3
		elif seg < SEGMENTS and ((cut.hidden_mask >> seg) & 1) == 1:
			kind[t] = 4
		elif tri_cap[t] >= 0 and ((cut.hidden_mask >> tri_cap[t]) & 1) == 0:
			kind[t] = 2
		elif bits != 0 and bits != 7:
			kind[t] = 1
	var split: PackedByteArray = _choose(work, kind)
	# flood the body's skin that is not cut: what hangs together goes together
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(src.weld_count)
	for i: int in range(parent.size()):
		parent[i] = i
	for t: int in range(tris):
		if comp_kind[tri_comp[t]] != KIND_BODY or kind[t] == 2 or kind[t] == 3:
			continue
		var i0: int = indices[t * 3]
		var i1: int = indices[t * 3 + 1]
		var i2: int = indices[t * 3 + 2]
		if split[t] == 0:
			var a: int = _find(parent, weld[i0])
			parent[_find(parent, weld[i1])] = a
			parent[_find(parent, weld[i2])] = a
		else:
			var bits: int = signs[t]
			# the two corners on the same side of the plane hang together
			if bits == 1 or bits == 6:
				parent[_find(parent, weld[i1])] = _find(parent, weld[i2])
			elif bits == 2 or bits == 5:
				parent[_find(parent, weld[i0])] = _find(parent, weld[i2])
			else:
				parent[_find(parent, weld[i0])] = _find(parent, weld[i1])
	var group: Dictionary[int, int] = {}          # group root -> 1: on the keep side of the cut, 2: on the piece's, 3: both (a leak)
	for t: int in range(tris):
		if split[t] == 1:
			for j: int in range(3):
				var v: int = indices[t * 3 + j]
				var root: int = _find(parent, weld[v])
				group[root] = group.get(root, 0) | (2 if dist[v] > 0.0 else 1)
	for t: int in range(tris):
		if kind[t] == 3:
			var seg: int = tri_seg[t]
			for j: int in range(3):
				var v: int = indices[t * 3 + j]
				var off: bool = dist[v] > 0.0 if _is_split(work, seg, t) else (seg < SEGMENTS and cut.side[seg] == 1)
				vote[tri_comp[t]] += 1 if off else -1
	var keep: PackedInt32Array = PackedInt32Array()
	var away: PackedInt32Array = PackedInt32Array()
	# per segment, of its flesh and cloth: the area that stays, that leaves, that lies beyond the plane, and of that what leaves
	var area: PackedFloat32Array = PackedFloat32Array()
	area.resize(16 * 4)
	for t: int in range(tris):
		var i0: int = indices[t * 3]
		var i1: int = indices[t * 3 + 1]
		var i2: int = indices[t * 3 + 2]
		var seg: int = tri_seg[t]
		var comp: int = tri_comp[t]
		var is_body: bool = comp_kind[comp] == KIND_BODY
		var cut_here: bool = split[t] == 1 if is_body else (kind[t] < 2 and _is_split(work, seg, t))
		if not cut_here or signs[t] == 0 or signs[t] == 7:
			var side: int = 0
			if kind[t] == 3:
				side = 1 if vote[comp] > 0 else 0
			else:
				var flooded: int = group.get(_find(parent, weld[i0]), 0) if is_body and kind[t] != 2 else 0
				if flooded == 1 or flooded == 2:
					side = flooded - 1
				elif _is_split(work, seg, t):
					side = 1 if dist[i0] + dist[i1] + dist[i2] > 0.0 else 0
				elif seg < SEGMENTS:
					side = cut.side[seg]
			if cut.chain != 0 and kind[t] <= 1:
				_weigh(area, work, seg, i0, i1, i2, side == 1)
			if side == 1:
				away.append(i0)
				away.append(i1)
				away.append(i2)
			else:
				keep.append(i0)
				keep.append(i1)
				keep.append(i2)
			continue
		var s0: bool = dist[i0] > 0.0
		var s1: bool = dist[i1] > 0.0
		var s2: bool = dist[i2] > 0.0
		# rotate so that i0 is the lone one (the winding is kept)
		if s0 == s2:
			var q: int = i0
			i0 = i1
			i1 = i2
			i2 = q
		elif s0 == s1:
			var q2: int = i0
			i0 = i2
			i2 = i1
			i1 = q2
		var lone_off: bool = dist[i0] > 0.0
		var e1: int = _edge(work, i0, i1)
		var e2: int = _edge(work, i0, i2)
		var one: PackedInt32Array = PackedInt32Array([i0, e1, e2])
		var two: PackedInt32Array = PackedInt32Array([e1, i1, i2, e1, i2, e2])
		away.append_array(one if lone_off else two)
		keep.append_array(two if lone_off else one)
		if cut.chain != 0 and kind[t] <= 1:
			_weigh(area, work, seg, i0, e1, e2, lone_off)
			_weigh(area, work, seg, e1, i1, i2, not lone_off)
			_weigh(area, work, seg, e1, i2, e2, not lone_off)
		if is_body:
			var a: int = _node(work, i0, i1, e1)
			var b: int = _node(work, i0, i2, e2)
			if a != b:
				work.links[mini(a, b) * 1000000 + maxi(a, b)] = Vector2i(a, b)
	_compact(work, work.halves[0], keep)
	_compact(work, work.halves[1], away)
	return _stray(cut, area)


static func _weigh(area: PackedFloat32Array, work: Work, seg: int, a: int, b: int, c: int, leaves: bool) -> void:
	var n: int = work.src.verts.size()
	var pa: Vector3 = work.posed[a] if a < n else work.np[a - n]
	var pb: Vector3 = work.posed[b] if b < n else work.np[b - n]
	var pc: Vector3 = work.posed[c] if c < n else work.np[c - n]
	var size: float = (pb - pa).cross(pc - pa).length() * 0.5
	area[seg * 4 + (1 if leaves else 0)] += size
	if work.cut.plane.distance_to((pa + pb + pc) / 3.0) > 0.0:
		area[seg * 4 + 2] += size
		if leaves:
			area[seg * 4 + 3] += size


## A limb or neck cut must take its own chain and nothing else: the first segment outside it that mostly leaves, one below the
## struck one that mostly stays, or the struck one when most of what lies past the plane stays. -1 = none.
static func _stray(cut: Cut, area: PackedFloat32Array) -> int:
	if cut.chain == 0:
		return -1
	for s: int in range(SEGMENTS):
		if ((cut.gone >> s) & 1) == 1:
			continue
		var stays: float = area[s * 4]
		var leaves: float = area[s * 4 + 1]
		if stays + leaves <= 0.0:
			continue
		if ((cut.chain >> s) & 1) == 0:
			if leaves > stays:
				return s
		elif s != cut.struck:
			if stays > leaves:
				return s
		elif area[s * 4 + 3] <= area[s * 4 + 2] * 0.5:
			return s
	return -1


## Which crossed triangles of the body are really cut: the whole connected lines of crossing that run through the struck
## segment (the torso) near the wanted place. A bent forearm that the same plane crosses elsewhere stays whole.
static func _choose(work: Work, kind: PackedByteArray) -> PackedByteArray:
	var src: Source = work.src
	var cut: Cut = work.cut
	var tris: int = src.tri_seg.size()
	var out: PackedByteArray = PackedByteArray()
	out.resize(tris)
	var line: PackedInt32Array = PackedInt32Array()
	line.resize(tris)
	for t: int in range(tris):
		line[t] = t
	var by_edge: Dictionary[int, int] = {}
	for t: int in range(tris):
		if kind[t] != 1 or src.comp_kind[src.tri_comp[t]] != KIND_BODY:
			continue
		var seg: int = src.tri_seg[t]
		if seg >= SEGMENTS or cut.region[seg] == 0 or (cut.chain != 0 and not _is_split(work, seg, t)):
			continue
		for pair: Vector2i in [Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 0)]:
			var a: int = src.indices[t * 3 + pair.x]
			var b: int = src.indices[t * 3 + pair.y]
			if (work.dist[a] > 0.0) == (work.dist[b] > 0.0):
				continue
			var key: int = mini(src.weld[a], src.weld[b]) * 1000000 + maxi(src.weld[a], src.weld[b])
			if by_edge.has(key):
				line[_find(line, t)] = _find(line, by_edge[key])
			else:
				by_edge[key] = t
	var near: Dictionary[int, float] = {}       # line -> squared distance of its nearest core triangle from the centre
	for t: int in range(tris):
		if kind[t] != 1 or src.comp_kind[src.tri_comp[t]] != KIND_BODY:
			continue
		var seg: int = src.tri_seg[t]
		if seg >= SEGMENTS or cut.split[seg] == 0:
			continue
		var root: int = _find(line, t)
		var d: float = work.posed[src.indices[t * 3]].distance_squared_to(cut.centre)
		var had: float = near.get(root, INF)
		near[root] = minf(had, d)
	var nearest: float = INF
	for root: int in near:
		var d: float = near[root]
		nearest = minf(nearest, d)
	var limit: float = maxf(cut.reach_m * cut.reach_m, nearest)
	for t: int in range(tris):
		if kind[t] == 1 and src.comp_kind[src.tri_comp[t]] == KIND_BODY:
			var root: int = _find(line, t)
			if near.has(root) and near[root] <= limit:
				out[t] = 1
	return out


## Copies the vertices a half uses into its own arrays and renumbers its triangles.
static func _compact(work: Work, half: Half, triangles: PackedInt32Array) -> void:
	var src: Source = work.src
	var base: int = src.verts.size()
	var map: PackedInt32Array = PackedInt32Array()
	map.resize(base + work.nv.size())
	map.fill(-1)
	var used: PackedInt32Array = PackedInt32Array()
	var idx: PackedInt32Array = PackedInt32Array()
	idx.resize(triangles.size())
	for i: int in range(triangles.size()):
		var v: int = triangles[i]
		var to: int = map[v]
		if to < 0:
			to = used.size()
			map[v] = to
			used.append(v)
		idx[i] = to
	half.i = idx
	var count: int = used.size()
	var stride: int = src.stride
	var vv: PackedVector3Array = PackedVector3Array()
	vv.resize(count)
	var nn: PackedVector3Array = PackedVector3Array()
	nn.resize(count)
	var second: PackedVector2Array = PackedVector2Array()
	second.resize(count)
	var bb: PackedInt32Array = PackedInt32Array()
	bb.resize(count * stride)
	var ww: PackedFloat32Array = PackedFloat32Array()
	ww.resize(count * stride)
	var rr: PackedFloat32Array = PackedFloat32Array()
	rr.resize(count * 3)
	for i: int in range(count):
		var v: int = used[i]
		var from: int = v
		if v < base:
			vv[i] = src.verts[v]
			nn[i] = src.normals[v]
			second[i] = src.uv2[v]
			for j: int in range(stride):
				bb[i * stride + j] = src.bones[from * stride + j]
				ww[i * stride + j] = src.weights[from * stride + j]
			rr[i * 3] = src.rest[from * 3]
			rr[i * 3 + 1] = src.rest[from * 3 + 1]
			rr[i * 3 + 2] = src.rest[from * 3 + 2]
		else:
			from = v - base
			vv[i] = work.nv[from]
			nn[i] = work.nn[from]
			second[i] = work.nuv2[from]
			for j: int in range(stride):
				bb[i * stride + j] = work.nb[from * stride + j]
				ww[i * stride + j] = work.nw[from * stride + j]
			rr[i * 3] = work.nr[from * 3]
			rr[i * 3 + 1] = work.nr[from * 3 + 1]
			rr[i * 3 + 2] = work.nr[from * 3 + 2]
	half.v = vv
	half.n = nn
	half.uv2 = second
	half.b = bb
	half.w = ww
	half.r = rr
	if not src.tangents.is_empty():
		var tt: PackedFloat32Array = PackedFloat32Array()
		tt.resize(count * 4)
		for i: int in range(count):
			var v: int = used[i]
			for j: int in range(4):
				tt[i * 4 + j] = src.tangents[v * 4 + j] if v < base else work.nt[(v - base) * 4 + j]
		half.t = tt
	if not src.uv.is_empty():
		var uvs: PackedVector2Array = PackedVector2Array()
		uvs.resize(count)
		for i: int in range(count):
			var v: int = used[i]
			uvs[i] = src.uv[v] if v < base else work.nuv[v - base]
		half.uv = uvs
	if not src.colors.is_empty():
		var colors: PackedColorArray = PackedColorArray()
		colors.resize(count)
		for i: int in range(count):
			var v: int = used[i]
			colors[i] = src.colors[v] if v < base else work.nc[v - base]
		half.c = colors


static func _is_split(work: Work, seg: int, t: int) -> bool:
	if seg >= SEGMENTS:
		return false
	if work.cut.split[seg] == 1:
		return true
	var radius: float = work.cut.near_m[seg]
	if radius <= 0.0:
		return false
	var at: Vector3 = work.cut.near[seg]
	for j: int in range(3):
		if work.posed[work.src.indices[t * 3 + j]].distance_squared_to(at) < radius * radius:
			return true
	return false


static func _node(work: Work, a: int, b: int, vert: int) -> int:
	var wa: int = work.src.weld[a]
	var wb: int = work.src.weld[b]
	var key: int = mini(wa, wb) * 1000000 + maxi(wa, wb)
	if not work.node_of.has(key):
		work.node_of[key] = work.node_vert.size()
		work.node_vert.append(vert)
	return work.node_of[key]


## The new vertex where edge (a, b) meets the plane. Ids from the source's size up.
static func _edge(work: Work, a: int, b: int) -> int:
	var src: Source = work.src
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	var key: int = lo * 1000000 + hi
	if work.made.has(key):
		return work.made[key]
	var k: float = work.dist[lo] / (work.dist[lo] - work.dist[hi])
	var id: int = src.verts.size() + work.nv.size()
	work.made[key] = id
	var posed: Vector3 = work.posed[lo].lerp(work.posed[hi], k)
	work.np.append(posed)
	work.nn.append(src.normals[lo].lerp(src.normals[hi], k).normalized())
	if not src.tangents.is_empty():
		var near_v: int = lo if k < 0.5 else hi
		for j: int in range(4):
			work.nt.append(src.tangents[near_v * 4 + j])
	if not src.colors.is_empty():
		work.nc.append(src.colors[lo].lerp(src.colors[hi], k))
	if not src.uv.is_empty():
		work.nuv.append(src.uv[lo].lerp(src.uv[hi], k))
	# segment from one end (never lerped: it is an id), wear blended when neither end is a joint cap
	var second: Vector2 = src.uv2[lo]
	if second.y <= 0.95 and src.uv2[hi].y <= 0.95:
		second.y = lerpf(second.y, src.uv2[hi].y, k)
	work.nuv2.append(second)
	for j: int in range(3):
		work.nr.append(lerpf(src.rest[lo * 3 + j], src.rest[hi * 3 + j], k))
	var mix: Array = _mix_weights(src.bones, src.weights, lo * src.stride, src.bones, src.weights, hi * src.stride, k, src.stride)
	var bones: PackedInt32Array = mix[0]
	var weights: PackedFloat32Array = mix[1]
	work.nb.append_array(bones)
	work.nw.append_array(weights)
	# the mesh position that skins exactly onto the plane with these weights
	work.nv.append(_blend(work.cut.pose, bones, weights).affine_inverse() * posed)
	return id


## Weights (1 - k) of the first list and k of the second, merged by bind, the strongest `stride` kept, renormalised.
static func _mix_weights(ba: PackedInt32Array, wa: PackedFloat32Array, at_a: int, bb: PackedInt32Array, wb: PackedFloat32Array,
		at_b: int, k: float, stride: int) -> Array:
	var ids: PackedInt32Array = PackedInt32Array()
	var ws: PackedFloat32Array = PackedFloat32Array()
	for j: int in range(stride * 2):
		var first: bool = j < stride
		var i: int = at_a + j if first else at_b + j - stride
		var w: float = (wa[i] * (1.0 - k)) if first else (wb[i] * k)
		if w <= 0.0:
			continue
		var bind: int = ba[i] if first else bb[i]
		var found: int = ids.find(bind)
		if found >= 0:
			ws[found] += w
		else:
			ids.append(bind)
			ws.append(w)
	var out_b: PackedInt32Array = PackedInt32Array()
	var out_w: PackedFloat32Array = PackedFloat32Array()
	out_b.resize(stride)
	out_w.resize(stride)
	var total: float = 0.0
	for j: int in range(mini(stride, ids.size())):
		var best: int = 0
		for i: int in range(1, ids.size()):
			if ws[i] > ws[best]:
				best = i
		out_b[j] = ids[best]
		out_w[j] = ws[best]
		total += ws[best]
		ws[best] = -1.0
	if total > 0.0:
		for j: int in range(stride):
			out_w[j] /= total
	return [out_b, out_w]


static func _blend(pose: Array[Transform3D], bones: PackedInt32Array, weights: PackedFloat32Array) -> Transform3D:
	var x: Vector3 = Vector3.ZERO
	var y: Vector3 = Vector3.ZERO
	var z: Vector3 = Vector3.ZERO
	var o: Vector3 = Vector3.ZERO
	var total: float = 0.0
	for j: int in range(bones.size()):
		var w: float = weights[j]
		if w <= 0.0:
			continue
		var m: Transform3D = pose[bones[j]]
		x += m.basis.x * w
		y += m.basis.y * w
		z += m.basis.z * w
		o += m.origin * w
		total += w
	if total <= 0.0:
		return Transform3D.IDENTITY
	var inv: float = 1.0 / total
	return Transform3D(Basis(x * inv, y * inv, z * inv), o * inv)


static func _bind_weight(half: Half, binds: int, _stride: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(binds)
	for i: int in range(half.b.size()):
		if half.w[i] > 0.0:
			out[half.b[i]] += half.w[i]
	return out


# ------------------------------------------------------------------------------------------------ outlines
static func _node_pos(work: Work, node: int) -> Vector3:
	return work.np[work.node_vert[node] - work.src.verts.size()]


## The closed outlines of the cut: open ends are joined to their nearest partner (the widest such gap is noted), then
## the graph is walked into simple loops (a self-touching outline comes apart into several).
static func _loops(work: Work, result: Result) -> Array[PackedInt32Array]:
	var adj: Array[PackedInt32Array] = []
	for i: int in range(work.node_vert.size()):
		adj.append(PackedInt32Array())
	for link: Vector2i in work.links.values():
		adj[link.x].append(link.y)
		adj[link.y].append(link.x)
	var odd: PackedInt32Array = PackedInt32Array()
	for i: int in range(adj.size()):
		if adj[i].size() % 2 == 1:
			odd.append(i)
	var pairs: Array[Vector3] = []          # (distance, a, b) by index into odd
	for a: int in range(odd.size()):
		for b: int in range(a + 1, odd.size()):
			pairs.append(Vector3(_node_pos(work, odd[a]).distance_to(_node_pos(work, odd[b])), a, b))
	pairs.sort()
	var used: Dictionary[int, bool] = {}
	for p: Vector3 in pairs:
		var a: int = int(p.y)
		var b: int = int(p.z)
		if used.has(a) or used.has(b):
			continue
		used[a] = true
		used[b] = true
		result.max_gap = maxf(result.max_gap, p.x)
		adj[odd[a]].append(odd[b])
		adj[odd[b]].append(odd[a])
	var loops: Array[PackedInt32Array] = []
	for start: int in range(adj.size()):
		while not adj[start].is_empty():
			var path: PackedInt32Array = PackedInt32Array([start])
			var on_path: Dictionary[int, int] = {start: 0}
			var cur: int = start
			while not adj[cur].is_empty():
				var next: int = adj[cur][adj[cur].size() - 1]
				adj[cur].remove_at(adj[cur].size() - 1)
				adj[next].remove_at(adj[next].find(cur))
				if on_path.has(next):
					var from: int = on_path[next]
					var loop: PackedInt32Array = path.slice(from)
					if loop.size() >= 3:
						loops.append(loop)
					for k: int in range(from + 1, path.size()):
						on_path.erase(path[k])
					path.resize(from + 1)
				else:
					on_path[next] = path.size()
					path.append(next)
				cur = next
	return loops


# ------------------------------------------------------------------------------------------------ cut faces
## Triangulates one outline on both halves. Returns the distance of the loop from the wanted centre when it is the
## closest yet (it then gives the result its centre), else INF.
static func _cap(work: Work, loop: PackedInt32Array, caps: Array[Half], result: Result, best: float) -> float:
	var src: Source = work.src
	var cut: Cut = work.cut
	var normal: Vector3 = cut.plane.normal
	var x_axis: Vector3 = normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var y_axis: Vector3 = normal.cross(x_axis)
	var count: int = loop.size()
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(count)
	var origin: Vector3 = _node_pos(work, loop[0])
	for i: int in range(count):
		var p: Vector3 = _node_pos(work, loop[i]) - origin
		pts[i] = Vector2(p.dot(x_axis), p.dot(y_axis))
	var area: float = 0.0
	var centre: Vector2 = Vector2.ZERO
	for i: int in range(count):
		var cross: float = pts[i].cross(pts[(i + 1) % count])
		area += cross
		centre += (pts[i] + pts[(i + 1) % count]) * cross
	if absf(area) < 0.000002:
		return INF                       # a sliver (two faces of one sheet): nothing to fill
	centre /= 3.0 * area
	result.loops += 1
	var radius: float = 0.0
	for i: int in range(count):
		radius += pts[i].distance_to(centre)
	radius /= float(count)
	var star: bool = true
	for i: int in range(count):
		if (pts[i] - centre).cross(pts[(i + 1) % count] - centre) * area < -0.0000001:
			star = false
			break
	# cap points: 2D position and the outline vertices it is blended from
	var at: PackedVector2Array = pts.duplicate()
	var from: Array[PackedInt32Array] = []
	for i: int in range(count):
		from.append(PackedInt32Array([i]))
	var tri: PackedInt32Array = PackedInt32Array()
	var all: PackedInt32Array = PackedInt32Array()
	all.resize(count)
	for i: int in range(count):
		all[i] = i
	var ears: PackedInt32Array = PackedInt32Array()
	if not star:
		ears = Geometry2D.triangulate_polygon(pts)
	if ears.is_empty():
		# rings toward the centre, then a fan (the fallback for an outline that cannot be ear-clipped)
		if not star:
			result.fan_used = true
		var ring: int = 0
		for scale: float in CAP_RINGS:
			var base: int = at.size()
			for i: int in range(count):
				at.append(centre.lerp(pts[i], scale))
				from.append(PackedInt32Array([i]))
			for i: int in range(count):
				var j: int = (i + 1) % count
				tri.append_array([ring + i, ring + j, base + j, ring + i, base + j, base + i])
			ring = base
		var mid: int = at.size()
		at.append(centre)
		from.append(all)
		for i: int in range(count):
			tri.append_array([ring + i, ring + (i + 1) % count, mid])
	else:
		for e: int in range(0, ears.size(), 3):
			var a: int = ears[e]
			var b: int = ears[e + 1]
			var c: int = ears[e + 2]
			var mid: int = at.size()
			at.append((pts[a] + pts[b] + pts[c]) / 3.0)
			from.append(PackedInt32Array([a, b, c]))
			tri.append_array([a, b, mid, b, c, mid, c, a, mid])
	# skinning of each cap point: outline points as their skin vertex, inner ones blended and pulled toward the average
	var stride: int = src.stride
	var total: int = at.size()
	var avg_b: PackedInt32Array = PackedInt32Array()
	var avg_w: PackedFloat32Array = PackedFloat32Array()
	var avg_r: Vector3 = Vector3.ZERO
	var rim_b: PackedInt32Array = PackedInt32Array()
	var rim_w: PackedFloat32Array = PackedFloat32Array()
	var rim_r: PackedVector3Array = PackedVector3Array()
	var sum: Dictionary[int, float] = {}
	for i: int in range(count):
		var e: int = work.node_vert[loop[i]] - src.verts.size()
		for j: int in range(stride):
			rim_b.append(work.nb[e * stride + j])
			rim_w.append(work.nw[e * stride + j])
			if work.nw[e * stride + j] > 0.0:
				sum[work.nb[e * stride + j]] = sum.get(work.nb[e * stride + j], 0.0) + work.nw[e * stride + j] / float(count)
		var r: Vector3 = Vector3(work.nr[e * 3], work.nr[e * 3 + 1], work.nr[e * 3 + 2])
		rim_r.append(r)
		avg_r += r / float(count)
	var keys: Array = sum.keys()
	keys.sort_custom(func(a: int, b: int) -> bool: return sum[a] > sum[b])
	var kept: float = 0.0
	for j: int in range(stride):
		var bind: int = keys[j] if j < keys.size() else 0
		avg_b.append(bind)
		avg_w.append(sum[bind] if j < keys.size() else 0.0)
		kept += avg_w[j]
	for j: int in range(stride):
		avg_w[j] /= maxf(kept, 0.0001)
	var bones: Array[PackedInt32Array] = []
	var weights: Array[PackedFloat32Array] = []
	var rest: PackedVector3Array = PackedVector3Array()
	var mesh_pos: PackedVector3Array = PackedVector3Array()
	var mesh_n: PackedVector3Array = PackedVector3Array()
	var edge: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(total):
		var parts: PackedInt32Array = from[i]
		var r: Vector3 = Vector3.ZERO
		var pos: Vector3
		var bb: PackedInt32Array
		var ww: PackedFloat32Array
		if i < count:
			bb = rim_b.slice(i * stride, (i + 1) * stride)
			ww = rim_w.slice(i * stride, (i + 1) * stride)
			r = rim_r[i]
			pos = work.nv[work.node_vert[loop[i]] - src.verts.size()]
		else:
			if parts.size() == 1:
				var k: float = 1.0 - clampf(centre.distance_to(at[i]) / maxf(centre.distance_to(pts[parts[0]]), 0.00001), 0.0, 1.0)
				var mix: Array = _mix_weights(rim_b, rim_w, parts[0] * stride, avg_b, avg_w, 0, k, stride)
				bb = mix[0]
				ww = mix[1]
				r = rim_r[parts[0]].lerp(avg_r, k)
			elif parts.size() == 3:
				var two: Array = _mix_weights(rim_b, rim_w, parts[0] * stride, rim_b, rim_w, parts[1] * stride, 0.5, stride)
				var two_b: PackedInt32Array = two[0]
				var two_w: PackedFloat32Array = two[1]
				var mix3: Array = _mix_weights(two_b, two_w, 0, rim_b, rim_w, parts[2] * stride, 0.333, stride)
				bb = mix3[0]
				ww = mix3[1]
				r = (rim_r[parts[0]] + rim_r[parts[1]] + rim_r[parts[2]]) / 3.0
			else:
				bb = avg_b
				ww = avg_w
				r = avg_r
		var matrix: Transform3D = _blend(cut.pose, bb, ww)
		if i >= count:
			var posed: Vector3 = origin + x_axis * at[i].x + y_axis * at[i].y
			pos = matrix.affine_inverse() * posed
		bones.append(bb)
		weights.append(ww)
		rest.append(r)
		mesh_pos.append(pos)
		mesh_n.append((matrix.basis.inverse() * normal).normalized())
		var near: float = INF
		if i >= count:
			for k: int in range(count):
				near = minf(near, at[i].distance_to(Geometry2D.get_closest_point_to_segment(at[i], pts[k], pts[(k + 1) % count])))
		else:
			near = 0.0
		edge.append(near)
	# the near half looks along the normal (toward the piece), the piece's face the other way
	for side: int in range(2):
		var half: Half = caps[side]
		var base: int = half.v.size()
		var face: float = 1.0 if side == 0 else -1.0
		for i: int in range(total):
			half.v.append(mesh_pos[i])
			half.n.append(mesh_n[i] * face)
			half.uv.append(at[i] - centre)
			half.uv2.append(Vector2(edge[i], radius))
			half.b.append_array(bones[i])
			half.w.append_array(weights[i])
			half.r.append_array([rest[i].x, rest[i].y, rest[i].z])
		for t: int in range(0, tri.size(), 3):
			var a: int = tri[t]
			var b: int = tri[t + 1]
			var c: int = tri[t + 2]
			# front faces are clockwise in Godot: (b - a) x (c - a) points away from the viewer
			var turn: float = (at[b] - at[a]).cross(at[c] - at[a]) * face
			if turn > 0.0:
				half.i.append_array([base + a, base + c, base + b])
			else:
				half.i.append_array([base + a, base + b, base + c])
	var world_centre: Vector3 = origin + x_axis * centre.x + y_axis * centre.y
	var score: float = world_centre.distance_to(cut.centre)
	if score < best:
		result.cap_centre = world_centre
		result.cap_radius = radius
		var top: int = 0
		for j: int in range(1, stride):
			if avg_w[j] > avg_w[top]:
				top = j
		result.cap_bind = avg_b[top]
		result.cap_rim = rim_r
		return score
	return INF


## Cut faces of earlier cuts stay with the side their centre is on (a face of a split segment), else with its segment.
static func _old_caps(work: Work, caps: Array[Half]) -> void:
	var c: Dictionary = work.src.caps
	if c.is_empty():
		return
	var idx: PackedInt32Array = c["i"]
	var verts: PackedVector3Array = c["v"]
	var bones: PackedInt32Array = c["b"]
	var weights: PackedFloat32Array = c["w"]
	var stride: int = work.src.stride
	# bind -> segment, from the skin
	var seg_of_bind: Dictionary[int, int] = {}
	for v: int in range(work.src.verts.size()):
		var bind: int = work.src.bones[v * stride]
		if work.src.weights[v * stride] > 0.6 and work.src.uv2[v].y <= 0.95:
			seg_of_bind[bind] = floori(work.src.uv2[v].x * 16.0)
	var side_of: PackedInt32Array = PackedInt32Array()
	var posed: PackedVector3Array = PackedVector3Array()
	for v: int in range(verts.size()):
		var bb: PackedInt32Array = bones.slice(v * stride, (v + 1) * stride)
		var ww: PackedFloat32Array = weights.slice(v * stride, (v + 1) * stride)
		posed.append(_blend(work.cut.pose, bb, ww) * verts[v])
		var top: int = 0
		for j: int in range(1, stride):
			if ww[j] > ww[top]:
				top = j
		var seg: int = seg_of_bind.get(bb[top], 0)
		var split: bool = work.cut.split[seg] == 1 or posed[v].distance_to(work.cut.near[seg]) < work.cut.near_m[seg]
		side_of.append((1 if work.cut.plane.distance_to(posed[v]) > 0.0 else 0) if split else work.cut.side[seg])
	var maps: Array[Dictionary] = [{}, {}]
	for t: int in range(0, idx.size(), 3):
		var side: int = 1 if side_of[idx[t]] + side_of[idx[t + 1]] + side_of[idx[t + 2]] >= 2 else 0
		var half: Half = caps[side]
		for j: int in range(3):
			var v: int = idx[t + j]
			if not maps[side].has(v):
				maps[side][v] = half.v.size()
				half.v.append(verts[v])
				var normals: PackedVector3Array = c["n"]
				var uvs: PackedVector2Array = c["uv"]
				var seconds: PackedVector2Array = c["uv2"]
				var rests: PackedFloat32Array = c["r"]
				half.n.append(normals[v])
				half.uv.append(uvs[v])
				half.uv2.append(seconds[v])
				half.b.append_array(bones.slice(v * stride, (v + 1) * stride))
				half.w.append_array(weights.slice(v * stride, (v + 1) * stride))
				half.r.append_array(rests.slice(v * 3, v * 3 + 3))
			var mapped: int = maps[side][v]
			half.i.append(mapped)
