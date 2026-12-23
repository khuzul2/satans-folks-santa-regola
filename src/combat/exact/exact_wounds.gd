class_name ExactWounds
extends RefCounted
## The wounds of one body (exact-cuts trial): a copy of the body's master_skin material that uses shaders/exact_skin, and the
## uniforms that draw up to MAX_WOUNDS ExactWound gashes on it. The pieces of a cut body share the material, so a wound shows
## on both sides. tick() ages the wounds and turns their blood runs to gravity, per bone, in the REST space of the mesh.
## The mesh must carry rest positions in CUSTOM0 (MeshSlicer.with_rest).

const SHADER_PATH: String = "res://shaders/exact_skin.gdshader"
const CAP_SHADER_PATH: String = "res://shaders/exact_cap.gdshader"
const MAX_WOUNDS: int = 6
const MAX_POINTS: int = 8
const RUNS: int = 3
const RUN_TAU_S: float = 7.0                  # a run has 94% of its length after 20 s
const RUN_BASE_M: float = 0.07
const RUN_DEPTH_M: float = 0.20               # added at depth 1
const RUN_SHARES: PackedFloat32Array = [1.0, 0.62, 0.38]   # length of the three runs of a gash
const STAB_LENGTH_M: float = 0.012            # a single point is widened to a gash this long

const PUSH_S: float = 0.1                     # uniforms are written at most this often by tick
const RUNS_FULL_S: float = 25.0               # past this age a run has all its length (97%)
const REST_COS: float = 0.9995                # gravity turned less than this (under 2 degrees): the body is at rest

static var _caps: Dictionary[int, ShaderMaterial] = {}
static var _blood: BloodTuning = null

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
var _simulator: PhysicalBoneSimulator3D = null
var _posed: Dictionary[int, Transform3D] = {}     # bone -> global pose as last skinned (a ragdoll's is rolled back after)


func setup(skeleton: Skeleton3D, body: MeshInstance3D) -> void:
	_skeleton = skeleton
	_body = body
	var source: ShaderMaterial = body.get_active_material(0) as ShaderMaterial
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH) as Shader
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
	_push()


func material() -> ShaderMaterial:
	return _material


## The same wounds for a piece that left the body: a material of its own, whose blood runs turn with the piece (its own
## skeleton and transform), not with the body's bones. Ticked by a child of `holder` for as long as the piece lives.
func fork(skeleton: Skeleton3D, body: MeshInstance3D, holder: Node) -> ExactWounds:
	var out: ExactWounds = ExactWounds.new()
	for w: ExactWound in _wounds:
		out._wounds.append(out._fitted(w))
	out._seeds = _seeds.duplicate()
	out._added = _added
	out.setup(skeleton, body)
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


## Oldest first.
func wounds() -> Array[ExactWound]:
	return _wounds


func add(w: ExactWound) -> void:
	if w == null or w.points.is_empty():
		return
	while _wounds.size() >= MAX_WOUNDS:
		_wounds.remove_at(0)
		_seeds.remove_at(0)
	_wounds.append(_fitted(w))
	_added += 1
	_seeds.append(fmod(float(_added) * 7.31, 61.0))
	_push()


func tick(delta: float) -> void:
	if _wounds.is_empty():
		return
	for w: ExactWound in _wounds:
		w.age_s += delta
	_since_push += delta
	if _since_push < PUSH_S - 0.0001:
		return
	_since_push = 0.0
	if _changing():
		_push()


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
		if w.age_s < RUNS_FULL_S or absf(_dryness(w, tuning) - _pushed_dry[k]) > 0.005:
			return true
		if rest_gravity(w.bone).dot(_pushed_down[k]) < REST_COS:
			return true
	return false


## The direction of world gravity in the rest space of the mesh, for skin that follows `bone`.
func rest_gravity(bone: int) -> Vector3:
	var to_world: Basis = _body.global_transform.basis if _body.is_inside_tree() else _body.transform.basis
	if bone >= 0 and bone < _skeleton.get_bone_count():
		to_world = to_world * _pose(bone).basis * _bind_basis(bone)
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


## A copy with 2..MAX_POINTS points and a normal for each.
func _fitted(w: ExactWound) -> ExactWound:
	var out: ExactWound = ExactWound.new()
	out.half_width_m = w.half_width_m
	out.depth = clampf(w.depth, 0.0, 1.0)
	out.bone = w.bone
	out.age_s = w.age_s
	var n: int = w.points.size()
	var take: int = mini(n, MAX_POINTS)
	for i: int in range(take):
		var src: int = 0 if take == 1 else roundi(float(i) * float(n - 1) / float(take - 1))
		out.points.append(w.points[src])
		var normal: Vector3 = w.normals[src] if src < w.normals.size() else Vector3.BACK
		out.normals.append(normal.normalized())
	if out.points.size() == 1:
		var side: Vector3 = out.normals[0].cross(Vector3.UP)
		side = Vector3.RIGHT if side.length() < 0.1 else side.normalized()
		out.points.append(out.points[0] + side * STAB_LENGTH_M * 0.5)
		out.points[0] -= side * STAB_LENGTH_M * 0.5
		out.normals.append(out.normals[0])
	return out


func _push() -> void:
	if _material == null:
		return
	var spheres: PackedVector4Array = PackedVector4Array()
	var infos: PackedVector4Array = PackedVector4Array()
	var extras: PackedVector4Array = PackedVector4Array()
	var downs: PackedVector4Array = PackedVector4Array()
	var pts: PackedVector4Array = PackedVector4Array()
	var nrms: PackedVector4Array = PackedVector4Array()
	var runs: PackedVector4Array = PackedVector4Array()
	spheres.resize(MAX_WOUNDS)
	infos.resize(MAX_WOUNDS)
	extras.resize(MAX_WOUNDS)
	downs.resize(MAX_WOUNDS)
	pts.resize(MAX_WOUNDS * MAX_POINTS)
	nrms.resize(MAX_WOUNDS * MAX_POINTS)
	runs.resize(MAX_WOUNDS * RUNS)
	var reduced: bool = DismemberGuard.reduced_gore
	var tuning: BloodTuning = _blood_tuning()
	pushes += 1
	_pushed_reduced = reduced
	_pushed_down.resize(_wounds.size())
	_pushed_dry.resize(_wounds.size())
	for k: int in range(_wounds.size()):
		var w: ExactWound = _wounds[k]
		var n: int = w.points.size()
		var total: float = 0.0
		var mean_n: Vector3 = Vector3.ZERO
		var centre: Vector3 = Vector3.ZERO
		for i: int in range(n):
			if i > 0:
				total += w.points[i].distance_to(w.points[i - 1])
			var p: Vector3 = w.points[i]
			pts[k * MAX_POINTS + i] = Vector4(p.x, p.y, p.z, total)
			var nv: Vector3 = w.normals[i]
			nrms[k * MAX_POINTS + i] = Vector4(nv.x, nv.y, nv.z, 0.0)
			mean_n += nv
			centre += p
		mean_n = mean_n.normalized()
		centre /= float(n)
		var gravity: Vector3 = rest_gravity(w.bone)
		_pushed_down[k] = gravity
		var flat: Vector3 = gravity - mean_n * gravity.dot(mean_n)
		var share: float = flat.length()                  # a wound that faces the sky pools: no runs
		var down: Vector3 = flat / share if share > 0.001 else Vector3.DOWN
		share = smoothstep(0.15, 0.55, share)
		downs[k] = Vector4(down.x, down.y, down.z, share)
		var longest: float = 0.0
		if not reduced and share > 0.05:
			var max_len: float = (RUN_BASE_M + RUN_DEPTH_M * w.depth) * (1.0 - exp(-w.age_s / RUN_TAU_S)) * share
			var starts: PackedVector3Array = _run_starts(w, down, total)
			for j: int in range(starts.size()):
				var len: float = max_len * RUN_SHARES[j] * (0.8 + 0.4 * fmod(_seeds[k] * (1.7 + float(j)), 1.0))
				var q: Vector3 = starts[j]
				runs[k * RUNS + j] = Vector4(q.x, q.y, q.z, len)
				longest = maxf(longest, len + q.distance_to(centre))
		var reach: float = 0.0
		for i: int in range(n):
			reach = maxf(reach, w.points[i].distance_to(centre))
		var radius: float = maxf(reach + w.half_width_m * 2.0 + 0.045, longest + 0.02)
		spheres[k] = Vector4(centre.x, centre.y, centre.z, radius)
		var dry: float = _dryness(w, tuning)
		_pushed_dry[k] = dry
		infos[k] = Vector4(float(n), w.half_width_m, w.depth, dry)
		extras[k] = Vector4(w.age_s, total, _seeds[k], 0.0)
	_material.set_shader_parameter(&"wound_count", _wounds.size())
	_material.set_shader_parameter(&"ew_sphere", spheres)
	_material.set_shader_parameter(&"ew_info", infos)
	_material.set_shader_parameter(&"ew_extra", extras)
	_material.set_shader_parameter(&"ew_down", downs)
	_material.set_shader_parameter(&"ew_pts", pts)
	_material.set_shader_parameter(&"ew_nrm", nrms)
	_material.set_shader_parameter(&"ew_run", runs)
	_material.set_shader_parameter(&"ew_reduced", reduced)


## Where blood leaves the gash: its lowest place and two others, each on the lower lip.
func _run_starts(w: ExactWound, down: Vector3, total: float) -> PackedVector3Array:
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
	var out: PackedVector3Array = PackedVector3Array()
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
