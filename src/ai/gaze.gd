class_name Gaze
extends SkeletonModifier3D
## Where somebody looks: eyes and head go to the player's face after the clip has set the pose. Who talks with the player keeps looking at
## them, with short glances aside, and the head goes with the words; who fights them watches them; who is passed gives them a look now and
## then, and a few never look away again. Eyes that look at nothing make the small jumps that living eyes make. The eyes are first, the head
## follows on a spring, and what the head leaves over the eyes take. A child of the skeleton of a CombatActor with a man's bones; the last
## modifier, so grips, leans and inertia are there before it. The bowed, the lying, the fleeing and the dead look at nobody.

const NODE_NAME: StringName = &"Gaze"
const NECK: StringName = &"neck_01"
const HEAD: StringName = &"Head"
const HEAD_TURN: NodePath = ^"HeadTurn"      # MournerHeadTurn has this head
const EYES: StringName = &"gaze"             # instance uniform of film_skin: x, y where the eyes look; z, w how light the irises are
const EYES_ABOVE_M: float = 0.07             # over the head bone
const EYE_HEIGHT_M: float = 1.6              # of a player without a camera
const STEP: float = 0.004                    # radians: a smaller turn of the eyes is not sent to the renderer
const REST: float = 0.0005                   # radians: the head is where the clip has it
const BLOCKED_S: float = 0.25                # with something between them, they try again after this
const FIGHTS: Array[Brain.S] = [Brain.S.ALERT, Brain.S.APPROACH, Brain.S.CIRCLE, Brain.S.WINDUP, Brain.S.ACTIVE, Brain.S.RECOVER, Brain.S.BLOCK,
		Brain.S.RETREAT, Brain.S.FEINT]

enum Why { NOTHING, PASSING, TALK, FIGHT }

static var _made: int = 0

var tuning: GazeTuning
var why: Why = Why.NOTHING                   # what they look at the player for
var turned: Vector2 = Vector2.ZERO           # radians the head is off its clip: to the person's left, up
var eyes: Vector2 = Vector2.ZERO             # the same of the eyes in the head

var _host: CombatActor
var _clip: Dictionary[int, Transform3D] = {}   # neck and head as the clip has them, in the skeleton's space, while they are turned off it
var _neck: int = -1
var _head: int = -1
var _face: Vector3 = Vector3.ZERO            # out of the face, in the head bone's space
var _speed: Vector2 = Vector2.ZERO
var _point: Vector3 = Vector3.INF            # looked at, in the world
var _look_left_s: float = 0.0
var _away_left_s: float = 0.0
var _aside_in_s: float = 0.0
var _aside_left_s: float = 0.0
var _aside: Vector2 = Vector2.ZERO
var _idle: Vector2 = Vector2.ZERO
var _idle_left_s: float = 0.0
var _starer: bool = false
var _nod: float = 0.0
var _said_s: float = 0.0
var _sent: Vector2 = Vector2.ZERO
var _skin: MeshInstance3D = null
var _light: Vector2 = Vector2.ZERO           # 1 for a light iris: of the right eye (or both, on a body without a marked left one), of the left
var _moves: FaceMoves = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()     # its own: a look never moves the dice of the game


## Null for a body without a man's neck and head.
static func mount(host: CombatActor) -> Gaze:
	if host.skeleton == null:
		return null
	var out: Gaze = Gaze.new()
	out.name = NODE_NAME
	out.tuning = GazeTuning.load_default()
	out._host = host
	out._neck = host.skeleton.find_bone(NECK)
	out._head = host.skeleton.find_bone(HEAD)
	if out._neck < 0 or host.skeleton.get_bone_parent(out._head) != out._neck:
		out.free()
		return null
	out._rng.seed = hash([NODE_NAME, _made])
	_made += 1
	out._away_left_s = out._rng.randf_range(0.0, out.tuning.away_min_s)
	out._moves = FaceMoves.of(host)
	out._skin = out._moves.skin() if out._moves != null else null
	out.belongs_to(host.actor_id)
	out.active = false
	host.skeleton.add_child(out)
	for n: Node in host.skeleton.get_children():
		var mount_of: ZoneMount = n as ZoneMount
		if mount_of != null and (mount_of.bone_name == String(NECK) or mount_of.bone_name == String(HEAD)):
			mount_of.gaze = out
	return out


## Whose body this is: who stares and whose irises are light goes by the id. A body built ahead has none before it wakes, and is told then.
func belongs_to(id: StringName) -> void:
	_starer = tuning.starer_every > 0 and hash(String(id)) % tuning.starer_every == 0
	var light: Vector2 = tuning.light_of(id)
	if light != _light:
		_light = light
		_show()


## Where the clip has the bone while a look turns it off that (world), else `now`. Blows are judged there: a look is seen, it moves nobody
## out of a blade's way, so fights are what they are without it.
func unturned(bone: int, now: Transform3D) -> Transform3D:
	return get_skeleton().global_transform * _clip[bone] if _clip.has(bone) else now


static func of(host: CombatActor) -> Gaze:
	return host.skeleton.get_node_or_null(NodePath(NODE_NAME)) as Gaze if host.skeleton != null else null


func _process(delta: float) -> void:
	think(delta)


## Whom they look at from here on; the head and the eyes follow when the skeleton is posed.
func think(delta: float) -> void:
	active = _can_look()
	if not active:
		_let_go()
		return
	var player: Node3D = _host.target()
	_look_left_s -= delta
	_away_left_s -= delta
	why = _reason(player)
	_point = _face_of(player) if why != Why.NOTHING else Vector3.INF
	if why == Why.TALK:
		_glance_aside(delta)
	else:
		_aside_left_s = 0.0
	_idle_left_s -= delta
	if _idle_left_s <= 0.0:
		_idle_left_s = _rng.randf_range(tuning.idle_min_s, tuning.idle_max_s)
		_idle = Vector2(_rng.randfn(0.0, 0.5), _rng.randfn(0.0, 0.5)).limit_length(1.0) * _rad(tuning.idle_deg)


func _can_look() -> bool:
	if _host.dormant or _host.body != CombatActor.Body.LIVE or not _host.is_visible_in_tree() or get_skeleton().has_node(HEAD_TURN):
		return false
	var camera: Camera3D = _host.get_viewport().get_camera_3d()
	return camera == null or camera.global_position.distance_to(_host.global_position) < tuning.seen_under_m


func _reason(player: Node3D) -> Why:
	if player == null or _host.brain == null:
		return Why.NOTHING
	var state: Brain.S = _host.brain.state
	var villager: VillagerBrain = _host.brain as VillagerBrain
	if state == Brain.S.FLEE or state == Brain.S.COWER or state == Brain.S.DISABLED:
		return Why.NOTHING
	if villager != null and (villager.talking or villager.heed_left_s > 0.0):
		return Why.TALK
	var way: Vector3 = player.global_position - _host.global_position
	var far: float = Vector2(way.x, way.z).length()
	if villager == null or villager.provoked:
		return Why.FIGHT if state in FIGHTS and far < tuning.fight_m else Why.NOTHING
	if far > tuning.notice_m or absf(way.y) > tuning.same_floor_m or _host.facing_error_deg(player.global_position) > tuning.behind_deg:
		_look_left_s = minf(_look_left_s, 0.0)
		return Why.NOTHING
	if _look_left_s > 0.0 or why == Why.PASSING and _starer:
		return Why.PASSING
	if why == Why.PASSING:
		_away_left_s = _rng.randf_range(tuning.away_min_s, tuning.away_max_s)
		return Why.NOTHING
	if _away_left_s > 0.0:
		return Why.NOTHING
	if not _in_sight(_face_of(player)):
		_away_left_s = BLOCKED_S
		return Why.NOTHING
	_look_left_s = _rng.randf_range(tuning.look_min_s, tuning.look_max_s)
	return Why.PASSING


func _in_sight(at: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(_eyes_at(), at, Layers.WORLD | Layers.DOOR | Layers.SIGHT)
	return _host.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _glance_aside(delta: float) -> void:
	_aside_left_s -= delta
	_aside_in_s -= delta
	if _aside_in_s > 0.0:
		return
	_aside_in_s = _rng.randf_range(tuning.aside_min_s, tuning.aside_max_s)
	if _starer:
		return
	_aside_left_s = tuning.aside_s * _rng.randf_range(0.6, 1.4)
	_aside = Vector2((1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(0.6, 1.0), _rng.randf_range(-1.0, 0.4)) * _rad(tuning.aside_deg)


static func _face_of(player: Node3D) -> Vector3:
	var p: Player = player as Player
	return p.camera.global_position if p != null and p.camera != null else player.global_position + Vector3.UP * EYE_HEIGHT_M


func _eyes_at() -> Vector3:
	return get_skeleton().global_transform * get_skeleton().get_bone_global_pose(_head).origin + Vector3.UP * EYES_ABOVE_M


func _let_go() -> void:
	_clip.clear()
	why = Why.NOTHING
	turned = Vector2.ZERO
	_speed = Vector2.ZERO
	eyes = Vector2.ZERO
	_send()


func _process_modification_with_delta(delta: float) -> void:
	turn(delta)


## One step of head and eyes on the pose that the skeleton has now.
func turn(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	var into: Basis = sk.global_transform.basis.orthonormalized().inverse()
	var up: Vector3 = into * Vector3.UP
	var front: Vector3 = into * _host.forward()
	var left: Vector3 = up.cross(front)
	if _face == Vector3.ZERO:
		_face = sk.get_bone_global_rest(_head).basis.orthonormalized().inverse() * front
	var neck: Basis = sk.get_bone_global_pose(_neck).basis.orthonormalized()
	var head: Basis = sk.get_bone_global_pose(_head).basis.orthonormalized()
	var clip: Vector2 = _angles(head * _face, up, front, left)
	var bowed: bool = clip.y < -deg_to_rad(tuning.bowed_deg) or (sk.get_bone_global_rest(_head).basis.orthonormalized().inverse() * up).dot(head.inverse() * up) \
			< cos(deg_to_rad(tuning.bowed_deg))
	var looks: bool = _point.is_finite() and not bowed
	var to: Vector2 = clip
	var want: Vector2 = Vector2.ZERO
	if looks:
		to = _angles((into * (_point - _eyes_at())).normalized(), up, front, left)
		var most: Vector2 = Vector2(clampf(to.x, -deg_to_rad(tuning.head_yaw_deg), deg_to_rad(tuning.head_yaw_deg)),
				clampf(to.y, -deg_to_rad(tuning.head_down_deg), deg_to_rad(tuning.head_up_deg)))
		want = (most - clip) * (tuning.fight_share if why == Why.FIGHT else tuning.head_share)
	want += _with_words(delta)
	var was: float = turned.distance_to(want)
	_follow(want, tuning.fight_rate if why == Why.FIGHT else tuning.head_rate, delta)
	if was > deg_to_rad(tuning.blink_from_deg) and _speed.length() < 0.6 and _moves != null and why != Why.FIGHT:
		_moves.act(FaceMoves.Move.BLINK, _moves.tuning.blink_close_s)
	_look(clip, to, looks, delta)
	_clip.clear()
	if turned.length() < REST:
		return
	_clip[_neck] = sk.get_bone_global_pose(_neck)
	_clip[_head] = sk.get_bone_global_pose(_head)
	var way: Vector3 = Basis(up, clip.x + turned.x) * left
	var whole: Quaternion = (Basis(way, -turned.y) * Basis(up, turned.x)).get_rotation_quaternion()
	var part: Basis = Basis(Quaternion.IDENTITY.slerp(whole, tuning.neck_share)) * neck
	var parent: int = sk.get_bone_parent(_neck)
	var below: Basis = sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(_neck, (below.inverse() * part).get_rotation_quaternion())
	sk.set_bone_pose_rotation(_head, (part.inverse() * Basis(whole) * head).get_rotation_quaternion())


## To the left of `front` and up from the level, in radians.
static func _angles(d: Vector3, up: Vector3, front: Vector3, left: Vector3) -> Vector2:
	return Vector2(atan2(d.dot(left), d.dot(front)), asin(clampf(d.dot(up), -1.0, 1.0)))


static func _rad(degrees: Vector2) -> Vector2:
	return degrees * (PI / 180.0)


## A spring that comes to rest without swinging past.
func _follow(want: Vector2, rate: float, delta: float) -> void:
	var off: Vector2 = turned - want
	var fades: float = exp(-rate * delta)
	var step: Vector2 = (_speed + off * rate) * delta
	_speed = (_speed - step * rate) * fades
	turned = want + (off + step) * fades


## The head nods with an open mouth and is never quite still while they speak.
func _with_words(delta: float) -> Vector2:
	var loud: float = _moves.open_mouth() if _moves != null else 0.0
	_nod = lerpf(_nod, loud, 1.0 - exp(-9.0 * delta))
	_said_s = minf(_said_s + delta, 1.0) if _moves != null and _moves.is_speaking() else maxf(_said_s - delta, 0.0)
	if _said_s <= 0.0:
		return Vector2.ZERO
	var t: float = Time.get_ticks_msec() * 0.001 + float(_rng.seed % 97)
	var sway: Vector2 = Vector2(sin(t * 1.3) + 0.5 * sin(t * 2.9), 0.6 * sin(t * 1.7 + 1.0)) * deg_to_rad(tuning.sway_deg) * 0.67
	return (sway + Vector2(0.0, -_nod * deg_to_rad(tuning.nod_deg))) * _said_s


func _look(clip: Vector2, to: Vector2, looks: bool, delta: float) -> void:
	if _skin == null:
		return
	var want: Vector2 = _idle
	if looks:
		want = _aside if _aside_left_s > 0.0 else to - clip - turned + _idle * 0.12
	var most: Vector2 = _rad(Vector2(tuning.eyes_yaw_deg, tuning.eyes_pitch_deg))
	eyes = eyes.lerp(want.clamp(-most, most), 1.0 - exp(-tuning.eyes_rate * delta))
	_send()


func _send() -> void:
	if _skin != null and is_instance_valid(_skin) and (_sent.distance_to(eyes) > STEP or eyes == Vector2.ZERO and _sent != Vector2.ZERO):
		_sent = eyes
		_show()


func _show() -> void:
	if _skin != null:
		_skin.set_instance_shader_parameter(EYES, Vector4(eyes.x, eyes.y, _light.x, _light.y))
