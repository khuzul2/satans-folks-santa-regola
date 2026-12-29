class_name SkirtBend
extends Node
## A long skirt with corrective blend shapes, each simulated for one leg pose: reads the legs of the skeleton and sets the weights
## by radial interpolation (kernel phi(r) = r on the seven angles / 90) over the poses the mesh has, plus a rest pose with all
## angles zero that has no shape. A child of the actor, made only for such a body. It reads on `skeleton_updated`, so after this
## frame's animation and the modifiers (the hit lean, a ragdoll). Once ExactBody has given the body a mesh without the shapes it
## stops for good.

const NODE_NAME: StringName = &"SkirtBend"
const PHASES: int = 4                      # bodies farther off are read on different frames
const LEAST: float = 0.03                  # a weight under this is off
const MOST_ON: int = 4                     # the skinning shader pays per shape that is on
const STEP: float = 0.005                  # a smaller change is not sent to the renderer
const N: int = SkirtBendTuning.ANGLES

static var _made: int = 0
static var _solved: Dictionary[Vector2i, Solve] = {}


## One set of poses, solved: bodies with the same shapes share it.
class Solve extends RefCounted:
	var points: PackedFloat32Array = PackedFloat32Array()    # (count + 1) x N, in quarter turns; the first is the rest pose
	var factors: PackedFloat32Array = PackedFloat32Array()   # (count + 1) x count: what each point's distance adds to each weight


var tuning: SkirtBendTuning
var _host: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _mesh: Mesh                            # the one whose shape indices `_shapes` holds
var _solve: Solve
var _names: PackedStringArray = []         # the table's poses this mesh has
var _shapes: PackedInt32Array = []         # their blend shape indices on `_mesh`
var _pelvis: int = -1
var _thighs: PackedInt32Array = []         # left, right
var _calves: PackedInt32Array = []
var _feet: PackedInt32Array = []
var _rest_inverse: Transform3D
var _pose: PackedFloat32Array = []         # the legs now, in quarter turns
var _level: PackedFloat32Array = []        # and as the clip had them on level ground; empty: the same
var _far: PackedFloat32Array = []          # distance of `_pose` to each point
var _now: PackedFloat32Array = []          # the followed weights, one per pose
var _sent: PackedFloat32Array = []         # what the mesh instance has been given
var _on: PackedFloat32Array = []
var _fresh: bool = true
var _frame: int = 0                        # of the last update
var _phase: int = 0


## Null for a body whose mesh has none of the shapes: it costs nothing.
static func mount(host: Node3D, model: Node) -> SkirtBend:
	if model == null:
		return null
	var table: SkirtBendTuning = null
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin == null or body.get_blend_shape_count() == 0:
			continue
		if table == null:
			table = SkirtBendTuning.load_default()
		var skeleton: Skeleton3D = body.get_node_or_null(body.skeleton) as Skeleton3D
		if skeleton == null:
			continue
		var out: SkirtBend = SkirtBend.new()
		if out._bind(table, host, body, skeleton):
			host.add_child(out)
			return out
		out.free()
	return null


func _bind(table: SkirtBendTuning, host: Node3D, body: MeshInstance3D, skeleton: Skeleton3D) -> bool:
	var mask: int = 0
	for i: int in range(table.names.size()):
		if body.find_blend_shape_by_name(table.names[i]) >= 0:
			mask |= 1 << i
			_names.append(table.names[i])
	_pelvis = skeleton.find_bone("pelvis")
	for side: String in ["l", "r"]:
		_thighs.append(skeleton.find_bone("thigh_" + side))
		_calves.append(skeleton.find_bone("calf_" + side))
		_feet.append(skeleton.find_bone("foot_" + side))
	if mask == 0 or _pelvis < 0 or _thighs.has(-1) or _calves.has(-1) or _feet.has(-1):
		return false
	name = NODE_NAME
	tuning = table
	_host = host
	_body = body
	_skeleton = skeleton
	_rest_inverse = skeleton.get_bone_global_rest(_pelvis).affine_inverse()
	_solve = _solve_for(table, mask)
	var count: int = _names.size()
	_pose.resize(N)
	_far.resize(count + 1)
	_now.resize(count)
	_sent.resize(count)
	_on.resize(count)
	_shapes.resize(count)
	_phase = _made % PHASES
	_made += 1
	_take_mesh()
	skeleton.skeleton_updated.connect(_on_skeleton_updated)
	return true


## True for a smock or gown down to the knees or farther: only those have a shape for standing.
func is_long() -> bool:
	return _names.has("stand")


## True once the body wears a mesh without the shapes (or is gone): nothing is read or written any more.
func is_stopped() -> bool:
	return _skeleton == null


func _on_skeleton_updated() -> void:
	var frame: int = Engine.get_process_frames()
	var since: int = frame - _frame
	if not _fresh and since <= 0:
		return
	if not is_instance_valid(_body):
		_stop()
		return
	if not _body.is_inside_tree() or not _body.is_visible_in_tree():      # a body built ahead and taken out again (prewarm)
		return
	var every: int = 1
	var camera: Camera3D = _body.get_viewport().get_camera_3d()
	if camera != null:
		every = frames_between(camera.global_position.distance_to(_host.global_position))
		if every == 0:
			return
	# on its own frame of every `every`; a skeleton posed only now and then does not wait for it
	if not _fresh and (since < every or (since == every and (frame + _phase) % every != 0)):
		return
	_frame = frame
	bend(float(since) * get_process_delta_time())


## Every how many frames a body `distance_m` from the camera is read; 0: not at all.
func frames_between(distance_m: float) -> int:
	if distance_m < tuning.full_under_m:
		return 1
	if distance_m < tuning.half_under_m:
		return 2
	return 4 if distance_m < tuning.quarter_under_m else 0


## FeetOnGround is about to bend the legs for a slope: the cloth then needs both, what the clip's stance asks for and what the bent
## leg asks for, since no shape was simulated for a stance with one foot uphill.
func keep_level() -> void:
	if _skeleton != null:
		_read_legs()
		_level = _pose.duplicate()


## Reads the legs and moves the weights toward what suits them, `delta` after the last time.
func bend(delta: float) -> void:
	if _skeleton == null:
		return
	if not is_instance_valid(_body):
		_stop()
		return
	var swapped: bool = _body.mesh != _mesh
	if swapped and not _take_mesh():
		_stop()
		return
	_read_legs()
	var count: int = _now.size()
	var want: PackedFloat32Array = _wanted(_pose)
	if not _level.is_empty():
		var level: PackedFloat32Array = _wanted(_level)
		for j: int in range(count):
			want[j] = maxf(want[j], level[j])
		_level = PackedFloat32Array()
	var share: float = 1.0 if _fresh or delta > tuning.gap_s else 1.0 - exp(-delta / maxf(tuning.follow_s, 0.001))
	_fresh = false
	var on: int = 0
	for j: int in range(count):
		_now[j] = lerpf(_now[j], want[j], share)
		_on[j] = _now[j] if _now[j] >= LEAST else 0.0
		if _on[j] > 0.0:
			on += 1
	while on > MOST_ON:
		var least: int = -1
		for j: int in range(count):
			if _on[j] > 0.0 and (least < 0 or _on[j] < _on[least]):
				least = j
		_on[least] = 0.0
		on -= 1
	for j: int in range(count):
		# going off is always sent, however small the step: MOST_ON holds on the mesh too
		if swapped or absf(_on[j] - _sent[j]) > STEP or (_on[j] == 0.0 and _sent[j] != 0.0):
			_sent[j] = _on[j]
			_body.set_blend_shape_value(_shapes[j], _on[j])


## What each shape's weight should be for these legs.
func _wanted(legs: PackedFloat32Array) -> PackedFloat32Array:
	var count: int = _now.size()
	for i: int in range(count + 1):
		var sum: float = 0.0
		for k: int in range(N):
			var d: float = legs[k] - _solve.points[i * N + k]
			sum += d * d
		_far[i] = sqrt(sum)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count)
	for j: int in range(count):
		var w: float = 0.0
		for i: int in range(count + 1):
			w += _far[i] * _solve.factors[i * count + j]
		out[j] = clampf(w, 0.0, 1.0)
	return out


## The shape indices of the mesh worn now (the light mesh may order them otherwise); false if it lacks any of them.
func _take_mesh() -> bool:
	_mesh = _body.mesh
	for j: int in range(_names.size()):
		_shapes[j] = _body.find_blend_shape_by_name(_names[j])
		if _shapes[j] < 0:
			return false
	for i: int in _shapes:
		_body.set_blend_shape_value(i, 0.0)          # what was carried over by index is written afresh (the face's by FaceMoves)
	return true


func _stop() -> void:
	if is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_skeleton = null


## The seven angles of the table, in pelvis space.
func _read_legs() -> void:
	var pelvis: Basis = (_skeleton.get_bone_global_pose(_pelvis) * _rest_inverse).basis.orthonormalized()
	var into: Basis = pelvis.transposed()
	for side: int in range(2):
		var hip: Vector3 = _skeleton.get_bone_global_pose(_thighs[side]).origin
		var knee: Vector3 = _skeleton.get_bone_global_pose(_calves[side]).origin
		var foot: Vector3 = _skeleton.get_bone_global_pose(_feet[side]).origin
		var d: Vector3 = (into * (knee - hip)).normalized()
		_pose[side] = atan2(d.z, -d.y) / (PI * 0.5)
		_pose[2 + side] = (knee - hip).angle_to(foot - knee) / (PI * 0.5)
		_pose[5 + side] = asin(clampf(d.x if side == 0 else -d.x, -1.0, 1.0)) / (PI * 0.5)
	var up: Vector3 = pelvis * Vector3.UP
	_pose[4] = atan2(up.z, up.y) / (PI * 0.5)


## Solves D * C = Y once per set of poses: D the distances between the points, Y the identity without the rest pose's column.
static func _solve_for(table: SkirtBendTuning, mask: int) -> Solve:
	var key: Vector2i = Vector2i(mask, hash(table.angles))
	if _solved.has(key):
		return _solved[key]
	var out: Solve = Solve.new()
	for k: int in range(N):
		out.points.append(0.0)
	for i: int in range(table.names.size()):
		if mask & (1 << i) != 0:
			for k: int in range(N):
				out.points.append(table.angles[i * N + k] / 90.0)
	var size: int = out.points.size() / N
	var count: int = size - 1
	var width: int = size + count
	var rows: Array[PackedFloat64Array] = []
	for i: int in range(size):
		var row: PackedFloat64Array = PackedFloat64Array()
		row.resize(width)
		for j: int in range(size):
			var sum: float = 0.0
			for k: int in range(N):
				var d: float = out.points[i * N + k] - out.points[j * N + k]
				sum += d * d
			row[j] = sqrt(sum)
		if i > 0:
			row[size + i - 1] = 1.0
		rows.append(row)
	for c: int in range(size):                       # Gauss-Jordan with row pivoting (D has a zero diagonal)
		var best: int = c
		for r: int in range(c + 1, size):
			if absf(rows[r][c]) > absf(rows[best][c]):
				best = r
		var pivot: PackedFloat64Array = rows[best]
		rows[best] = rows[c]
		assert(absf(pivot[c]) > 0.000001, "SkirtBend: two poses of the table are the same")
		var scale: float = 1.0 / pivot[c]
		for k: int in range(c, width):
			pivot[k] = pivot[k] * scale
		rows[c] = pivot
		for r: int in range(size):
			if r == c:
				continue
			var row: PackedFloat64Array = rows[r]
			var factor: float = row[c]
			for k: int in range(c, width):
				row[k] = row[k] - factor * pivot[k]
			rows[r] = row
	for i: int in range(size):
		for j: int in range(count):
			out.factors.append(rows[i][size + j])
	_solved[key] = out
	return out
