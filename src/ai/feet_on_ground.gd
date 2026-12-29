class_name FeetOnGround
extends SkeletonModifier3D
## The feet of people on slopes and steps (P3-170). A clip is made for level ground: on a slope one foot sinks in and the other hangs over it.
## Here each foot goes to the height of the ground under it, the hips go down only as far as the lower leg can't reach, the other knee
## bends and the sole lies with the slope. Many clips of the bought library also stand 4 to 5 cm under the floor, on level ground too: who
## isn't fighting is raised until the soles lie on it, and in some of them one foot hangs: who stands sets it down.
## What goes up or down as a whole is the model itself (`carry`), so blows, wounds and cuts find the body where it is seen; only the legs are bent here.
## A child of the skeleton of a CombatActor with a man's legs, before the modifiers of cloth and look. Only near the camera, only who stands.

const NODE_NAME: StringName = &"FeetOnGround"
const PELVIS: StringName = &"pelvis"
const SIDES: Array[String] = ["l", "r"]
const LEAST_M: float = 0.004                 # a foot nearer than this to its place stays where the clip has it
const RAY_UP_M: float = 0.45
const STRAIGHT: float = 0.998                # of the leg's length: a knee never locks
const LET_GO_MPS: float = 0.3                # a body that is no longer looked after goes back to its place

var tuning: FeetOnGroundTuning
var lifts: PackedFloat32Array = [0.0, 0.0]   # metres each foot is moved up, as shown
var hips: float = 0.0                        # metres the body goes down for the slope (never up)
var rise: float = 0.0                        # metres it is raised, because its clip stands under the floor
var carried: float = 0.0                     # both together, as the model stands now
var ground: Callable = _ground_under         # at (world) -> Vector4: normal and height of the ground there; w INF for none (tests give their own)

var _host: CombatActor
var _model: Node3D
var _put_y: float = 0.0                      # where `carry` left the model
var _pelvis: int = -1
var _bones: Array[PackedInt32Array] = []     # thigh, calf, foot of each side
var _balls: PackedInt32Array = []            # the balls of the feet, -1 without one
var _rest_balls: float = 0.0
var _tilts: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _rest_hips: float = 0.0
var _rest_feet: float = 0.0
var _query: PhysicsRayQueryParameters3D
var _skirt: SkirtBend
var _long: bool = false                      # in a smock or gown down to the knees


## Null for a body without a man's legs.
static func mount(host: CombatActor) -> FeetOnGround:
	if host.skeleton == null:
		return null
	var sk: Skeleton3D = host.skeleton
	var out: FeetOnGround = FeetOnGround.new()
	out.name = NODE_NAME
	out._pelvis = sk.find_bone(PELVIS)
	for side: String in SIDES:
		out._bones.append(PackedInt32Array([sk.find_bone("thigh_" + side), sk.find_bone("calf_" + side), sk.find_bone("foot_" + side)]))
		out._balls.append(sk.find_bone("ball_" + side))
	if out._pelvis < 0 or out._bones[0].has(-1) or out._bones[1].has(-1):
		out.free()
		return null
	out.tuning = FeetOnGroundTuning.load_default()
	out._host = host
	out._model = host.model_root if host.model_root != null else host.skeleton
	out._skirt = host.get_node_or_null(NodePath(SkirtBend.NODE_NAME)) as SkirtBend
	out._long = out._skirt != null and out._skirt.is_long()
	out.active = false
	sk.add_child(out)
	return out


static func of(host: CombatActor) -> FeetOnGround:
	return host.skeleton.get_node_or_null(NodePath(NODE_NAME)) as FeetOnGround if host.skeleton != null else null


func _process(_delta: float) -> void:
	active = _can_stand()
	if not active:
		_let_go()


func _physics_process(delta: float) -> void:
	carry(delta)


## Moves the model by what `stand` found. Whoever falls, sinks or rises is put in place by the CombatActor: then it is not ours any more.
func carry(delta: float) -> void:
	if carried != 0.0 and absf(_model.position.y - _put_y) > 0.0001:
		carried = 0.0
	var to: float = rise + hips if active else move_toward(carried, 0.0, LET_GO_MPS * delta)
	if to == carried:
		return
	_model.position.y += (to - carried) / maxf(_host.global_basis.get_scale().y, 0.001)
	_put_y = _model.position.y
	carried = to


func _can_stand() -> bool:
	if _host.dormant or _host.body != CombatActor.Body.LIVE or not _host.is_visible_in_tree():
		return false
	var camera: Camera3D = _host.get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_to(_host.global_position) < tuning.seen_under_m


func _let_go() -> void:
	lifts[0] = 0.0
	lifts[1] = 0.0
	hips = 0.0
	rise = 0.0
	_tilts[0] = Vector3.UP
	_tilts[1] = Vector3.UP


func _process_modification_with_delta(delta: float) -> void:
	stand(delta)


## One step on the pose that the skeleton has now.
func stand(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	var to_world: Transform3D = sk.global_transform
	var size: float = to_world.basis.get_scale().y
	var up: Vector3 = (to_world.basis.inverse() * Vector3.UP).normalized()
	if _rest_hips == 0.0:
		_rest_hips = sk.get_bone_global_rest(_pelvis).origin.dot(up)
		_rest_feet = sk.get_bone_global_rest(_bones[0][2]).origin.dot(up)
		_rest_balls = sk.get_bone_global_rest(_balls[0]).origin.dot(up) if _balls[0] >= 0 else 0.0
	var sole: float = _host.global_position.y
	var pelvis: Transform3D = sk.get_bone_global_pose(_pelvis)
	var stands: float = smoothstep(tuning.stands_from, tuning.stands_at, pelvis.origin.dot(up) / _rest_hips)
	var follow: float = 1.0 - exp(-tuning.feet_rate * delta)
	var offs: PackedFloat32Array = [0.0, 0.0]
	var level: bool = true
	for i: int in range(2):
		var foot: Vector3 = sk.get_bone_global_pose(_bones[i][2]).origin
		var under: Vector4 = ground.call(to_world * foot, sole) if stands > 0.0 else Vector4(0.0, 1.0, 0.0, INF)
		var off: float = under.w - sole
		if off > tuning.up_m or off < -tuning.down_m:              # a ledge, a bench, no ground: as on the level
			off = 0.0
			under = Vector4(0.0, 1.0, 0.0, 0.0)
		offs[i] = off * stands
		level = level and absf(off) < tuning.level_m
		_tilts[i] = _tilts[i].lerp(Vector3(under.x, under.y, under.z), follow).normalized()
	var lows: Array[float] = [_low(sk, 0, up) * size, _low(sk, 1, up) * size]
	var calm: bool = not _host.is_fighting()
	var still: float = stands * (1.0 - smoothstep(tuning.still_mps, tuning.still_mps * 3.0, _host.velocity.length())) if calm else 0.0
	for i: int in range(2):
		var hangs: float = lows[i] + rise
		hangs = hangs if hangs > tuning.hangs_from_m and hangs < tuning.hangs_most_m else 0.0
		lifts[i] = lerpf(lifts[i], (0.0 if level else offs[i]) - hangs * still, follow)
	var down: float = minf(_short_by(sk, 0, up, size), _short_by(sk, 1, up, size)) * (tuning.long_hips if _long else 1.0)
	hips = lerpf(hips, down, 1.0 - exp(-tuning.hips_rate * delta))
	var under_by: float = clampf(-minf(lows[0], lows[1]) - tuning.rise_from_m, 0.0, tuning.rise_most_m) * stands if calm else 0.0
	rise = lerpf(rise, under_by, 1.0 - exp(-tuning.rise_rate * delta))
	if maxf(maxf(absf(lifts[0]), absf(lifts[1])), -hips) < LEAST_M:
		return
	if _skirt != null:
		_skirt.keep_level()
	var legs: Array[Transform3D] = []
	for i: int in range(2):
		for bone: int in _bones[i]:
			legs.append(sk.get_bone_global_pose(bone))
	var into: Basis = to_world.basis.orthonormalized().inverse()
	for i: int in range(2):
		_leg(sk, i, legs[i * 3], legs[i * 3 + 1], legs[i * 3 + 2], up, size, into)


## How high the lowest point of one sole is over the clip's floor (skeleton units): 0 where the foot lies as at rest.
func _low(sk: Skeleton3D, side: int, up: Vector3) -> float:
	var ankle: float = sk.get_bone_global_pose(_bones[side][2]).origin.dot(up) - _rest_feet
	return minf(ankle, sk.get_bone_global_pose(_balls[side]).origin.dot(up) - _rest_balls) if _balls[side] >= 0 else ankle


## How far the hips must go down (negative metres) for this leg to reach its ground: people on a slope stretch the lower leg first.
func _short_by(sk: Skeleton3D, side: int, up: Vector3, size: float) -> float:
	var hip: Vector3 = sk.get_bone_global_pose(_bones[side][0]).origin
	var foot: Vector3 = sk.get_bone_global_pose(_bones[side][2]).origin
	var knee: Vector3 = sk.get_bone_global_pose(_bones[side][1]).origin
	var way: Vector3 = hip - foot - up * (lifts[side] / size)
	var leg: float = hip.distance_to(knee) + knee.distance_to(foot)
	leg *= clampf(hip.distance_to(foot) / leg, tuning.reach, STRAIGHT)              # a leg that is straighter in the clip may stay so
	var high: float = way.dot(up)
	var aside: float = (way - up * high).length()
	return minf(sqrt(maxf(leg * leg - aside * aside, 0.0)) - high, 0.0) * size * _stands_on(foot, up, size)


## 1 for a foot on the ground, 0 for one in the air.
func _stands_on(foot: Vector3, up: Vector3, size: float) -> float:
	return 1.0 - smoothstep(tuning.lifted_from_m, tuning.lifted_m, (foot.dot(up) - _rest_feet) * size)


## Bends one leg so that its foot stands `lifts[side]` higher than in the clip, under a body that `carry` has moved.
func _leg(sk: Skeleton3D, side: int, thigh: Transform3D, calf: Transform3D, foot: Transform3D, up: Vector3, size: float, into: Basis) -> void:
	var hip: Vector3 = thigh.origin
	var ankle: Vector3 = foot.origin + up * ((lifts[side] + rise - carried) / size)
	if _long:
		ankle = _spare_skirt(hip, ankle, thigh.origin.distance_to(foot.origin) - tuning.long_bends_m / size, up)
	var upper: float = thigh.origin.distance_to(calf.origin)
	var lower: float = calf.origin.distance_to(foot.origin)
	var ahead: Vector3 = into * _host.forward()
	var more: float = smoothstep(0.0, tuning.bends_m, maxf(thigh.origin.distance_to(foot.origin) - ankle.distance_to(hip), 0.0) * size)
	if more > 0.0:                                                  # a leg that bends more than in the clip comes in under the body: spread wide its
		var aside: Vector3 = up.cross(ahead).normalized()           # knee would come through a skirt
		var in_by: Vector3 = aside * (hip - ankle).dot(aside) * tuning.comes_in * more
		var normal: Vector3 = into * _tilts[side]
		ankle += in_by - up * (normal.dot(in_by) / maxf(normal.dot(up), 0.5))
	var way: Vector3 = ankle - hip
	var far: float = clampf(way.length(), absf(upper - lower) + 0.001, (upper + lower) * STRAIGHT)
	way = way.normalized()
	ankle = hip + way * far
	var was: Vector3 = (foot.origin - thigh.origin).normalized()
	var out: Vector3 = calf.origin - thigh.origin
	out -= was * out.dot(was)                                       # where the clip's knee points
	if out.length() < upper * 0.02:
		out = into * _host.forward()
	out = (out - way * out.dot(way)).normalized()
	out = out.slerp((ahead - way * ahead.dot(way)).normalized(), tuning.knees_ahead * more)
	var along: float = (upper * upper + far * far - lower * lower) / (2.0 * far)
	var knee: Vector3 = hip + way * along + out * sqrt(maxf(upper * upper - along * along, 0.0))
	var turn: Quaternion = Quaternion((calf.origin - thigh.origin).normalized(), (knee - hip).normalized())
	sk.set_bone_global_pose(_bones[side][0], Transform3D(Basis(turn) * thigh.basis, hip))
	turn = Quaternion((foot.origin - calf.origin).normalized(), (ankle - knee).normalized())
	sk.set_bone_global_pose(_bones[side][1], Transform3D(Basis(turn) * calf.basis, knee))
	sk.set_bone_global_pose(_bones[side][2], Transform3D(Basis(_tilt(into * _tilts[side], up, _stands_on(foot.origin, up, size))) * foot.basis, ankle))


## No shape of a long skirt was simulated for a stance with one foot uphill, and a knee that bends far comes through it: there the foot
## goes up only until the leg is `least` long, and sinks in a little for the rest.
func _spare_skirt(hip: Vector3, ankle: Vector3, least: float, up: Vector3) -> Vector3:
	var way: Vector3 = hip - ankle
	var high: float = way.dot(up)
	var aside: float = (way - up * high).length()
	return ankle - up * maxf(sqrt(maxf(least * least - aside * aside, 0.0)) - high, 0.0)


func _tilt(normal: Vector3, up: Vector3, share: float) -> Quaternion:
	var most: float = deg_to_rad(tuning.tilt_most_deg)
	var angle: float = up.angle_to(normal)
	if angle < 0.001:
		return Quaternion.IDENTITY
	return Quaternion(up.cross(normal).normalized(), minf(angle, most) * share)


func _ground_under(at: Vector3, sole: float) -> Vector4:
	if _query == null:
		_query = PhysicsRayQueryParameters3D.new()
		_query.collision_mask = Layers.WORLD
		_query.exclude = [_host.get_rid()]
	_query.from = Vector3(at.x, sole + RAY_UP_M, at.z)
	_query.to = Vector3(at.x, sole - tuning.down_m - 0.02, at.z)
	var hit: Dictionary = _host.get_world_3d().direct_space_state.intersect_ray(_query)
	if hit.is_empty():
		return Vector4(0.0, 1.0, 0.0, INF)
	var normal: Vector3 = hit["normal"]
	var place: Vector3 = hit["position"]
	return Vector4(normal.x, normal.y, normal.z, place.y)
