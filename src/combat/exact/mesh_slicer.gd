class_name MeshSlicer
extends RefCounted
## Exact cut of a skinned, segmented body mesh by a plane given in the POSED skeleton space (trial "exact cuts").
## Pure static code on arrays, no nodes: `read` and `with_rest` run once per mesh and take mesh arrays on the main thread
## (their sums may run on a task, see ExactBody.Warm), `slice` may run on a WorkerThreadPool task. Both halves keep their skin weights; VERTEX stays in mesh space and CUSTOM0 carries the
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
const SPLIT_PIECE: int = -10000000
const RUN_MAX: int = 48              # triangles in one run of the index (see `Run`)
const BLOCK: int = 24                # most triangles in one block of `Blocks`
const BLOCK_SLACK_M: float = 0.001   # a block's posed box is taken this much wider (rounding)
const LOOSE_BIND: int = 1024         # past every bind of a skin


## Triangles that follow one another and share segment, loose piece and joint cap: what a cut does not cross is handled
## as a whole.
class Run extends RefCounted:
	var start: int = 0                                       # first triangle
	var count: int = 0
	var seg: int = 0
	var cap: int = -1
	var comp: int = 0
	var idx: PackedInt32Array = PackedInt32Array()           # its stretch of `indices`
	var verts: PackedInt32Array = PackedInt32Array()         # each vertex once
	var reps: PackedInt32Array = PackedInt32Array()          # per triangle: the weld id its patch (hanging together) goes by
	var patches: PackedInt32Array = PackedInt32Array()       # each of those once
	var bound: PackedInt32Array = PackedInt32Array()         # pairs (weld shared with another patch or run, its patch)
	var one_bone: int = 0                                    # corners wholly on one bone
	var lo: Vector3 = Vector3(INF, INF, INF)
	var hi: Vector3 = Vector3(-INF, -INF, -INF)


## The triangles of a mesh in blocks of at most BLOCK that lie together on one bone, each with the box of its vertices per
## bone, so that a blow skins and looks at only the blocks that can lie where it looks (see `Posed`). Made once per Source.
## (Grouped by place, not by their order in the mesh: a decimated mesh's triangles that follow one another lie far apart.)
class Blocks extends RefCounted:
	var tris: Array[PackedInt32Array] = []                   # per block: its triangles
	var verts: Array[PackedInt32Array] = []                  # per block: its vertices, each once
	var gear: Array[PackedInt32Array] = []                   # per block: its gear triangles
	var segments: PackedInt32Array = PackedInt32Array()      # per block: bit s: it has a triangle of segment s
	var ends: PackedInt32Array = PackedInt32Array()          # per block: its boxes end here
	var binds: PackedInt32Array = PackedInt32Array()         # per box: the bind that moves it, -1: none
	var boxes: Array[AABB] = []                              # per box: of the block's vertices that bind weighs on, in mesh space
	var rest: Array[AABB] = []                               # per block: of all its vertices at rest (CUSTOM0)

	## These blocks for the vertices moved from `was` to `now`.
	func moved(was: PackedVector3Array, now: PackedVector3Array) -> Blocks:
		var out: Blocks = Blocks.new()
		out.tris = tris
		out.verts = verts
		out.gear = gear
		out.segments = segments
		out.ends = ends
		out.binds = binds
		out.rest = rest
		out.boxes = boxes.duplicate()
		var from: int = 0
		for b: int in range(ends.size()):
			var far: float = 0.0
			for v: int in verts[b]:
				far = maxf(far, was[v].distance_squared_to(now[v]))
			if far > 0.0:
				for k: int in range(from, ends[b]):
					out.boxes[k] = boxes[k].grow(sqrt(far))
			from = ends[b]
		return out


## A mesh in one pose (skeleton space), skinned block by block as it is looked at. `verts` holds only what was asked for.
class Posed extends RefCounted:
	var src: Source
	var pose: Array[Transform3D] = []
	var verts: PackedVector3Array = PackedVector3Array()
	var blocks: Blocks
	var boxes: Array[AABB] = []                              # per block: holds it in this pose
	var _done: PackedByteArray = PackedByteArray()           # per block: skinned
	var _have: PackedByteArray = PackedByteArray()           # per vertex: skinned

	static func of(mesh: Source, in_pose: Array[Transform3D]) -> Posed:
		var out: Posed = Posed.new()
		out.src = mesh
		out.pose = in_pose
		out.verts.resize(mesh.verts.size())
		out.blocks = mesh.blocked()
		var count: int = out.blocks.ends.size()
		out.boxes.resize(count)
		out._done.resize(count)
		out._have.resize(mesh.verts.size())
		var from: int = 0
		for b: int in range(count):
			var to: int = out.blocks.ends[b]
			# (a skinned vertex is a weighted mean of its bones' places for it, so the union of their boxes holds it)
			var box: AABB = AABB()
			for k: int in range(from, to):
				var bind: int = out.blocks.binds[k]
				var moved: AABB = out.blocks.boxes[k] if bind < 0 else in_pose[bind] * out.blocks.boxes[k]
				box = moved if k == from else box.merge(moved)
			out.boxes[b] = box.grow(BLOCK_SLACK_M)
			from = to
		return out

	## Skins block `b`.
	func need(b: int) -> void:
		if _done[b] == 1:
			return
		_done[b] = 1
		var fresh: PackedInt32Array = PackedInt32Array()
		for v: int in blocks.verts[b]:
			if _have[v] == 0:
				_have[v] = 1
				fresh.append(v)
		MeshSlicer.skin_some(src, pose, fresh, verts)

	## The triangles of block `b`, skinned, onto `out`. A caller whose result depends on their order sorts `out` after.
	func take(b: int, out: PackedInt32Array) -> void:
		need(b)
		out.append_array(blocks.tris[b])

	func all() -> void:
		for b: int in range(boxes.size()):
			need(b)

	## The triangles, in their order, of every block that the ray from `from` along `dir` comes within `reach_m` of.
	func along(from: Vector3, dir: Vector3, reach_m: float) -> PackedInt32Array:
		var out: PackedInt32Array = PackedInt32Array()
		for b: int in range(boxes.size()):
			if boxes[b].grow(reach_m).intersects_ray(from, dir) != null:
				take(b, out)
		out.sort()
		return out

	## ... and of every block that the segment a..b meets.
	func across(a: Vector3, b: Vector3) -> PackedInt32Array:
		var out: PackedInt32Array = PackedInt32Array()
		for k: int in range(boxes.size()):
			if boxes[k].intersects_segment(a, b) != null:
				take(k, out)
		out.sort()
		return out

	## Whether block `b` comes within `reach_m` of `point`.
	func near(b: int, point: Vector3, reach_m: float) -> bool:
		return point.clamp(boxes[b].position, boxes[b].end).distance_squared_to(point) <= reach_m * reach_m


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
	var comp_count: PackedInt32Array = PackedInt32Array()    # per loose piece: triangles, cap triangles, head triangles ...
	var comp_caps: PackedInt32Array = PackedInt32Array()
	var comp_head: PackedInt32Array = PackedInt32Array()
	var comp_one: PackedInt32Array = PackedInt32Array()      # ... corners on one bone, and its box
	var comp_lo: PackedVector3Array = PackedVector3Array()
	var comp_hi: PackedVector3Array = PackedVector3Array()
	# welding by rest position, kept so that a cut half is classified from its parent: empty when the mesh was not welded so
	var keys: Dictionary[Vector3i, int] = {}                 # of the whole body, shared by its halves and never changed
	var added: Dictionary[Vector3i, int] = {}                # positions that cuts added, numbered after those
	var key_of_weld: PackedInt32Array = PackedInt32Array()
	var runs: Array[Run] = []                                # the index for `slice`, made by `index_runs`
	var same: PackedInt32Array = PackedInt32Array()          # 0 .. weld_count-1: a fresh union-find
	var bind_seg: Dictionary[int, int] = {}                  # bind -> segment, listed once (see `_old_caps`)
	var _gear: PackedInt32Array = PackedInt32Array()
	var _gear_listed: bool = false
	var _blocks: Blocks = null

	## The blocks of the mesh, made once: where an actor is made ready for a blow. A half left by a cut has none (they take
	## as long to make as a blow may cost), and a blow on it skins the whole of it.
	func blocked() -> Blocks:
		if _blocks == null:
			_blocks = MeshSlicer.make_blocks(self)
		return _blocks

	func has_blocks() -> bool:
		return _blocks != null

	## For a copy of `of_mesh` whose vertices were moved (a dent, a break): the same blocks, each box widened by the
	## farthest that a vertex of it went.
	func follow(of_mesh: Source) -> void:
		if _blocks == null and of_mesh.has_blocks() and verts.size() == of_mesh.verts.size() and indices.size() == of_mesh.indices.size():
			_blocks = of_mesh.blocked().moved(of_mesh.verts, verts)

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
	var surfaces: Array[Array] = rest_arrays(mesh)
	mark_rest(surfaces, body_name(mesh))
	return build_rest(mesh, surfaces)


# `with_rest` in its three parts, so that the middle one can run on a task.
## The arrays of every surface of `mesh` (main thread: a read-back).
static func rest_arrays(mesh: Mesh) -> Array[Array]:
	var out: Array[Array] = []
	for s: int in range(mesh.get_surface_count()):
		readbacks += 1
		out.append(mesh.surface_get_arrays(s))
	return out


## Writes the rest positions, and on the first surface the gear marks, into what `rest_arrays` gave. Arrays only.
static func mark_rest(surfaces: Array[Array], body: StringName) -> void:
	for s: int in range(surfaces.size()):
		var arrays: Array = surfaces[s]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var rest: PackedFloat32Array = PackedFloat32Array()
		rest.resize(verts.size() * 3)
		for v: int in range(verts.size()):
			rest[v * 3] = verts[v].x
			rest[v * 3 + 1] = verts[v].y
			rest[v * 3 + 2] = verts[v].z
		arrays[Mesh.ARRAY_CUSTOM0] = rest
		if s == 0:
			arrays[Mesh.ARRAY_COLOR] = _mark_gear(arrays, rest, body)


## The copy of `mesh` made of the marked arrays, kept on `mesh` (main thread).
static func build_rest(mesh: Mesh, surfaces: Array[Array]) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	var own: ArrayMesh = mesh as ArrayMesh
	var face: PackedInt32Array = _face_shapes(own)
	if not face.is_empty():
		out.blend_shape_mode = own.blend_shape_mode
	for i: int in face:
		out.add_blend_shape(own.get_blend_shape_name(i))
	for s: int in range(surfaces.size()):
		var arrays: Array = surfaces[s]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var moves: Array[Array] = []
		if not face.is_empty():
			var all: Array[Array] = mesh.surface_get_blend_shape_arrays(s)
			for i: int in face:
				moves.append(all[i])
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, moves, {}, _flags(verts.size(), bones.size()))
		out.surface_set_material(s, mesh.surface_get_material(s))
	mesh.set_meta(REST_META, out)
	return out


## The blend shapes of a face that moves (FaceMoves) stay on a wounded body; those of the skirt do not. Empty without all of them.
static func _face_shapes(mesh: ArrayMesh) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if mesh == null:
		return out
	for i: int in range(mesh.get_blend_shape_count()):
		if mesh.get_blend_shape_name(i) in FaceMoves.NAMES:
			out.append(i)
	return out if out.size() == FaceMoves.NAMES.size() else PackedInt32Array()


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
	var src: Source = source_from(read_back(mesh))
	mesh.set_meta(SOURCE_META, src)
	return src


static func has_source(mesh: ArrayMesh) -> bool:
	return mesh.has_meta(SOURCE_META)


## The surfaces `source_from` takes: the skin and, on a cut mesh, the cut faces (main thread: a read-back).
static func read_back(mesh: ArrayMesh) -> Array[Array]:
	var out: Array[Array] = []
	for s: int in range(mini(mesh.get_surface_count(), 2)):
		readbacks += 1
		out.append(mesh.surface_get_arrays(s))
	return out


## What `read` works out from the arrays of `read_back`. Arrays only.
static func source_from(surfaces: Array[Array]) -> Source:
	var src: Source = Source.new()
	var a: Array = surfaces[0]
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
	if surfaces.size() > 1:
		var c: Array = surfaces[1]
		src.caps = {"v": c[Mesh.ARRAY_VERTEX], "n": c[Mesh.ARRAY_NORMAL], "t": PackedFloat32Array(), "c": PackedColorArray(),
				"uv": c[Mesh.ARRAY_TEX_UV], "uv2": c[Mesh.ARRAY_TEX_UV2], "b": c[Mesh.ARRAY_BONES], "w": c[Mesh.ARRAY_WEIGHTS],
				"r": c[Mesh.ARRAY_CUSTOM0], "i": c[Mesh.ARRAY_INDEX]}
	_classify(src)
	index_runs(src)
	return src


## Gives a mesh made by `build` what `read` would read from it (Result.keep_source).
static func remember(mesh: ArrayMesh, src: Source) -> void:
	mesh.set_meta(SOURCE_META, src)


## The Source of one half of a Result, from its arrays.
static func _source_of(skin_surface: Dictionary, cap_surface: Dictionary) -> Source:
	var src: Source = _halved(skin_surface, cap_surface)
	_classify(src)            # its runs are made if it is cut in its turn
	return src


## ... and the same without what is worked out about its triangles.
static func _halved(skin_surface: Dictionary, cap_surface: Dictionary) -> Source:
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
	return src


static func _classify(src: Source) -> void:
	var n: int = src.verts.size()
	src.weld.resize(n)
	var ids: Dictionary[Vector3i, int] = {}
	var key_of_weld: PackedInt32Array = PackedInt32Array()
	for v: int in range(n):
		# welded by the rest position: cuts of a cut mesh keep their seams
		var at: Vector3 = Vector3(src.rest[v * 3], src.rest[v * 3 + 1], src.rest[v * 3 + 2])
		var k: Vector3i = Vector3i((at * WELD_PER_M).round())
		if not ids.has(k):
			key_of_weld.append(ids.size())
			ids[k] = ids.size()
		src.weld[v] = ids[k]
	src.weld_count = ids.size()
	src.keys = ids
	src.added = {}
	src.key_of_weld = key_of_weld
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
	src.comp_count = count
	src.comp_caps = caps
	src.comp_head = head
	src.comp_one = one_bone
	src.comp_lo = lo
	src.comp_hi = hi
	_kinds(src)


## What each loose piece is, from its numbers.
static func _kinds(src: Source) -> void:
	var count: PackedInt32Array = src.comp_count
	var caps: PackedInt32Array = src.comp_caps
	var body: int = -1
	for c: int in range(count.size()):
		if body < 0 or (caps[c] > 0 and caps[body] == 0) or ((caps[c] > 0) == (caps[body] > 0) and count[c] > count[body]):
			body = c
	src.comp_kind.resize(count.size())
	for c: int in range(count.size()):
		var diag: float = (src.comp_hi[c] - src.comp_lo[c]).length()
		if c == body or caps[c] > 0:
			src.comp_kind[c] = KIND_BODY
		elif diag < RIGID_DIAG_M or src.comp_head[c] * 2 > count[c] or src.comp_one[c] >= RIGID_ONE_BONE * count[c] * 3:
			src.comp_kind[c] = KIND_RIGID
		else:
			src.comp_kind[c] = KIND_CLOTH


## See `Blocks`; a Source keeps what this gives.
static func make_blocks(src: Source) -> Blocks:
	var out: Blocks = Blocks.new()
	var tris: int = src.tri_seg.size()
	# by segment and main bone, then each such lot halved across its longest side until it is small enough
	var lots: Dictionary[int, PackedInt32Array] = {}
	var middles: PackedVector3Array = PackedVector3Array()
	middles.resize(tris)
	for t: int in range(tris):
		var i0: int = src.indices[t * 3]
		var main_at: int = i0 * src.stride
		for j: int in range(i0 * src.stride + 1, (i0 + 1) * src.stride):
			if src.weights[j] > src.weights[main_at]:
				main_at = j
		middles[t] = (src.verts[i0] + src.verts[src.indices[t * 3 + 1]] + src.verts[src.indices[t * 3 + 2]]) / 3.0
		var lot: int = (src.tri_seg[t] << 8) | (src.bones[main_at] & 255)
		if not lots.has(lot):
			lots[lot] = PackedInt32Array()
		lots[lot].append(t)
	var parts: Array[PackedInt32Array] = []
	for lot: int in lots:
		_halve(lots[lot], middles, parts)
	var listed: PackedInt32Array = PackedInt32Array()        # per vertex: the last block that has it (+1)
	listed.resize(src.verts.size())
	var places: PackedVector3Array = src.verts
	var rest: PackedFloat32Array = src.rest
	var bones: PackedInt32Array = src.bones
	var weights: PackedFloat32Array = src.weights
	var stride: int = src.stride
	# per bind, of the block being made (the last place is for a vertex that no bone weighs on)
	var lo: PackedVector3Array = PackedVector3Array()
	var hi: PackedVector3Array = PackedVector3Array()
	var held_by: PackedInt32Array = PackedInt32Array()      # the last block that has it (+1)
	lo.resize(LOOSE_BIND + 1)
	hi.resize(LOOSE_BIND + 1)
	held_by.resize(LOOSE_BIND + 1)
	for p: int in range(parts.size()):
		var serial: int = p + 1
		var verts: PackedInt32Array = PackedInt32Array()
		var gear: PackedInt32Array = PackedInt32Array()
		var used: PackedInt32Array = PackedInt32Array()
		var segments: int = 0
		var rest_low: Vector3 = Vector3(INF, INF, INF)
		var rest_high: Vector3 = Vector3(-INF, -INF, -INF)
		for t: int in parts[p]:
			segments |= 1 << src.tri_seg[t]
			if src.colors[src.indices[t * 3]].a < 0.5:
				gear.append(t)
			for corner: int in range(t * 3, t * 3 + 3):
				var v: int = src.indices[corner]
				if listed[v] == serial:
					continue
				listed[v] = serial
				verts.append(v)
				var at: Vector3 = places[v]
				var still: Vector3 = Vector3(rest[v * 3], rest[v * 3 + 1], rest[v * 3 + 2])
				rest_low = rest_low.min(still)
				rest_high = rest_high.max(still)
				var weighed: bool = false
				for j: int in range(v * stride, v * stride + stride + 1):
					var bind: int = LOOSE_BIND
					if j < v * stride + stride:
						if weights[j] <= 0.0:
							continue
						weighed = true
						bind = bones[j]
					elif weighed:
						break
					if held_by[bind] != serial:
						held_by[bind] = serial
						used.append(bind)
						lo[bind] = at
						hi[bind] = at
					else:
						lo[bind] = lo[bind].min(at)
						hi[bind] = hi[bind].max(at)
		for bind: int in used:
			out.binds.append(-1 if bind == LOOSE_BIND else bind)
			out.boxes.append(AABB(lo[bind], hi[bind] - lo[bind]))
		out.rest.append(AABB(rest_low, rest_high - rest_low))
		out.tris.append(parts[p])
		out.verts.append(verts)
		out.gear.append(gear)
		out.segments.append(segments)
		out.ends.append(out.binds.size())
	return out


## Puts `lot` (triangle numbers) on `out` in parts of at most BLOCK that lie together.
static func _halve(lot: PackedInt32Array, middles: PackedVector3Array, out: Array[PackedInt32Array]) -> void:
	if lot.size() <= BLOCK:
		out.append(lot)
		return
	var low: Vector3 = middles[lot[0]]
	var high: Vector3 = low
	for t: int in lot:
		low = low.min(middles[t])
		high = high.max(middles[t])
	var axis: int = (high - low).max_axis_index()
	# the place along that side in the high bits (in 0.01 mm), the triangle's number in the low ones
	var keys: PackedInt64Array = PackedInt64Array()
	keys.resize(lot.size())
	for i: int in range(lot.size()):
		keys[i] = (roundi((middles[lot[i]][axis] - low[axis]) * 100000.0) << 32) | lot[i]
	keys.sort()
	var sorted: PackedInt32Array = PackedInt32Array()
	sorted.resize(lot.size())
	for i: int in range(lot.size()):
		sorted[i] = keys[i] & 0x7FFFFFFF
	# (whole blocks on the first side: fewer of them, and full)
	var cut: int = floori(float(ceili(float(lot.size()) / float(BLOCK))) / 2.0) * BLOCK
	_halve(sorted.slice(0, cut), middles, out)
	_halve(sorted.slice(cut), middles, out)


## Makes the runs of `src`, once. `read` does it on the main thread; a dented copy of a Source gets them at its first cut.
static func index_runs(src: Source) -> void:
	if not src.runs.is_empty():
		return
	var tris: int = src.tri_seg.size()
	var runs: Array[Run] = []
	var parent: PackedInt32Array = _identity(src.weld_count)
	var mark: PackedByteArray = _marks(src)
	var start: int = 0
	for t: int in range(1, tris + 1):
		if t < tris and t - start < RUN_MAX and src.tri_seg[t] == src.tri_seg[start] and src.tri_comp[t] == src.tri_comp[start] \
				and src.tri_cap[t] == src.tri_cap[start]:
			continue
		var run: Run = _make_run(src, start, t - start, parent, mark)
		run.seg = src.tri_seg[start]
		run.cap = src.tri_cap[start]
		run.comp = src.tri_comp[start]
		runs.append(run)
		start = t
	# welds that more than one patch of the mesh uses
	var owner: PackedInt32Array = PackedInt32Array()
	owner.resize(src.weld_count)
	owner.fill(-1)
	var shared: PackedByteArray = PackedByteArray()
	shared.resize(src.weld_count)
	var weld: PackedInt32Array = src.weld
	var serial: int = 0
	for run: Run in runs:
		var idx: PackedInt32Array = run.idx
		var reps: PackedInt32Array = run.reps
		for k: int in range(idx.size()):
			var w: int = weld[idx[k]]
			@warning_ignore("integer_division")
			var patch: int = serial * RUN_MAX + run.patches.find(reps[k / 3]) if run.patches.size() > 1 else serial * RUN_MAX
			if owner[w] == -1:
				owner[w] = patch
			elif owner[w] != patch:
				shared[w] = 1
		serial += 1
	for run: Run in runs:
		_bind_run(src, run, shared, mark)
	src.same = _identity(src.weld_count)
	src.runs = runs


## A clear byte for each vertex and each weld, to note what has been listed.
static func _marks(src: Source) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(maxi(src.verts.size(), src.weld_count))
	return out


static func _identity(size: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(size)
	for i: int in range(size):
		out[i] = i
	return out


## A run of triangles from `start`, without its names (seg, cap, comp). `parent` is an identity union-find and `mark` a
## clear `_marks`, both left as they were.
static func _make_run(src: Source, start: int, count: int, parent: PackedInt32Array, mark: PackedByteArray) -> Run:
	var run: Run = Run.new()
	run.start = start
	run.count = count
	var idx: PackedInt32Array = src.indices.slice(start * 3, (start + count) * 3)
	run.idx = idx
	var weld: PackedInt32Array = src.weld
	for k: int in range(0, idx.size(), 3):
		var a: int = _find(parent, weld[idx[k]])
		parent[_find(parent, weld[idx[k + 1]])] = a
		parent[_find(parent, weld[idx[k + 2]])] = a
	var reps: PackedInt32Array = PackedInt32Array()
	reps.resize(count)
	var patches: PackedInt32Array = PackedInt32Array()
	for k: int in range(count):
		var root: int = _find(parent, weld[idx[k * 3]])
		reps[k] = root
		if not patches.has(root):
			patches.append(root)
	run.reps = reps
	run.patches = patches
	var verts: PackedInt32Array = PackedInt32Array()
	var all_verts: PackedVector3Array = src.verts
	var weights: PackedFloat32Array = src.weights
	var stride: int = src.stride
	var lo: Vector3 = Vector3(INF, INF, INF)
	var hi: Vector3 = Vector3(-INF, -INF, -INF)
	var one: int = 0
	for v: int in idx:
		var corner: int = v * stride
		for j: int in range(stride):
			if weights[corner + j] > 0.98:
				one += 1
		if mark[v] == 1:
			continue
		mark[v] = 1
		verts.append(v)
		lo = lo.min(all_verts[v])
		hi = hi.max(all_verts[v])
	run.verts = verts
	run.one_bone = one
	run.lo = lo
	run.hi = hi
	for v: int in verts:
		parent[weld[v]] = weld[v]
		mark[v] = 0
	return run


## Lists the welds of `run` that reach out of their patch (`shared` empty: all of them).
static func _bind_run(src: Source, run: Run, shared: PackedByteArray, mark: PackedByteArray) -> void:
	var idx: PackedInt32Array = run.idx
	var weld: PackedInt32Array = src.weld
	var bound: PackedInt32Array = PackedInt32Array()
	for k: int in range(idx.size()):
		var w: int = weld[idx[k]]
		@warning_ignore("integer_division")
		var rep: int = run.reps[k / 3]
		# (a weld is in one patch of a run only)
		if w == rep or mark[w] == 1 or (not shared.is_empty() and shared[w] == 0):
			continue
		mark[w] = 1
		bound.append(w)
		bound.append(rep)
	for k: int in range(0, bound.size(), 2):
		mark[bound[k]] = 0
	run.bound = bound


static func _find(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


## CPU skinning of `src` in the pose `pose` (skeleton space).
static func skin(src: Source, pose: Array[Transform3D]) -> PackedVector3Array:
	var verts: PackedVector3Array = src.verts
	var bones: PackedInt32Array = src.bones
	var weights: PackedFloat32Array = src.weights
	var count: int = verts.size()
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(count)
	var stride: int = src.stride
	var base: int = 0
	for v: int in range(count):
		var p: Vector3 = Vector3.ZERO
		var at: Vector3 = verts[v]
		var total: float = 0.0
		for j: int in range(base, base + stride):
			var w: float = weights[j]
			if w > 0.0:
				p += (pose[bones[j]] * at) * w
				total += w
		base += stride
		out[v] = p / total if total > 0.0 else at
	return out


## The same for the vertices `which` only, written into `out` (sized to the mesh).
static func skin_some(src: Source, pose: Array[Transform3D], which: PackedInt32Array, out: PackedVector3Array) -> void:
	var verts: PackedVector3Array = src.verts
	var bones: PackedInt32Array = src.bones
	var weights: PackedFloat32Array = src.weights
	var stride: int = src.stride
	for v: int in which:
		var p: Vector3 = Vector3.ZERO
		var at: Vector3 = verts[v]
		var total: float = 0.0
		for j: int in range(v * stride, v * stride + stride):
			var w: float = weights[j]
			if w > 0.0:
				p += (pose[bones[j]] * at) * w
				total += w
		out[v] = p / total if total > 0.0 else at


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
	# what `_split` leaves for the kept half's Source
	var maps: Array[PackedInt32Array] = []       # per half: source vertex -> its vertex, -1 = not in it
	var used: Array[PackedInt32Array] = []       # per half: its vertices' source ids
	# the kept triangles in order: a run's number (all of it, whole), -1 - t (triangle t whole), SPLIT_PIECE - t (part of t)
	var pieces: PackedInt32Array = PackedInt32Array()
	var touched: PackedByteArray = PackedByteArray()   # per loose piece: 1 = it lost or split a triangle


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
	index_runs(src)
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
		result.keep_source = _source_of(kept_skin, kept_cap) if src.keys.is_empty() else _derive(work, kept_skin, kept_cap)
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
	var posed: PackedVector3Array = work.posed
	var n: int = src.verts.size()
	work.dist.resize(n)
	var dist: PackedFloat32Array = work.dist
	var over: PackedByteArray = PackedByteArray()     # per vertex: 1 = on the piece's side of the plane
	over.resize(n)
	var normal: Vector3 = cut.plane.normal
	var offset: float = cut.plane.d
	for v: int in range(n):
		var d: float = normal.dot(posed[v]) - offset
		if absf(d) <= 0.00001:
			d = 0.00001
		dist[v] = d
		if d > 0.0:
			over[v] = 1
	work.dist = dist
	for h: int in range(2):
		work.halves.append(Half.new())
	var indices: PackedInt32Array = src.indices
	var weld: PackedInt32Array = src.weld
	var tri_seg: PackedInt32Array = src.tri_seg
	var tri_comp: PackedInt32Array = src.tri_comp
	var tri_cap: PackedInt32Array = src.tri_cap
	var comp_kind: PackedInt32Array = src.comp_kind
	var runs: Array[Run] = src.runs
	var hidden: int = cut.hidden_mask
	var tris: int = tri_seg.size()
	# a run wholly on one side of the plane (and of every joint's sphere) goes as a whole: 1 keep side, 2 piece's side;
	# 0: its triangles are looked at one by one (`slow`)
	var whole: PackedByteArray = PackedByteArray()
	whole.resize(runs.size())
	var slow: PackedInt32Array = PackedInt32Array()
	for r: int in range(runs.size()):
		var run: Run = runs[r]
		var verts: PackedInt32Array = run.verts
		var first: int = over[verts[0]]
		var one: bool = run.cap < 0 or ((hidden >> run.cap) & 1) == 0
		if one:
			for v: int in verts:
				if over[v] != first:
					one = false
					break
		var seg: int = run.seg
		if one and seg < SEGMENTS and cut.split[seg] != 1 and cut.near_m[seg] > 0.0:
			var at: Vector3 = cut.near[seg]
			var reach: float = cut.near_m[seg] * cut.near_m[seg]
			for v: int in verts:
				if posed[v].distance_squared_to(at) < reach:
					one = false
					break
		if one:
			whole[r] = first + 1
		else:
			for t: int in range(run.start, run.start + run.count):
				slow.append(t)
	# what each triangle is: 0 whole, 1 crossed by the plane, 2 a buried joint cap, 3 gear, 4 hidden
	var kind: PackedByteArray = PackedByteArray()
	kind.resize(tris)
	var signs: PackedByteArray = PackedByteArray()
	signs.resize(tris)
	var vote: PackedInt32Array = PackedInt32Array()
	vote.resize(comp_kind.size())
	for t: int in slow:
		var i0: int = indices[t * 3]
		var i1: int = indices[t * 3 + 1]
		var i2: int = indices[t * 3 + 2]
		var bits: int = over[i0] | (over[i1] << 1) | (over[i2] << 2)
		signs[t] = bits
		var seg: int = tri_seg[t]
		if comp_kind[tri_comp[t]] == KIND_RIGID:
			kind[t] = 3
		elif seg < SEGMENTS and ((hidden >> seg) & 1) == 1:
			kind[t] = 4
		elif tri_cap[t] >= 0 and ((hidden >> tri_cap[t]) & 1) == 0:
			kind[t] = 2
		elif bits != 0 and bits != 7:
			kind[t] = 1
	var split: PackedByteArray = _choose(work, kind, slow)
	# flood the body's skin that is not cut: what hangs together goes together
	var parent: PackedInt32Array = src.same.duplicate()
	for r: int in range(runs.size()):
		if whole[r] == 0:
			continue
		var run: Run = runs[r]
		if comp_kind[run.comp] != KIND_BODY or (run.cap >= 0 and not (run.seg < SEGMENTS and ((hidden >> run.seg) & 1) == 1)):
			continue
		var bound: PackedInt32Array = run.bound
		for k: int in range(0, bound.size(), 2):
			var a: int = _find(parent, bound[k + 1])
			parent[_find(parent, bound[k])] = a
	var crossed: PackedInt32Array = PackedInt32Array()     # the triangles really cut
	for t: int in slow:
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
			crossed.append(t)
			var bits: int = signs[t]
			# the two corners on the same side of the plane hang together
			if bits == 1 or bits == 6:
				parent[_find(parent, weld[i1])] = _find(parent, weld[i2])
			elif bits == 2 or bits == 5:
				parent[_find(parent, weld[i0])] = _find(parent, weld[i2])
			else:
				parent[_find(parent, weld[i0])] = _find(parent, weld[i1])
	var group: Dictionary[int, int] = {}          # group root -> 1: on the keep side of the cut, 2: on the piece's, 3: both (a leak)
	for t: int in crossed:
		for j: int in range(3):
			var v: int = indices[t * 3 + j]
			var root: int = _find(parent, weld[v])
			group[root] = group.get(root, 0) | (2 if over[v] == 1 else 1)
	for r: int in range(runs.size()):
		var run: Run = runs[r]
		if comp_kind[run.comp] != KIND_RIGID:
			continue
		var seg: int = run.seg
		var side: bool = seg < SEGMENTS and cut.side[seg] == 1
		if whole[r] != 0:
			var off: bool = whole[r] == 2 if seg < SEGMENTS and cut.split[seg] == 1 else side
			vote[run.comp] += run.count * (3 if off else -3)
			continue
		for t: int in range(run.start, run.start + run.count):
			for j: int in range(3):
				var v: int = indices[t * 3 + j]
				var off: bool = dist[v] > 0.0 if _is_split(work, seg, t) else side
				vote[tri_comp[t]] += 1 if off else -1
	var keep: PackedInt32Array = PackedInt32Array()
	var away: PackedInt32Array = PackedInt32Array()
	var pieces: PackedInt32Array = PackedInt32Array()
	var touched: PackedByteArray = PackedByteArray()
	touched.resize(comp_kind.size())
	# per segment: 1 some of its flesh or cloth stays, 2 some leaves. The areas are only worked out where both happen
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(16)
	var loose: PackedInt32Array = PackedInt32Array()      # for the areas: the corners and side of the triangles one by one
	var span: PackedInt32Array = PackedInt32Array()       # per run: where its stretch of `loose` ends
	span.resize(runs.size())
	var went: PackedByteArray = PackedByteArray()         # per run that went as a whole: 1 keep, 2 the piece
	went.resize(runs.size())
	var weighs: bool = cut.chain != 0
	for r: int in range(runs.size()):
		var run: Run = runs[r]
		var comp: int = run.comp
		var seg: int = run.seg
		var kinds: int = comp_kind[comp]
		var is_body: bool = kinds == KIND_BODY
		var gone: bool = seg < SEGMENTS and ((hidden >> seg) & 1) == 1
		if whole[r] != 0:
			var buried: bool = run.cap >= 0 and not gone
			var side: int = 0
			var mixed: bool = false
			if kinds == KIND_RIGID:
				side = 1 if vote[comp] > 0 else 0
			else:
				var fallback: int = 0
				if seg < SEGMENTS:
					fallback = (whole[r] - 1) if cut.split[seg] == 1 else cut.side[seg]
				side = fallback
				if is_body and not buried:
					var patches: PackedInt32Array = run.patches
					for k: int in range(patches.size()):
						var flooded: int = group.get(_find(parent, patches[k]), 0)
						var to: int = flooded - 1 if flooded == 1 or flooded == 2 else fallback
						if k == 0:
							side = to
						elif to != side:
							mixed = true
			var counted: bool = weighs and kinds != KIND_RIGID and not gone and not buried
			if not mixed:
				if side == 1:
					away.append_array(run.idx)
					touched[comp] = 1
				else:
					keep.append_array(run.idx)
					pieces.append(r)
				if counted:
					seen[seg] = seen[seg] | (side + 1)
					went[r] = side + 1
			else:
				var idx: PackedInt32Array = run.idx
				for k: int in range(run.count):
					var flooded: int = group.get(_find(parent, run.reps[k]), 0)
					var to: int = flooded - 1 if flooded == 1 or flooded == 2 else (whole[r] - 1 if seg < SEGMENTS and cut.split[seg] == 1 else (cut.side[seg] if seg < SEGMENTS else 0))
					var i0: int = idx[k * 3]
					var i1: int = idx[k * 3 + 1]
					var i2: int = idx[k * 3 + 2]
					if to == 1:
						away.append(i0)
						away.append(i1)
						away.append(i2)
						touched[comp] = 1
					else:
						keep.append(i0)
						keep.append(i1)
						keep.append(i2)
						pieces.append(-1 - (run.start + k))
					if counted:
						seen[seg] = seen[seg] | (to + 1)
						loose.append_array([i0, i1, i2, to])
			span[r] = loose.size()
			continue
		var listed: int = pieces.size()
		var stayed: bool = true
		for t: int in range(run.start, run.start + run.count):
			var i0: int = indices[t * 3]
			var i1: int = indices[t * 3 + 1]
			var i2: int = indices[t * 3 + 2]
			var cut_here: bool = split[t] == 1 if is_body else (kind[t] < 2 and _is_split(work, seg, t))
			var counted: bool = weighs and kind[t] <= 1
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
				if counted:
					seen[seg] = seen[seg] | (2 if side == 1 else 1)
					loose.append_array([i0, i1, i2, 1 if side == 1 else 0])
				if side == 1:
					away.append(i0)
					away.append(i1)
					away.append(i2)
					touched[comp] = 1
					stayed = false
				else:
					keep.append(i0)
					keep.append(i1)
					keep.append(i2)
					pieces.append(-1 - t)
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
			touched[comp] = 1
			stayed = false
			pieces.append(SPLIT_PIECE - t)
			if lone_off:                    # the lone corner leaves: two triangles of this one stay
				pieces.append(SPLIT_PIECE - t)
			if counted:
				var lone: int = 1 if lone_off else 0
				seen[seg] = seen[seg] | 3
				loose.append_array([i0, e1, e2, lone, e1, i1, i2, 1 - lone, e1, i2, e2, 1 - lone])
			if is_body:
				var a: int = _node(work, i0, i1, e1)
				var b: int = _node(work, i0, i2, e2)
				if a != b:
					work.links[mini(a, b) * 1000000 + maxi(a, b)] = Vector2i(a, b)
		if stayed:                    # it goes on to the kept half as it is
			pieces.resize(listed)
			pieces.append(r)
		span[r] = loose.size()
	work.pieces = pieces
	work.touched = touched
	_compact(work, work.halves[0], keep)
	_compact(work, work.halves[1], away)
	if not weighs:
		return -1
	# per segment, of its flesh and cloth: the area that stays, that leaves, that lies beyond the plane, and of that what leaves
	var area: PackedFloat32Array = PackedFloat32Array()
	area.resize(16 * 4)
	var needed: PackedByteArray = PackedByteArray()
	needed.resize(16)
	for s: int in range(16):
		if seen[s] == 3 or (s == cut.struck and seen[s] != 0):
			needed[s] = 1
		elif seen[s] != 0:                      # all of it goes one way: any size says as much
			area[s * 4 + seen[s] - 1] = 1.0
	var from: int = 0
	for r: int in range(runs.size()):
		var run: Run = runs[r]
		var seg: int = run.seg
		if seg < 16 and needed[seg] == 1:
			if went[r] != 0:
				var idx: PackedInt32Array = run.idx
				for k: int in range(0, idx.size(), 3):
					_weigh(area, work, seg, idx[k], idx[k + 1], idx[k + 2], went[r] == 2)
			for k: int in range(from, span[r], 4):
				_weigh(area, work, seg, loose[k], loose[k + 1], loose[k + 2], loose[k + 3] == 1)
		from = span[r]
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
static func _choose(work: Work, kind: PackedByteArray, slow: PackedInt32Array) -> PackedByteArray:
	var src: Source = work.src
	var cut: Cut = work.cut
	var tris: int = src.tri_seg.size()
	var out: PackedByteArray = PackedByteArray()
	out.resize(tris)
	var line: PackedInt32Array = PackedInt32Array()
	line.resize(tris)
	for t: int in slow:
		line[t] = t
	var by_edge: Dictionary[int, int] = {}
	for t: int in slow:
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
	for t: int in slow:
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
	for t: int in slow:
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
	var size: int = triangles.size()
	idx.resize(size)
	for i: int in range(size):
		var v: int = triangles[i]
		var to: int = map[v]
		if to < 0:
			to = used.size()
			map[v] = to
			used.append(v)
		idx[i] = to
	half.i = idx
	work.maps.append(map)
	work.used.append(used)
	var count: int = used.size()
	var stride: int = src.stride
	var sv: PackedVector3Array = src.verts
	var sn: PackedVector3Array = src.normals
	var s2: PackedVector2Array = src.uv2
	var sb: PackedInt32Array = src.bones
	var sw: PackedFloat32Array = src.weights
	var sr: PackedFloat32Array = src.rest
	var st: PackedFloat32Array = src.tangents
	var su: PackedVector2Array = src.uv
	var sc: PackedColorArray = src.colors
	var tangents: bool = not st.is_empty()
	var uvd: bool = not su.is_empty()
	var coloured: bool = not sc.is_empty()
	# sized once and filled by place: far cheaper than growing them
	var vv: PackedVector3Array = PackedVector3Array()
	var nn: PackedVector3Array = PackedVector3Array()
	var second: PackedVector2Array = PackedVector2Array()
	var bb: PackedInt32Array = PackedInt32Array()
	var ww: PackedFloat32Array = PackedFloat32Array()
	var rr: PackedFloat32Array = PackedFloat32Array()
	var tt: PackedFloat32Array = PackedFloat32Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	vv.resize(count)
	nn.resize(count)
	second.resize(count)
	bb.resize(count * stride)
	ww.resize(count * stride)
	rr.resize(count * 3)
	if tangents:
		tt.resize(count * 4)
	if uvd:
		uvs.resize(count)
	if coloured:
		colors.resize(count)
	var four: bool = stride == 4
	for i: int in range(count):
		var v: int = used[i]
		var o: int = i * 3
		if v < base:
			vv[i] = sv[v]
			nn[i] = sn[v]
			second[i] = s2[v]
			var f: int = v * stride
			var h: int = i * stride
			if four:
				bb[h] = sb[f]
				bb[h + 1] = sb[f + 1]
				bb[h + 2] = sb[f + 2]
				bb[h + 3] = sb[f + 3]
				ww[h] = sw[f]
				ww[h + 1] = sw[f + 1]
				ww[h + 2] = sw[f + 2]
				ww[h + 3] = sw[f + 3]
			else:
				for j: int in range(stride):
					bb[h + j] = sb[f + j]
					ww[h + j] = sw[f + j]
			f = v * 3
			rr[o] = sr[f]
			rr[o + 1] = sr[f + 1]
			rr[o + 2] = sr[f + 2]
			if tangents:
				f = v * 4
				h = i * 4
				tt[h] = st[f]
				tt[h + 1] = st[f + 1]
				tt[h + 2] = st[f + 2]
				tt[h + 3] = st[f + 3]
			if uvd:
				uvs[i] = su[v]
			if coloured:
				colors[i] = sc[v]
		else:
			var from: int = v - base
			vv[i] = work.nv[from]
			nn[i] = work.nn[from]
			second[i] = work.nuv2[from]
			for j: int in range(stride):
				bb[i * stride + j] = work.nb[from * stride + j]
				ww[i * stride + j] = work.nw[from * stride + j]
			rr[o] = work.nr[from * 3]
			rr[o + 1] = work.nr[from * 3 + 1]
			rr[o + 2] = work.nr[from * 3 + 2]
			if tangents:
				for j: int in range(4):
					tt[i * 4 + j] = work.nt[from * 4 + j]
			if uvd:
				uvs[i] = work.nuv[from]
			if coloured:
				colors[i] = work.nc[from]
	half.v = vv
	half.n = nn
	half.uv2 = second
	half.b = bb
	half.w = ww
	half.r = rr
	half.t = tt
	half.uv = uvs
	half.c = colors


## What `_source_of` gives for the kept half, worked out from what is known of the whole: its triangles keep their segment,
## cap and weld, and only the loose pieces that lost or split a triangle are grouped anew.
static func _derive(work: Work, skin_surface: Dictionary, cap_surface: Dictionary) -> Source:
	var from: Source = work.src
	var src: Source = _halved(skin_surface, cap_surface)
	var used: PackedInt32Array = work.used[0]
	var map: PackedInt32Array = work.maps[0]
	var base: int = from.verts.size()
	var welds: int = from.weld_count
	var n: int = used.size()
	# each vertex's weld, first in the whole's numbers; a position that is new gets a number past them
	var weld_of_key: PackedInt32Array = PackedInt32Array()
	weld_of_key.resize(from.keys.size() + from.added.size())
	weld_of_key.fill(-1)
	for w: int in range(welds):
		weld_of_key[from.key_of_weld[w]] = w
	var weld_comp: PackedInt32Array = PackedInt32Array()      # made only if a new vertex lands on an old position
	var added: Dictionary[Vector3i, int] = from.added
	var copied: bool = false
	var new_key: PackedInt32Array = PackedInt32Array()        # per new weld: its position's number
	var new_of_key: Dictionary[int, int] = {}
	var global: PackedInt32Array = PackedInt32Array()
	global.resize(n)
	var touched: PackedByteArray = work.touched
	var parent_weld: PackedInt32Array = from.weld
	for i: int in range(n):
		var v: int = used[i]
		if v < base:
			global[i] = parent_weld[v]
			continue
		var at: Vector3 = Vector3(work.nr[(v - base) * 3], work.nr[(v - base) * 3 + 1], work.nr[(v - base) * 3 + 2])
		var k: Vector3i = Vector3i((at * WELD_PER_M).round())
		var key: int = from.keys.get(k, -1)
		if key < 0:
			key = added.get(k, -1)
		if key < 0:
			if not copied:
				added = added.duplicate()
				copied = true
			key = from.keys.size() + added.size()
			added[k] = key
		var w: int = weld_of_key[key] if key < weld_of_key.size() else -1
		if w >= 0:
			if weld_comp.is_empty():
				weld_comp.resize(welds)
				for t: int in range(from.tri_seg.size()):
					for j: int in range(3):
						weld_comp[parent_weld[from.indices[t * 3 + j]]] = from.tri_comp[t]
			touched[weld_comp[w]] = 1
		else:
			if not new_of_key.has(key):
				new_of_key[key] = welds + new_key.size()
				new_key.append(key)
			w = new_of_key[key]
		global[i] = w
	var all: int = welds + new_key.size()
	var renum: PackedInt32Array = PackedInt32Array()
	renum.resize(all)
	renum.fill(-1)
	var weld: PackedInt32Array = PackedInt32Array()
	weld.resize(n)
	var key_of_weld: PackedInt32Array = PackedInt32Array()
	for i: int in range(n):
		var g: int = global[i]
		var to: int = renum[g]
		if to < 0:
			to = key_of_weld.size()
			renum[g] = to
			key_of_weld.append(from.key_of_weld[g] if g < welds else new_key[g - welds])
		weld[i] = to
	src.weld = weld
	src.weld_count = key_of_weld.size()
	src.keys = from.keys
	src.added = added
	src.key_of_weld = key_of_weld
	# segment and cap of each triangle, and what hangs together in the pieces that were touched
	var runs: Array[Run] = from.runs
	var index: PackedInt32Array = src.indices
	var tri_seg: PackedInt32Array = PackedInt32Array()
	var tri_cap: PackedInt32Array = PackedInt32Array()
	var uv2: PackedVector2Array = src.uv2
	var parent: PackedInt32Array = _identity(all)
	var t: int = 0
	for piece: int in work.pieces:
		if piece >= 0:
			var run: Run = runs[piece]
			tri_seg.append_array(from.tri_seg.slice(run.start, run.start + run.count))
			tri_cap.append_array(from.tri_cap.slice(run.start, run.start + run.count))
			if touched[run.comp] == 1:
				var bound: PackedInt32Array = run.bound
				for k: int in range(0, bound.size(), 2):
					var a: int = _find(parent, bound[k + 1])
					parent[_find(parent, bound[k])] = a
			t += run.count
			continue
		var second: Vector2 = uv2[index[t * 3]]
		tri_seg.append(clampi(floori(second.x * 16.0), 0, 15))
		tri_cap.append(clampi(floori((second.y - 1.0) * 16.0), 0, 15) if second.y > 0.95 else -1)
		var a: int = _find(parent, global[index[t * 3]])
		parent[_find(parent, global[index[t * 3 + 1]])] = a
		parent[_find(parent, global[index[t * 3 + 2]])] = a
		t += 1
	src.tri_seg = tri_seg
	src.tri_cap = tri_cap
	# the pieces numbered as `_classify` would (by their first triangle), with their numbers
	var tri_comp: PackedInt32Array = PackedInt32Array()
	tri_comp.resize(t)
	var comp_of: PackedInt32Array = PackedInt32Array()
	comp_of.resize(all + from.comp_count.size())
	comp_of.fill(-1)
	var whose: PackedInt32Array = PackedInt32Array()          # per new piece: the piece of the whole it is taken from as is, or -1
	var count: PackedInt32Array = PackedInt32Array()
	var caps: PackedInt32Array = PackedInt32Array()
	var head: PackedInt32Array = PackedInt32Array()
	var one: PackedInt32Array = PackedInt32Array()
	var lo: PackedVector3Array = PackedVector3Array()
	var hi: PackedVector3Array = PackedVector3Array()
	var verts: PackedVector3Array = src.verts
	var weights: PackedFloat32Array = src.weights
	var stride: int = src.stride
	var out: Array[Run] = []
	var clean: PackedInt32Array = _identity(src.weld_count)
	var every: PackedByteArray = PackedByteArray()
	var mark: PackedByteArray = _marks(src)
	var open: int = 0                  # triangles from `from_tri` on that still need runs of their own
	var from_tri: int = 0
	t = 0
	for p: int in range(work.pieces.size() + 1):
		var piece: int = work.pieces[p] if p < work.pieces.size() else -1
		var run: Run = runs[piece] if p < work.pieces.size() and piece >= 0 else null
		var parted: bool = false      # a run whose triangles no longer all belong to one piece
		var label: int = -1
		var old: int = -1
		if p < work.pieces.size():
			if run != null:
				old = run.comp
			else:
				old = from.tri_comp[-1 - piece if piece > SPLIT_PIECE else SPLIT_PIECE - piece]
			if touched[old] == 0:
				label = all + old
			elif run != null:
				label = _find(parent, run.patches[0])
				for k: int in range(1, run.patches.size()):
					if _find(parent, run.patches[k]) != label:
						parted = true
			else:
				label = _find(parent, global[index[t * 3]])
		# runs for the loose triangles gathered so far
		var fresh: Run = run if run != null and not parted else null
		var size: int = 1 if run == null else run.count
		if open > 0 and (fresh != null or p == work.pieces.size()):
			var at: int = from_tri
			for u: int in range(from_tri + 1, from_tri + open + 1):
				if u < from_tri + open and u - at < RUN_MAX and tri_seg[u] == tri_seg[at] and tri_comp[u] == tri_comp[at] \
						and tri_cap[u] == tri_cap[at]:
					continue
				var made: Run = _make_run(src, at, u - at, clean, mark)
				made.seg = tri_seg[at]
				made.cap = tri_cap[at]
				made.comp = tri_comp[at]
				_bind_run(src, made, every, mark)
				out.append(made)
				at = u
			open = 0
		if p == work.pieces.size():
			break
		for part: int in range(size if parted else 1):
			if parted:
				label = _find(parent, run.reps[part])
			var c: int = comp_of[label]
			if c < 0:
				c = count.size()
				comp_of[label] = c
				var kept_as_is: bool = touched[old] == 0
				whose.append(old if kept_as_is else -1)
				count.append(from.comp_count[old] if kept_as_is else 0)
				caps.append(from.comp_caps[old] if kept_as_is else 0)
				head.append(from.comp_head[old] if kept_as_is else 0)
				one.append(from.comp_one[old] if kept_as_is else 0)
				lo.append(from.comp_lo[old] if kept_as_is else Vector3(INF, INF, INF))
				hi.append(from.comp_hi[old] if kept_as_is else Vector3(-INF, -INF, -INF))
			if fresh != null:
				for u: int in range(t, t + size):
					tri_comp[u] = c
				if whose[c] < 0:
					count[c] += size
					caps[c] += size if fresh.cap >= 0 else 0
					head[c] += size if fresh.seg == HEAD_SEGMENT else 0
					one[c] += fresh.one_bone
					lo[c] = lo[c].min(fresh.lo)
					hi[c] = hi[c].max(fresh.hi)
				continue
			var u: int = t + part
			tri_comp[u] = c
			if whose[c] < 0:
				count[c] += 1
				if tri_cap[u] >= 0:
					caps[c] += 1
				if tri_seg[u] == HEAD_SEGMENT:
					head[c] += 1
				for j: int in range(3):
					var v: int = index[u * 3 + j]
					lo[c] = lo[c].min(verts[v])
					hi[c] = hi[c].max(verts[v])
					for k: int in range(v * stride, v * stride + stride):
						if weights[k] > 0.98:
							one[c] += 1
		if fresh != null:
			var moved: Run = Run.new()
			moved.start = t
			moved.count = size
			moved.seg = fresh.seg
			moved.cap = fresh.cap
			moved.comp = tri_comp[t]
			moved.idx = index.slice(t * 3, (t + size) * 3)
			moved.verts = _renumbered(fresh.verts, map)
			moved.reps = _renumbered(fresh.reps, renum)
			moved.patches = _renumbered(fresh.patches, renum)
			moved.bound = _renumbered(fresh.bound, renum)
			moved.one_bone = fresh.one_bone
			moved.lo = fresh.lo
			moved.hi = fresh.hi
			out.append(moved)
		else:
			if open == 0:
				from_tri = t
			open += size
		t += size
	src.tri_comp = tri_comp
	src.comp_count = count
	src.comp_caps = caps
	src.comp_head = head
	src.comp_one = one
	src.comp_lo = lo
	src.comp_hi = hi
	_kinds(src)
	src.same = _identity(src.weld_count)
	src.runs = out
	return src


static func _renumbered(ids: PackedInt32Array, map: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = ids.duplicate()
	for i: int in range(out.size()):
		out[i] = map[out[i]]
	return out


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
	var b: PackedInt32Array = half.b
	var w: PackedFloat32Array = half.w
	for i: int in range(b.size()):
		var share: float = w[i]
		if share > 0.0:
			out[b[i]] += share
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
	var seg_of_bind: Dictionary[int, int] = work.src.bind_seg
	if seg_of_bind.is_empty():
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
