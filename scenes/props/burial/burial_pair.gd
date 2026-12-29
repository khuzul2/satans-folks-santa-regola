class_name BurialPair
extends Node3D
## Two villagers who carry one wrapped dead between them. Give it the bearer at the head, the one at the feet and the dead (`take`) when they stand
## at `place("Lift", ...)` and you start the Lift clips: from then on the dead goes where the clips have it (Lift, Carry, Swing, Lower of
## villager_burial.json, each as <act>_Head and <act>_Feet, played by you on both at the same moment), their hands hold its linen, and where a clip
## takes a bearer from his place (he turns about, he steps to the end of the grave) his body is moved with it. In a carry you move them.
##
## The frame of a pair: on the ground under the middle of the dead, -Z toward its head, +Z the way they walk (feet first). For a Swing the grave lies
## on +X. For a Lower the frame is that of the grave itself (GravePit's own); they come along its -X side, `arrive` says where the carry ends.

signal released(dead: WrappedDead)                       # `let_go`: the dead is on its own now

enum End { HEAD, FEET }

const ACTS: Array[StringName] = [&"Lift", &"Carry", &"Lower", &"Swing"]
const ENDS: Array[String] = ["Head", "Feet"]
const CARRY_MPS: float = 0.95                            # the way their feet go in Carry
const BESIDE_M: float = 1.0                              # from the middle of the grave to where they lay the dead down beside it
const FADE_S: float = 0.3
const LET_GO_S: float = 0.25
const LIFTED_FROM_S: float = 1.25                        # of Lift: from here on it leaves the ground (or the bier)...
const LIFTED_AT_S: float = 2.35                          # ...and is up
const CROUCH_M: float = 0.45                             # how much lower his hips are when he takes it from the ground
const ROPE_Z: float = 0.42                               # the ropes lie under breast and knees
const ROPE_END: Array[Vector3] = [Vector3(0.30, 0.03, -0.80), Vector3(0.30, 0.03, 0.96)]
const ROPE_M: float = 0.011
const FIST: Vector3 = Vector3(0.083, -0.040, 0.0)        # from the wrist to what the fist holds, hand's own axes in the T-pose (left hand)

static var _rope_mat: Material


class Bearer:
	var body: Node3D
	var animator: ActorAnimator
	var skeleton: Skeleton3D
	var end: int
	var hands: BurialHands
	var clip: StringName = &""
	var stood: Transform3D                               # where he was when the clip began
	var firm: Vector2 = Vector2.ZERO                     # left, right
	var goal: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]


var head: Node3D
var feet: Node3D
var dead: WrappedDead

var _men: Array[Bearer] = []
var _from: Transform3D                                   # the dead when it was taken
var _raised_m: float = 0.0                               # so much higher than on the ground: on a bier
var _shown: Transform3D                                  # where it is in the pair's frame
var _was: Transform3D
var _fade_t: float = FADE_S
var _hung: float = 0.0
var _hung_was: float = 0.0
var _gone_s: float = -1.0                                # since they let go
var _ropes: Array[MeshInstance3D] = []


static func clip_of(act: StringName, end: End) -> StringName:
	return StringName("%s_%s" % [act, ENDS[end]])


## Where a bearer's CombatActor stands (his -Z is where he looks) when the act begins, the pair's frame being `frame`.
static func place(act: StringName, end: End, frame: Transform3D) -> Transform3D:
	var tracks: BurialTracks = BurialTracks.all()
	var clip: StringName = clip_of(act, end)
	var at: Vector3 = Vector3(tracks.value(clip, "place", 0.0, 0), 0.0, tracks.value(clip, "place", 0.0, 1))
	return frame * Transform3D(Basis(Vector3.UP, deg_to_rad(tracks.value(clip, "place", 0.0, 2)) + PI), at)


## Where the frame of the carry should end for an act that begins at `frame`: beside the grave for a Lower, `frame` itself for a Swing.
static func arrive(act: StringName, frame: Transform3D) -> Transform3D:
	return frame * Transform3D(Basis.IDENTITY, Vector3(-BESIDE_M, 0.0, 0.0)) if act == &"Lower" else frame


## The metres between the two bearers' origins when the act begins.
static func distance(act: StringName) -> float:
	return place(act, End.HEAD, Transform3D.IDENTITY).origin.distance_to(place(act, End.FEET, Transform3D.IDENTITY).origin)


func _init() -> void:
	process_priority = 100                               # after whoever moves the bearers and their clips


func take(head_bearer: Node3D, feet_bearer: Node3D, wrapped: WrappedDead) -> void:
	var one: CombatActor = head_bearer as CombatActor
	var other: CombatActor = feet_bearer as CombatActor
	if one == null or other == null or one.skeleton == null or other.skeleton == null or one.animator == null or other.animator == null:
		take_bodies(head_bearer, null, null, feet_bearer, null, null, wrapped)
	else:
		take_bodies(one, one.animator, one.skeleton, other, other.animator, other.skeleton, wrapped)


## The same for bodies that are no CombatActor.
func take_bodies(head_bearer: Node3D, head_animator: ActorAnimator, head_skeleton: Skeleton3D, feet_bearer: Node3D, feet_animator: ActorAnimator, feet_skeleton: Skeleton3D, wrapped: WrappedDead) -> void:
	_drop_all()
	head = head_bearer
	feet = feet_bearer
	dead = wrapped
	if dead == null or head_skeleton == null or feet_skeleton == null:
		return
	for end: int in range(2):
		var man: Bearer = Bearer.new()
		man.body = head if end == 0 else feet
		man.animator = head_animator if end == 0 else feet_animator
		man.skeleton = head_skeleton if end == 0 else feet_skeleton
		man.end = end
		man.hands = BurialHands.new()
		man.hands.name = "PairHands"
		man.hands.ask = _reach.bind(man)
		man.skeleton.add_child(man.hands)
		_men.append(man)
	_from = dead.global_transform
	_raised_m = maxf(_from.origin.y - _ground() - WrappedDead.RESTS_M, 0.0)
	_fade_t = FADE_S
	_gone_s = -1.0


## The bearers' hands are their own again; the dead stays where it is. At `release` call this and then `throw` it. In a lowering the ropes stay in
## their hands until the clip has drawn them up.
func let_go() -> void:
	if dead == null:
		return
	var gone: WrappedDead = dead
	head = null
	feet = null
	dead = null
	_gone_s = 0.0
	released.emit(gone)


func _exit_tree() -> void:
	_drop_all()


func _drop_all() -> void:
	for man: Bearer in _men:
		if is_instance_valid(man.hands):
			man.hands.queue_free()
	_men.clear()
	for rope: MeshInstance3D in _ropes:
		rope.queue_free()
	_ropes.clear()


func _ground() -> float:
	var y: float = 0.0
	for man: Bearer in _men:
		y += man.body.global_position.y / _men.size()
	return y


func _process(delta: float) -> void:
	_men = _men.filter(func(m: Bearer) -> bool: return is_instance_valid(m.body) and is_instance_valid(m.hands))
	if _men.is_empty():
		return
	if dead != null and is_instance_valid(dead) and _men.size() == 2:
		_carry(delta)
	elif _gone_s < 0.0:
		return
	else:
		_gone_s += delta
	_draw_ropes()
	if _gone_s > LET_GO_S and _ropes.is_empty():
		_drop_all()
		_gone_s = -1.0


func _carry(delta: float) -> void:
	var tracks: BurialTracks = BurialTracks.all()
	for man: Bearer in _men:
		var now: StringName = man.animator.current
		if now == man.clip:
			continue
		if man.end == 0 and man.clip != &"" and tracks.has(now, "dead"):
			_was = _shown
			_hung_was = _hung
			_fade_t = 0.0
		man.clip = now
		man.stood = man.body.global_transform * BurialTracks.moved(now, BurialTracks.time_of(man.animator)).affine_inverse()
	if not tracks.has(_men[0].clip, "dead") or not tracks.has(_men[1].clip, "dead"):
		return                                           # no clip of a pair (yet): it stays where it is
	for man: Bearer in _men:
		if tracks.has(man.clip, "root"):
			man.body.global_transform = man.stood * BurialTracks.moved(man.clip, BurialTracks.time_of(man.animator))
	var t: float = BurialTracks.time_of(_men[0].animator)
	var frame: Transform3D = _frame(t)
	var clip: StringName = _men[0].clip
	var lifting: bool = clip == clip_of(&"Lift", End.HEAD)
	var here: Transform3D = _sized(tracks.pose(clip, "dead", t), 0.0 if not lifting else _raised_m * (1.0 - smoothstep(LIFTED_FROM_S, LIFTED_AT_S, t)))
	if lifting and t < LIFTED_AT_S:
		here = (frame.affine_inverse() * _from).interpolate_with(here, smoothstep(LIFTED_FROM_S, LIFTED_AT_S - 0.3, t))
	_hung = tracks.value(clip, "dead", t, 7)
	_fade_t += delta
	if _fade_t < FADE_S:
		var share: float = smoothstep(0.0, 1.0, _fade_t / FADE_S)
		here = _was.interpolate_with(here, share)
		_hung = lerpf(_hung_was, _hung, share)
	_shown = here
	dead.global_transform = frame * here
	dead.sag = _hung
	for man: Bearer in _men:
		_aim(tracks, man)


## The pair's frame, from where the two stand and where the clip has each by now.
func _frame(t: float) -> Transform3D:
	var at: Array[Transform3D] = []
	for man: Bearer in _men:
		var own: Transform3D = place(StringName(String(man.clip).get_slice("_", 0)), man.end as End, Transform3D.IDENTITY) * BurialTracks.moved(man.clip, t)
		at.append(man.body.global_transform.orthonormalized() * own.affine_inverse())
	return at[0].interpolate_with(at[1], 0.5)


## The dead as men of their size carry it: each lifts his end as high as his own arms and legs have it, `more` metres added under both.
func _sized(lies: Transform3D, more: float) -> Transform3D:
	var over: float = maxf(lies.origin.y - WrappedDead.RESTS_M, 0.0)
	var up: Vector2 = Vector2(over * (_scale_of(_men[0]) - 1.0) + more, over * (_scale_of(_men[1]) - 1.0) + more)
	var a: float = WrappedDead.HOLD_HEAD[0].z
	var b: float = WrappedDead.HOLD_FEET[0].z
	var out: Transform3D = lies
	out.origin.y += lerpf(up.x, up.y, -a / (b - a))
	out.basis = Basis(Vector3.RIGHT, atan2(up.x - up.y, b - a)) * out.basis
	return out


func _scale_of(man: Bearer) -> float:
	return man.skeleton.global_transform.basis.get_scale().y


func _aim(tracks: BurialTracks, man: Bearer) -> void:
	var t: float = BurialTracks.time_of(man.animator)
	var to_him: Transform3D = man.skeleton.global_transform.affine_inverse() * dead.global_transform
	var holds: Array[Vector3] = WrappedDead.HOLD_HEAD if man.end == 0 else WrappedDead.HOLD_FEET
	var other: Vector3 = holds[dead.variant] - holds[0]
	for side: int in range(2):
		var name_of: String = "hand_l" if side == BurialHands.Hand.LEFT else "hand_r"
		var hand: Transform3D = tracks.pose(man.clip, name_of, t)
		hand.origin += Vector3(other.x * signf(hand.origin.x), other.y, other.z)
		var goal: Transform3D = to_him * hand
		man.goal[side] = Transform3D(goal.basis.orthonormalized(), goal.origin)
		man.firm[side] = tracks.value(man.clip, name_of, t, 7)


## Called by each bearer's BurialHands once a frame.
func _reach(_delta: float, man: Bearer) -> void:
	var share: float = 1.0 if _gone_s < 0.0 else 1.0 - clampf(_gone_s / LET_GO_S, 0.0, 1.0)
	for side: int in range(2):
		man.hands.want(side as BurialHands.Hand, man.goal[side], man.firm[side] * share)
		man.hands.feet[side] = BurialTracks.all().stays(man.clip, side, BurialTracks.time_of(man.animator), _scale_of(man)) if man.animator.current == man.clip else Vector3.ZERO
	if _raised_m > 0.01 and man.clip == clip_of(&"Lift", man.end as End):
		var sk: Skeleton3D = man.skeleton
		var pelvis: int = sk.find_bone(&"pelvis")
		var low: float = sk.get_bone_global_rest(pelvis).origin.y - sk.get_bone_global_pose(pelvis).origin.y
		man.hands.raised = _raised_m * clampf(low / CROUCH_M, 0.0, 1.0) * 0.85


# --- the two ropes of a lowering ---------------------------------------------------------------------------------------------

func _draw_ropes() -> void:
	var tracks: BurialTracks = BurialTracks.all()
	var lowering: bool = _men.size() == 2
	for man: Bearer in _men:
		lowering = lowering and tracks.has(man.animator.current, "rope")
	if not lowering:
		for rope: MeshInstance3D in _ropes:
			rope.queue_free()
		_ropes.clear()
		return
	if _ropes.is_empty():
		if _rope_mat == null:
			_rope_mat = load("res://assets/forged/materials/mat_shroud_cord.tres") as Material
		for i: int in range(2):
			var rope: MeshInstance3D = MeshInstance3D.new()
			rope.mesh = ArrayMesh.new()
			rope.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			rope.top_level = true
			add_child(rope)
			_ropes.append(rope)
	var t: float = BurialTracks.time_of(_men[0].animator)
	var frame: Transform3D = _frame(t)
	var lies: Transform3D = frame * (_shown if dead != null else tracks.pose(_men[0].clip, "dead", t))
	for i: int in range(2):
		_draw_rope(_ropes[i], _men[i], tracks, t, frame, lies)


func _draw_rope(rope: MeshInstance3D, man: Bearer, tracks: BurialTracks, t: float, frame: Transform3D, lies: Transform3D) -> void:
	var held: float = tracks.value(man.clip, "rope", t, 0)
	var drawn: float = tracks.value(man.clip, "rope", t, 1)
	var ends: Array[Vector3] = []
	for side: int in range(2):
		var m: float = 1.0 if side == BurialHands.Hand.LEFT else -1.0
		var bone: int = man.skeleton.find_bone(&"hand_l" if side == BurialHands.Hand.LEFT else &"hand_r")
		var fist: Vector3 = man.skeleton.global_transform * (man.hands.turn_of(man.skeleton, bone) * Vector3(FIST.x * m, FIST.y, 0.0))
		var out: Vector3 = ROPE_END[man.end]
		var ground: Vector3 = frame * Vector3(-BESIDE_M + out.x * m * (1.0 if man.end == 0 else -1.0), out.y, out.z)
		ends.append(ground.lerp(fist, held))
	var z: float = -ROPE_Z if man.end == 0 else ROPE_Z
	var x: float = 1.0 if man.end == 0 else -1.0             # his left is the dead's left or right
	var under: Array[Vector3] = []
	for p: Vector2 in [Vector2(0.21, 0.02), Vector2(0.19, -0.08), Vector2(0.10, -0.135), Vector2(0.0, -0.145), Vector2(-0.10, -0.135), Vector2(-0.19, -0.08), Vector2(-0.21, 0.02)]:
		under.append(lies * Vector3(p.x * x, p.y, z))
	for i: int in range(under.size()):                       # not taken up yet: they lie across the ground it will be laid on
		var flat: Vector3 = frame * Vector3(-BESIDE_M + (3 - i) * 0.085 * x, 0.012, z)
		under[i] = flat.lerp(under[i], held)
	var slack: float = 0.02 * (1.0 - held)
	var points: PackedVector3Array = _hanging(ends[0], under[0], slack)
	points.append_array(under)
	points.append_array(_hanging(under[-1], ends[1], slack))
	_tube(rope.mesh as ArrayMesh, _from_share(points, drawn))
	rope.global_transform = Transform3D.IDENTITY


static func _hanging(a: Vector3, b: Vector3, slack: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in range(6):
		var u: float = i / 6.0 if a.y >= b.y else (i + 1) / 6.0
		out.append(a.lerp(b, u) + Vector3.DOWN * slack * 4.0 * u * (1.0 - u))
	return out


## What is left of a line when `share` of it, from its beginning on, is gone.
static func _from_share(points: PackedVector3Array, share: float) -> PackedVector3Array:
	if share <= 0.0:
		return points
	var long: float = 0.0
	for i: int in range(1, points.size()):
		long += points[i].distance_to(points[i - 1])
	var cut: float = long * share
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in range(1, points.size()):
		var d: float = points[i].distance_to(points[i - 1])
		if cut < d:
			if out.is_empty():
				out.append(points[i - 1].lerp(points[i], cut / d))
			out.append(points[i])
		cut = maxf(cut - d, 0.0)
	return out


static func _tube(mesh: ArrayMesh, points: PackedVector3Array) -> void:
	mesh.clear_surfaces()
	if points.size() < 2:
		return
	const SIDES: int = 5
	var at: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var index: PackedInt32Array = PackedInt32Array()
	var long: float = 0.0
	for i: int in range(points.size()):
		var way: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side: Vector3 = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var up: Vector3 = side.cross(way)
		if i > 0:
			long += points[i].distance_to(points[i - 1])
		for k: int in range(SIDES + 1):
			var a: float = TAU * k / SIDES
			var n: Vector3 = side * cos(a) + up * sin(a)
			at.append(points[i] + n * ROPE_M)
			normals.append(n)
			uvs.append(Vector2(k / float(SIDES), long * 8.0))
			if i > 0 and k < SIDES:
				var b: int = (i - 1) * (SIDES + 1) + k
				index.append_array([b, b + SIDES + 1, b + 1, b + 1, b + SIDES + 1, b + SIDES + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _rope_mat)
