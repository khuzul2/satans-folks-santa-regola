class_name ExactWounds
extends RefCounted
## The wounds of one body (exact-cuts trial): a copy of the body's master_skin material that uses shaders/exact_skin, and the
## uniforms that draw up to MAX_WOUNDS ExactWound gashes on it. The pieces of a cut body share the material, so a wound shows
## on both sides. tick() ages the wounds and turns their blood runs to gravity, per bone, in the REST space of the mesh.
## The mesh must carry rest positions in CUSTOM0 (MeshSlicer.with_rest).

const SHADER_PATH: String = "res://shaders/exact_skin.gdshader"
const FILM_SKIN_PATH: String = "res://shaders/film_skin.gdshader"          # the film bodies, with hair cards ...
const FILM_SHADER_PATH: String = "res://shaders/film_exact_skin.gdshader"  # ... and its wounds
const CAP_SHADER_PATH: String = "res://shaders/exact_cap.gdshader"
const INSIDE_SHADER_PATH: String = "res://shaders/exact_inside.gdshader"
const MAX_WOUNDS: int = 6
const MAX_POINTS: int = 8
const MAX_BLOTS: int = 6                      # patches of spatter a gore level lays on the body
const RUNS: int = 3
const RUN_TAU_S: float = 7.0                  # a run has 94% of its length after 20 s
const STAB_RUN_TAU_S: float = 2.0
const RUN_BASE_M: float = 0.07
const RUN_DEPTH_M: float = 0.20               # added at depth 1
const RUN_SHARES: PackedFloat32Array = [1.0, 0.62, 0.38]   # length of the three runs of a gash
const STAB_LENGTH_M: float = 0.012            # a gash of a single point is widened to this long
const SAME_SIZE: float = 1.25                 # wounds within this factor of the smallest count as equally small
const CRUSH_RUN: float = 0.6                  # x the length of the runs of a split crush: it wells down the face
const SOAK_MAX: float = 1.8                 # the shader reads kind x 2 + soak scale back apart below 2
const PHASES: int = 6                         # bodies write their uniforms on different ticks

const PUSH_S: float = 0.1                     # uniforms are written at most this often by tick
const RUNS_FULL_S: float = 25.0               # past this age a run has all its length (97%)
const REST_COS: float = 0.9995                # gravity turned less than this (under 2 degrees): the body is at rest

static var _caps: Dictionary[int, ShaderMaterial] = {}
static var _skins: Dictionary[String, Shader] = {}   # held once loaded, or it goes with its last wearer and the next wound compiles it again
static var _inside: ShaderMaterial = null
static var _blood: BloodTuning = null
static var _live: Array[WeakRef] = []         # every set of wounds that has been set up

static var tick_usec: int = 0                 # main-thread microseconds spent in every body's tick (read for the frame cost)
var pushes: int = 0                           # times the uniforms were written (read by tests)
var _since_push: float = 0.0
var _pushed_down: PackedVector3Array = PackedVector3Array()   # per wound: gravity as last written
var _pushed_reduced: bool = false
var _pushed_dry: PackedFloat32Array = PackedFloat32Array()    # ... and how dry

var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _material: ShaderMaterial
var _wounds: Array[ExactWound] = []
var _seeds: PackedFloat32Array = PackedFloat32Array()
var _added: int = 0
var merges: int = 0                           # gashes folded into one (read by tests)
var _blots: PackedVector4Array = PackedVector4Array()       # rest centre, radius
var _blot_runs: PackedVector4Array = PackedVector4Array()   # rest way of its runs, their length
var _blot_sides: PackedVector4Array = PackedVector4Array()  # rest way out of the body there, share of the radius that is solid
var _shown: Array[Shown] = []                 # beside _wounds: what of each is computed once
var _geometry_dirty: bool = true
var _bind_cache: Dictionary[int, Basis] = {}
var _u_sphere: PackedVector4Array = PackedVector4Array()
var _u_info: PackedVector4Array = PackedVector4Array()
var _u_extra: PackedVector4Array = PackedVector4Array()
var _u_down: PackedVector4Array = PackedVector4Array()
var _u_run: PackedVector4Array = PackedVector4Array()

static var _made: int = 0


class Shown extends RefCounted:
	var centre: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.BACK
	var total: float = 0.001          # length along the points
	var reach: float = 0.0            # everything the wound itself paints lies this near its centre
	var starts: PackedVector3Array = PackedVector3Array()
	var starts_down: Vector3 = Vector3.ZERO

	func _init(w: ExactWound) -> void:
		var mean: Vector3 = Vector3.ZERO
		var sum: Vector3 = Vector3.ZERO
		var length: float = 0.0
		for i: int in range(w.points.size()):
			mean += w.normals[i]
			sum += w.points[i]
			if i > 0:
				length += w.points[i].distance_to(w.points[i - 1])
		centre = sum / float(w.points.size())
		normal = mean.normalized()
		total = maxf(length, 0.001)
		for p: Vector3 in w.points:
			reach = maxf(reach, p.distance_to(centre))
		reach += w.half_width_m * 2.0 + 0.045
		if w.kind == ExactWound.Kind.CRUSH and w.way != Vector3.ZERO:      # it runs on over an eye and the cheek
			reach = maxf(reach, centre.distance_to(w.way) * 1.9 + 0.06)
var _simulator: PhysicalBoneSimulator3D = null
var _posed: Dictionary[int, Transform3D] = {}     # bone -> global pose as last skinned (a ragdoll's is rolled back after)


func setup(skeleton: Skeleton3D, body: MeshInstance3D) -> void:
	_skeleton = skeleton
	_body = body
	_since_push = PUSH_S * float(_made % PHASES) / float(PHASES)
	_made += 1
	_geometry_dirty = true
	var source: ShaderMaterial = body.get_active_material(0) as ShaderMaterial
	_material = ShaderMaterial.new()
	_material.shader = skin_shader(body)
	_material.resource_name = "skin"
	if source != null and source.shader != null:
		for entry: Dictionary in source.shader.get_shader_uniform_list():
			var uniform_name: StringName = StringName(str(entry["name"]))
			var value: Variant = source.get_shader_parameter(uniform_name)
			if value != null:
				_material.set_shader_parameter(uniform_name, value)
	if body.material_override != null:
		body.material_override = _material
	for s: int in range(body.mesh.get_surface_count()):
		body.set_surface_override_material(s, _material)
	if not skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		skeleton.skeleton_updated.connect(_on_skeleton_updated)
	for i: int in range(_live.size() - 1, -1, -1):
		if _live[i].get_ref() == null:
			_live.remove_at(i)
	_live.append(weakref(self))
	_push()


## The wound shader that goes with what `body` wears now.
static func skin_shader(body: MeshInstance3D) -> Shader:
	var worn: ShaderMaterial = body.get_active_material(0) as ShaderMaterial
	# (a severed piece is made from a body that wears its wound shader already)
	var film: bool = worn != null and worn.shader != null and worn.shader.resource_path in [FILM_SKIN_PATH, FILM_SHADER_PATH]
	var path: String = FILM_SHADER_PATH if film else SHADER_PATH
	if not _skins.has(path):
		_skins[path] = load(path) as Shader
	return _skins[path]


## Reduced gore was switched: every cut face and every wound already there is redrawn now.
static func gore_changed() -> void:
	for kind: int in _caps:
		_caps[kind].set_shader_parameter(&"reduced_gore", DismemberGuard.reduced_gore)
	for ref: WeakRef in _live:
		var held: Variant = ref.get_ref()
		if held != null:
			var one: ExactWounds = held
			if is_instance_valid(one._skeleton) and is_instance_valid(one._body):
				one._push()


func material() -> ShaderMaterial:
	return _material


## The mesh this material is worn by has been sliced open: its back faces are drawn too, as the dark inside, by a next pass
## (the material is this body's own, so no other body gets it). A body that is only wounded never pays for it.
func open_inside() -> void:
	_material.next_pass = inside_material()


## Shared by every cut body and piece: it reads nothing but the mesh and the instance's severed_mask / keep_only.
static func inside_material() -> ShaderMaterial:
	if _inside == null:
		_inside = ShaderMaterial.new()
		_inside.shader = load(INSIDE_SHADER_PATH) as Shader
		_inside.resource_name = "exact_inside"
	return _inside


## The same wounds for a piece that left the body: a material of its own, whose blood runs turn with the piece (its own
## skeleton and transform), not with the body's bones. Ticked by a child of `holder` for as long as the piece lives.
func fork(skeleton: Skeleton3D, body: MeshInstance3D, holder: Node) -> ExactWounds:
	var out: ExactWounds = ExactWounds.new()
	for w: ExactWound in _wounds:
		out._wounds.append(out._fitted(w))
		out._shown.append(Shown.new(w))
	out._seeds = _seeds.duplicate()
	out._added = _added
	out._blots = _blots.duplicate()
	out._blot_runs = _blot_runs.duplicate()
	out._blot_sides = _blot_sides.duplicate()
	out.setup(skeleton, body)
	out.open_inside()                                 # only a slice makes a piece
	var ticker: Ticker = Ticker.new()
	ticker.name = "ExactTicker"
	ticker.wounds = out
	holder.add_child(ticker)
	return out


class Ticker extends Node:
	var wounds: ExactWounds

	func _physics_process(delta: float) -> void:
		wounds.tick(delta)


func count() -> int:
	return _wounds.size()


## Spatter and runs on the body round `centre` (rest space, as a wound's points): drops out to `radius`, solid within
## `core` of it, runs going `run_m` along `down`, on the side that faces `side`. One close to another only grows it; beyond
## MAX_BLOTS the smallest makes room.
func add_blot(centre: Vector3, radius: float, side: Vector3, down: Vector3, run_m: float, core: float) -> void:
	if radius <= 0.0:
		return
	var sphere: Vector4 = Vector4(centre.x, centre.y, centre.z, radius)
	var run: Vector4 = Vector4(down.x, down.y, down.z, run_m)
	var out: Vector4 = Vector4(side.x, side.y, side.z, core)
	for i: int in range(_blots.size()):
		var at: Vector3 = Vector3(_blots[i].x, _blots[i].y, _blots[i].z)
		if at.distance_to(centre) < 0.08 and Vector3(_blot_sides[i].x, _blot_sides[i].y, _blot_sides[i].z).dot(side) > 0.5:
			_blots[i].w = maxf(_blots[i].w, radius)
			_blot_runs[i].w = maxf(_blot_runs[i].w, run_m)
			_blot_sides[i].w = maxf(_blot_sides[i].w, core)
			_push_blots()
			return
	if _blots.size() >= MAX_BLOTS:
		var least: int = 0
		for i: int in range(1, _blots.size()):
			if _blots[i].w < _blots[least].w:
				least = i
		_blots.remove_at(least)
		_blot_runs.remove_at(least)
		_blot_sides.remove_at(least)
	_blots.append(sphere)
	_blot_runs.append(run)
	_blot_sides.append(out)
	_push_blots()


func blots() -> int:
	return _blots.size()


func _push_blots() -> void:
	if _material == null or _blots.is_empty():
		return
	var spheres: PackedVector4Array = _blots.duplicate()
	var runs: PackedVector4Array = _blot_runs.duplicate()
	var sides: PackedVector4Array = _blot_sides.duplicate()
	spheres.resize(MAX_BLOTS)
	runs.resize(MAX_BLOTS)
	sides.resize(MAX_BLOTS)
	_material.set_shader_parameter(&"ew_blot_count", 0 if DismemberGuard.reduced_gore else _blots.size())
	_material.set_shader_parameter(&"ew_blot", spheres)
	_material.set_shader_parameter(&"ew_blot_run", runs)
	_material.set_shader_parameter(&"ew_blot_side", sides)


## Oldest first.
func wounds() -> Array[ExactWound]:
	return _wounds


## A new wound. A gash nearly on top of another makes that one deeper; a seventh takes the place of the smallest (of the
## smallest alike, the oldest).
func add(w: ExactWound) -> void:
	if w == null or w.points.is_empty():
		return
	var fresh: ExactWound = _fitted(w)
	var into: int = _twin_of(fresh)
	if into >= 0:
		fresh = _merged(_wounds[into], fresh)
		_drop(into)
		merges += 1
	while _wounds.size() >= MAX_WOUNDS:
		_drop(_smallest())
	_wounds.append(fresh)
	_shown.append(Shown.new(fresh))
	_added += 1
	_seeds.append(fmod(float(_added) * 7.31, 61.0))
	_geometry_dirty = true
	_push()


func tick(delta: float) -> void:
	if _wounds.is_empty():
		return
	var start: int = Time.get_ticks_usec()
	_advance(delta)
	tick_usec += Time.get_ticks_usec() - start


func _advance(delta: float) -> void:
	for w: ExactWound in _wounds:
		w.age_s += delta
	_since_push += delta
	if _since_push < PUSH_S - 0.0001:
		return
	_since_push = fmod(_since_push, PUSH_S)           # the offset of this body is kept: bodies do not all write at once
	if _since_push > PUSH_S - 0.001:
		_since_push = 0.0
	if _changing():
		_push()


func _drop(index: int) -> void:
	_wounds.remove_at(index)
	_shown.remove_at(index)
	_seeds.remove_at(index)


## How much of the skin a wound takes (m2, roughly): what decides which goes when there are too many.
static func size_of(w: ExactWound) -> float:
	match w.kind:
		ExactWound.Kind.STAB:
			return PI * w.half_width_m * w.half_width_m * float(w.points.size())
		ExactWound.Kind.CRUSH:
			return PI * w.half_width_m * w.half_width_m * 0.6
		ExactWound.Kind.SEEP:
			return 1.0                                        # a stump is never the one that makes room
	var length: float = 0.0
	for i: int in range(1, w.points.size()):
		length += w.points[i].distance_to(w.points[i - 1])
	return length * w.half_width_m * 2.0 * (0.5 + 0.5 * w.depth)


func _smallest() -> int:
	var least: float = INF
	for w: ExactWound in _wounds:
		least = minf(least, size_of(w))
	var out: int = -1
	for i: int in range(_wounds.size()):
		if size_of(_wounds[i]) <= least * SAME_SIZE and (out < 0 or _wounds[i].age_s > _wounds[out].age_s):
			out = i
	return maxi(out, 0)


static func _middle(w: ExactWound) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for p: Vector3 in w.points:
		sum += p
	return sum / float(w.points.size())


## The gash that `w` lies nearly on top of, -1: none.
func _twin_of(w: ExactWound) -> int:
	if w.kind != ExactWound.Kind.GASH:
		return -1
	var tuning: ExactCuts = ExactCuts.tuning()
	var along: Vector3 = (w.points[w.points.size() - 1] - w.points[0]).normalized()
	for i: int in range(_wounds.size() - 1, -1, -1):
		var other: ExactWound = _wounds[i]
		if other.kind != ExactWound.Kind.GASH or _middle(other).distance_to(_middle(w)) > tuning.merge_distance_m:
			continue
		var theirs: Vector3 = (other.points[other.points.size() - 1] - other.points[0]).normalized()
		if absf(theirs.dot(along)) >= tuning.merge_along_dot and other.normals[0].dot(w.normals[0]) > 0.3:
			return i
	return -1


## One deeper, wider gash along the longer of the two, fresh again.
func _merged(old: ExactWound, new_: ExactWound) -> ExactWound:
	var tuning: ExactCuts = ExactCuts.tuning()
	var long_one: ExactWound = old if old.points[0].distance_to(old.points[old.points.size() - 1]) \
			> new_.points[0].distance_to(new_.points[new_.points.size() - 1]) else new_
	var out: ExactWound = _fitted(long_one)
	out.depth = minf(maxf(old.depth, new_.depth) + tuning.merge_depth_add, 1.0)
	out.half_width_m = minf(maxf(old.half_width_m, new_.half_width_m) * tuning.merge_width, GoreTuning.current().half_width_max_m)
	out.age_s = 0.0
	return out


static func _blood_tuning() -> BloodTuning:
	if _blood == null:
		_blood = load(BloodFx.TUNING_PATH) as BloodTuning
		if _blood == null:
			_blood = BloodTuning.new()
	return _blood


static func _dryness(w: ExactWound, tuning: BloodTuning) -> float:
	return clampf((w.age_s - tuning.wet_s) / maxf(tuning.dry_s, 0.001), 0.0, 1.0)


## False when a new write would show the same: runs full, not drying just now, and the body at rest.
func _changing() -> bool:
	var tuning: BloodTuning = _blood_tuning()
	if _pushed_reduced != DismemberGuard.reduced_gore or _pushed_down.size() != _wounds.size():
		return true
	for k: int in range(_wounds.size()):
		var w: ExactWound = _wounds[k]
		if w.age_s < _runs_full_s(w) or absf(_dryness(w, tuning) - _pushed_dry[k]) > 0.005:
			return true
		if rest_gravity(w.bone).dot(_pushed_down[k]) < REST_COS:
			return true
	return false


## Past this age nothing of the wound's runs changes.
static func _runs_full_s(w: ExactWound) -> float:
	var tuning: ExactCuts = ExactCuts.tuning()
	return maxf(RUNS_FULL_S, tuning.trickle_tau_s * 3.0) if w.depth > tuning.trickle_from_depth else RUNS_FULL_S


## How much longer a deep wound's runs grow after the first seconds.
static func _trickle(w: ExactWound) -> float:
	var tuning: ExactCuts = ExactCuts.tuning()
	var deep: float = clampf((w.depth - tuning.trickle_from_depth) / maxf(1.0 - tuning.trickle_from_depth, 0.001), 0.0, 1.0)
	return tuning.trickle_m * deep * (1.0 - exp(-w.age_s / tuning.trickle_tau_s))


## Where the blood is lowest on the body now (world): the lowest tip of the runs of the wounds at least `min_depth` deep and
## younger than `max_age_s`. Vector3.INF when nothing runs.
func lowest_blood(min_depth: float, max_age_s: float = INF, or_wound: bool = false) -> Vector3:
	var best: Vector3 = Vector3.INF
	if DismemberGuard.reduced_gore or _u_run.is_empty():
		return best
	for k: int in range(_wounds.size()):
		var w: ExactWound = _wounds[k]
		if w.depth < min_depth or w.age_s > max_age_s:
			continue
		var down: Vector3 = Vector3(_u_down[k].x, _u_down[k].y, _u_down[k].z)
		for j: int in range(RUNS):
			var run: Vector4 = _u_run[k * RUNS + j]
			if run.w <= 0.01:
				continue
			var tip: Vector3 = to_world(w.bone, Vector3(run.x, run.y, run.z) + down * run.w)
			if best == Vector3.INF or tip.y < best.y:
				best = tip
	if best == Vector3.INF and or_wound:          # nothing runs (the wounds look at the sky): from the lowest wound itself
		for w: ExactWound in _wounds:
			for p: Vector3 in w.points:
				var at: Vector3 = to_world(w.bone, p)
				if best == Vector3.INF or at.y < best.y:
					best = at
	return best


## A rest point of the mesh, where the skin that follows `bone` has it now.
func to_world(bone: int, rest: Vector3) -> Vector3:
	var frame: Transform3D = _body.global_transform
	if bone < 0 or bone >= _skeleton.get_bone_count():
		return frame * rest
	var skin: Skin = _body.skin
	var bind: Transform3D = _skeleton.get_bone_global_rest(bone).affine_inverse()
	if skin != null:
		var bone_name: StringName = _skeleton.get_bone_name(bone)
		for i: int in range(skin.get_bind_count()):
			if skin.get_bind_name(i) == bone_name or (skin.get_bind_name(i) == &"" and skin.get_bind_bone(i) == bone):
				bind = skin.get_bind_pose(i)
				break
	return frame * (_pose(bone) * (bind * rest))


## The direction of world gravity in the rest space of the mesh, for skin that follows `bone`.
func rest_gravity(bone: int) -> Vector3:
	var to_world: Basis = _body.global_transform.basis if _body.is_inside_tree() else _body.transform.basis
	if bone >= 0 and bone < _skeleton.get_bone_count():
		if not _bind_cache.has(bone):
			_bind_cache[bone] = _bind_basis(bone)
		to_world = to_world * _pose(bone).basis * _bind_cache[bone]
	if absf(to_world.determinant()) < 1e-9:
		return Vector3.DOWN
	return (to_world.inverse() * Vector3.DOWN).normalized()


static func cap_material(kind: int) -> ShaderMaterial:
	var mat: ShaderMaterial = _caps.get(kind)
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load(CAP_SHADER_PATH) as Shader
		mat.resource_name = "exact_cap"
		mat.set_shader_parameter(&"tex_hatch", load(SkinMaterial.HATCH_PATH) as Texture2D)
		_caps[kind] = mat
	mat.set_shader_parameter(&"reduced_gore", DismemberGuard.reduced_gore)
	return mat


func _pose(bone: int) -> Transform3D:
	if _simulator == null or not is_instance_valid(_simulator):
		_simulator = null
		for child: Node in _skeleton.get_children():
			if child is PhysicalBoneSimulator3D:
				_simulator = child as PhysicalBoneSimulator3D
	if _simulator != null and _simulator.is_simulating_physics() and _posed.has(bone):
		return _posed[bone]
	return _skeleton.get_bone_global_pose(bone)


func _on_skeleton_updated() -> void:
	for w: ExactWound in _wounds:
		if w.bone >= 0 and w.bone < _skeleton.get_bone_count():
			_posed[w.bone] = _skeleton.get_bone_global_pose(w.bone)


func _bind_basis(bone: int) -> Basis:
	var skin: Skin = _body.skin
	if skin == null:
		return _skeleton.get_bone_global_rest(bone).basis.inverse()
	var bone_name: StringName = _skeleton.get_bone_name(bone)
	for i: int in range(skin.get_bind_count()):
		if skin.get_bind_name(i) == bone_name or (skin.get_bind_name(i) == &"" and skin.get_bind_bone(i) == bone):
			return skin.get_bind_pose(i).basis
	return _skeleton.get_bone_global_rest(bone).basis.inverse()


## A copy with at most MAX_POINTS points and a normal for each; a gash has two at least.
func _fitted(w: ExactWound) -> ExactWound:
	var out: ExactWound = ExactWound.new()
	out.kind = w.kind
	out.half_width_m = w.half_width_m
	out.depth = clampf(w.depth, 0.0, 1.0)
	out.soak_scale = clampf(w.soak_scale, 0.05, SOAK_MAX)
	out.bone = w.bone
	out.age_s = w.age_s
	out.force = clampf(w.force, 0.0, 1.0)
	out.mark = w.mark
	out.shape = w.shape
	out.on_gear = w.on_gear
	out.way = w.way
	out.stretch = maxf(w.stretch, 1.0)
	var n: int = w.points.size()
	var take: int = mini(n, MAX_POINTS)
	for i: int in range(take):
		var src: int = 0 if take == 1 else roundi(float(i) * float(n - 1) / float(take - 1))
		out.points.append(w.points[src])
		var normal: Vector3 = w.normals[src] if src < w.normals.size() else Vector3.BACK
		out.normals.append(normal.normalized())
	if out.points.size() == 1 and out.kind == ExactWound.Kind.GASH:
		var side: Vector3 = out.normals[0].cross(Vector3.UP)
		side = Vector3.RIGHT if side.length() < 0.1 else side.normalized()
		out.points.append(out.points[0] + side * STAB_LENGTH_M * 0.5)
		out.points[0] -= side * STAB_LENGTH_M * 0.5
		out.normals.append(out.normals[0])
	return out


## Writes the uniforms. What a wound's shape fixes is computed once (Shown) and its points are written only when the list
## changed: what is left each time is gravity, the runs and drying.
func _push() -> void:
	if _material == null:
		return
	var reduced: bool = DismemberGuard.reduced_gore
	var tuning: BloodTuning = _blood_tuning()
	pushes += 1
	_pushed_reduced = reduced
	_pushed_down.resize(_wounds.size())
	_pushed_dry.resize(_wounds.size())
	_u_sphere.resize(MAX_WOUNDS)
	_u_info.resize(MAX_WOUNDS)
	_u_extra.resize(MAX_WOUNDS)
	_u_down.resize(MAX_WOUNDS)
	_u_run.resize(MAX_WOUNDS * RUNS)
	_u_run.fill(Vector4.ZERO)
	for k: int in range(_wounds.size()):
		var w: ExactWound = _wounds[k]
		var shown: Shown = _shown[k]
		var gravity: Vector3 = rest_gravity(w.bone)
		_pushed_down[k] = gravity
		var flat: Vector3 = gravity - shown.normal * gravity.dot(shown.normal)
		var share: float = flat.length()                  # a wound that faces the sky pools: no runs
		var down: Vector3 = flat / share if share > 0.001 else Vector3.DOWN
		share = smoothstep(0.15, 0.55, share)
		_u_down[k] = Vector4(down.x, down.y, down.z, share)
		var longest: float = 0.0
		if not reduced and share > 0.05:
			var split: bool = w.kind == ExactWound.Kind.CRUSH and w.mark
			var tau: float = STAB_RUN_TAU_S if w.kind == ExactWound.Kind.STAB or split else RUN_TAU_S   # a hole or a split wells up at once
			var max_len: float = (RUN_BASE_M + RUN_DEPTH_M * w.depth) * (1.0 - exp(-w.age_s / tau)) * share * w.soak_scale
			max_len += _trickle(w) * share * w.soak_scale
			max_len *= GoreTuning.current().run_length
			if w.kind == ExactWound.Kind.CRUSH:
				max_len *= CRUSH_RUN if w.mark else 0.0    # only a split wells; a bruise does not run
			if shown.starts.is_empty() or down.dot(shown.starts_down) < REST_COS:
				shown.starts = _run_starts(w, down, shown.total)
				shown.starts_down = down
			for j: int in range(shown.starts.size()):
				var len: float = max_len * RUN_SHARES[j] * (0.8 + 0.4 * fmod(_seeds[k] * (1.7 + float(j)), 1.0))
				var q: Vector3 = shown.starts[j]
				_u_run[k * RUNS + j] = Vector4(q.x, q.y, q.z, len)
				longest = maxf(longest, len + q.distance_to(shown.centre))
		var radius: float = maxf(shown.reach, longest + 0.02) + GoreTuning.current().soak_reach_m
		_u_sphere[k] = Vector4(shown.centre.x, shown.centre.y, shown.centre.z, radius)
		var dry: float = _dryness(w, tuning)
		_pushed_dry[k] = dry
		_u_info[k] = Vector4(float(w.points.size()), w.half_width_m, w.depth, dry)
		_u_extra[k] = Vector4(w.age_s, shown.total, _seeds[k], float(w.kind) * 2.0 + w.soak_scale)
	if _geometry_dirty:
		_geometry_dirty = false
		_push_geometry()
	_material.set_shader_parameter(&"wound_count", _wounds.size())
	_material.set_shader_parameter(&"ew_sphere", _u_sphere)
	_material.set_shader_parameter(&"ew_info", _u_info)
	_material.set_shader_parameter(&"ew_extra", _u_extra)
	_material.set_shader_parameter(&"ew_down", _u_down)
	_material.set_shader_parameter(&"ew_run", _u_run)
	_material.set_shader_parameter(&"ew_reduced", reduced)
	_material.set_shader_parameter(&"ew_soak_gain", GoreTuning.current().soak)
	_material.set_shader_parameter(&"ew_crush_gain", GoreTuning.current().crush_sheet)
	_push_blots()


func _push_geometry() -> void:
	var style: PackedVector4Array = PackedVector4Array()
	var axes: PackedVector4Array = PackedVector4Array()
	style.resize(MAX_WOUNDS)
	axes.resize(MAX_WOUNDS)
	var pts: PackedVector4Array = PackedVector4Array()
	var nrms: PackedVector4Array = PackedVector4Array()
	pts.resize(MAX_WOUNDS * MAX_POINTS)
	nrms.resize(MAX_WOUNDS * MAX_POINTS)
	for k: int in range(_wounds.size()):
		var w: ExactWound = _wounds[k]
		style[k] = Vector4(w.force, 1.0 if w.mark else 0.0, 1.0 if w.on_gear else 0.0, float(w.shape))
		axes[k] = Vector4(w.way.x, w.way.y, w.way.z, w.stretch)
		var total: float = 0.0
		for i: int in range(w.points.size()):
			if i > 0:
				total += w.points[i].distance_to(w.points[i - 1])
			var p: Vector3 = w.points[i]
			pts[k * MAX_POINTS + i] = Vector4(p.x, p.y, p.z, total)
			var nv: Vector3 = w.normals[i]
			nrms[k * MAX_POINTS + i] = Vector4(nv.x, nv.y, nv.z, 0.0)
	_material.set_shader_parameter(&"ew_style", style)
	_material.set_shader_parameter(&"ew_axis", axes)
	_material.set_shader_parameter(&"ew_pts", pts)
	_material.set_shader_parameter(&"ew_nrm", nrms)


## Where blood leaves a wound: the lowest places of a gash (on its lower lip), of each puncture, of a crushed patch.
func _run_starts(w: ExactWound, down: Vector3, total: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if w.kind == ExactWound.Kind.CRUSH:           # from the split in the middle, side by side
		var across: Vector3 = w.normals[0].cross(down).normalized()
		for i: int in range(RUNS):
			out.append(w.points[0] + down * w.half_width_m * 0.3 + across * w.half_width_m * 0.22 * float(i - 1))
		return out
	if w.kind != ExactWound.Kind.GASH:
		var from: Array[Vector3] = []
		from.assign(Array(w.points))
		if w.kind == ExactWound.Kind.SEEP:           # a stump runs from the lowest of its rim
			from.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.dot(down) > b.dot(down))
		for i: int in range(mini(from.size(), RUNS)):
			out.append(from[i] + down * w.half_width_m * 0.7)
		return out
	var samples: int = 24
	var lows: Array[Vector2] = []          # (height along gravity, arc length)
	for i: int in range(samples + 1):
		var s: float = total * lerpf(0.12, 0.88, float(i) / float(samples))
		lows.append(Vector2(_at(w, s).dot(down), s))
	lows.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var chosen: PackedFloat32Array = PackedFloat32Array()
	for low: Vector2 in lows:
		var apart: bool = true
		for s: float in chosen:
			apart = apart and absf(s - low.y) > total * 0.22
		if apart:
			chosen.append(low.y)
		if chosen.size() == RUNS:
			break
	for s: float in chosen:
		var taper: float = pow(maxf(sin(PI * clampf(s / maxf(total, 0.001), 0.0, 1.0)), 0.0), 0.6)
		out.append(_at(w, s) + down * w.half_width_m * taper * 0.8)
	return out


func _at(w: ExactWound, s: float) -> Vector3:
	var run: float = 0.0
	for i: int in range(1, w.points.size()):
		var step: float = w.points[i].distance_to(w.points[i - 1])
		if run + step >= s and step > 0.0:
			return w.points[i - 1].lerp(w.points[i], (s - run) / step)
		run += step
	return w.points[w.points.size() - 1]
