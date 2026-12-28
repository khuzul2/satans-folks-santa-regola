class_name FaceMoves
extends Node
## A face that moves: the blend shapes fear, pain, scream, blink and snarl of a film-quality body (tools/forge/people/face.py). It blinks, is
## afraid while its brain flees or cowers, screams now and then on the run, bares its teeth with a blow of its own, winces under another's,
## screams under a heavy one, and goes slack in death. Only the scream is in every face: the dead have no fear and never blink, and who has no
## snarl shows a part of the pain instead, which draws the same muscles.
## Where the detailed mesh has the shapes of speech too, the lips move with what TalkVoice lets the body say (MouthTrack).
## A child of the actor, made only for a body with the shapes. Beyond `tuning.seen_under_m` from the camera the face is still and costs nothing
## on the graphics card. The mesh a wounded body wears keeps the shapes (MeshSlicer.with_rest); once a limb is cut off it stops for good.

enum Move { FEAR, PAIN, SCREAM, BLINK, SNARL }

const NODE_NAME: StringName = &"FaceMoves"
const NAMES: Array[StringName] = [&"fear", &"pain", &"scream", &"blink", &"snarl"]     # by Move
const SPEECH: Array[StringName] = [&"say_open", &"say_wide", &"say_round"]    # as in MouthTrack; the light mesh has none
const STRIKES: Array[Brain.S] = [Brain.S.WINDUP, Brain.S.ACTIVE]
const FIGHTS: Array[Brain.S] = [Brain.S.APPROACH, Brain.S.CIRCLE, Brain.S.RECOVER, Brain.S.BLOCK, Brain.S.RETREAT, Brain.S.FEINT]
const STEP: float = 0.004                  # a smaller change is not sent to the renderer
const LIDS_IN_PAIN: float = 0.6            # share of a blink that pain has done already

static var _made: int = 0

var tuning: FaceMovesTuning
var _host: Node3D
var _body: MeshInstance3D
var _mesh: Mesh
var _shapes: PackedInt32Array = [-1, -1, -1, -1, -1]
var _now: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var _sent: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var _want: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var _grim: float = 0.3                     # of the snarl between two blows: each has their own
var _lips: PackedInt32Array = [-1, -1, -1]
var _mouth: Vector3 = Vector3.ZERO         # of speech, now
var _mouth_sent: Vector3 = Vector3.ZERO
var _line: TalkVoice.Said = null           # what they are saying
var _track: MouthTrack = null
var _left: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0]       # seconds a move that was asked for still holds
var _next_blink_s: float = 1.0
var _blink_t: float = -1.0                 # into the blink, -1: none
var _open_s: float = 0.0                   # seconds more without a blink
var _next_cry_s: float = 0.0
var _dead: bool = false
var _seen: bool = true
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Null for a body whose mesh has no face: it costs nothing.
static func mount(host: Node3D, model: Node) -> FaceMoves:
	if model == null:
		return null
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin == null or body.find_blend_shape_by_name(NAMES[Move.SCREAM]) < 0:
			continue
		var out: FaceMoves = FaceMoves.new()
		out.name = NODE_NAME
		out.tuning = FaceMovesTuning.load_default()
		out._host = host
		out._body = body
		out._made_as(_made)
		_made += 1
		host.add_child(out)
		var actor: CombatActor = host as CombatActor
		if actor != null:
			actor.damaged.connect(out._on_damaged)
			actor.died.connect(out._on_died)
		return out
	return null


## True once the body wears a mesh without the shapes (or is gone): nothing is read or written any more.
func is_stopped() -> bool:
	return not is_processing()


## Holds a move for `seconds`: what a scene or a test asks of the face.
func act(move: Move, seconds: float) -> void:
	_left[move] = maxf(_left[move], seconds)


## The face of a body; null when it does not move.
static func of(host: Node3D) -> FaceMoves:
	return host.get_node_or_null(NodePath(NODE_NAME)) as FaceMoves


func skin() -> MeshInstance3D:
	return _body


func is_speaking() -> bool:
	return _line != null


## How far the words open the mouth now, 0 to 1.
func open_mouth() -> float:
	return _mouth.x


## No blink for `seconds`: the lids open at once and stay so.
func keep_open(seconds: float) -> void:
	_open_s = maxf(_open_s, seconds)


## How far a move shows. One tightens faster than another lets go; together they never add up to more than one whole face, or the inside of the
## mouth would come through the lip. A face in pain has its lids half shut already.
func weight(move: Move) -> float:
	var share: float = 1.0 / maxf(_now[Move.FEAR] + _now[Move.PAIN] + _now[Move.SCREAM] + _now[Move.SNARL], 1.0)
	if move == Move.BLINK:
		return _now[move] * (1.0 - LIDS_IN_PAIN * _now[Move.PAIN] * share)
	return _now[move] * share


func _made_as(serial: int) -> void:
	_rng.seed = hash(serial)                   # its own: a blink never moves the dice of the game
	_next_blink_s = _rng.randf_range(0.2, tuning.blink_every_max_s)
	_grim = _rng.randf_range(tuning.grim_min, tuning.grim_max)


func _process(delta: float) -> void:
	if not is_instance_valid(_body):
		set_process(false)
		return
	if _body.mesh != _mesh and not _take_mesh():
		set_process(false)
		return
	var seen: bool = _is_seen()
	if not seen:
		if _seen:
			_still()
		_seen = false
		return
	_seen = true
	advance(delta)


func _is_seen() -> bool:
	if not _body.is_visible_in_tree():
		return false
	var camera: Camera3D = _body.get_viewport().get_camera_3d()
	return camera == null or camera.global_position.distance_to(_host.global_position) < tuning.seen_under_m


## One step of the face, `delta` seconds long.
func advance(delta: float) -> void:
	_feel(delta)
	for m: int in [Move.FEAR, Move.PAIN, Move.SCREAM, Move.SNARL]:
		var time: float = tuning.rise_s if _want[m] > _now[m] else tuning.fall_s
		_now[m] = lerpf(_now[m], _want[m], 1.0 - exp(-delta / maxf(time, 0.001)))
	_now[Move.BLINK] = _blink(delta)
	for m: int in range(NAMES.size()):
		if _shapes[m] < 0:
			continue
		var on: float = weight(m as Move)
		if m == Move.PAIN and _shapes[Move.SNARL] < 0:
			on += weight(Move.SNARL) * tuning.snarl_as_pain
		if absf(on - _sent[m]) > STEP or (on < STEP and _sent[m] != 0.0):
			_sent[m] = on if on >= STEP else 0.0
			_body.set_blend_shape_value(_shapes[m], _sent[m])
	_speak()


## The lips follow the recording a little ahead of the sound, as a mouth does; a face in fear or pain leaves them less room.
func _speak() -> void:
	var voice: TalkVoice = TalkVoice.current()
	if _lips[0] < 0 or voice == null or voice.speaking == null or voice.speaker() != _host:
		_line = null
		if _mouth != Vector3.ZERO:
			_mouth = Vector3.ZERO
			_send_mouth()
		return
	if _line != voice.speaking:
		_line = voice.speaking
		_track = MouthTrack.of(_line.stream)
	_mouth = _track.at(voice.heard_s() + tuning.lips_ahead_s) * (1.0 - minf(weight(Move.FEAR) * 0.4 + weight(Move.PAIN) * 0.7 + weight(Move.SNARL) * 0.5 + weight(Move.SCREAM), 1.0)) if _track != null else Vector3.ZERO
	_send_mouth()


func _send_mouth() -> void:
	for i: int in range(SPEECH.size()):
		if _lips[i] >= 0 and (absf(_mouth[i] - _mouth_sent[i]) > STEP or _mouth[i] == 0.0 and _mouth_sent[i] != 0.0):
			_mouth_sent[i] = _mouth[i]
			_body.set_blend_shape_value(_lips[i], _mouth[i])


## What the face wants to show. The mouth is one: a scream takes the place of pain, pain that of fear.
func _feel(delta: float) -> void:
	for m: int in range(_left.size()):
		_left[m] = maxf(_left[m] - delta, 0.0)
	if _dead:
		_want[Move.FEAR] = 0.0
		_want[Move.PAIN] = 0.0
		_want[Move.SNARL] = 0.0
		_want[Move.SCREAM] = 1.0 if _left[Move.SCREAM] > 0.0 else tuning.dead_mouth
		return
	var actor: CombatActor = _host as CombatActor
	var afraid: bool = _left[Move.FEAR] > 0.0
	if actor != null and actor.brain != null and actor.is_alive() and actor.brain.state in [Brain.S.FLEE, Brain.S.COWER]:
		afraid = true
		_next_cry_s -= delta
		if _next_cry_s <= 0.0:
			_next_cry_s = _rng.randf_range(tuning.cry_every_min_s, tuning.cry_every_max_s)
			act(Move.SCREAM, tuning.cry_s)
	var scream: float = 1.0 if _left[Move.SCREAM] > 0.0 else 0.0
	var pain: float = (1.0 if _left[Move.PAIN] > 0.0 else 0.0) * (1.0 - scream)
	_want[Move.SCREAM] = scream
	_want[Move.PAIN] = pain
	_want[Move.FEAR] = (1.0 if afraid else 0.0) * (1.0 - maxf(scream, pain))
	_want[Move.SNARL] = 0.0 if afraid else _anger(actor) * (1.0 - maxf(scream, pain))


func _anger(actor: CombatActor) -> float:
	if _left[Move.SNARL] > 0.0:
		return 1.0
	if actor == null or actor.brain == null or not actor.is_alive():
		return 0.0
	return 1.0 if actor.brain.state in STRIKES else (_grim if actor.brain.state in FIGHTS else 0.0)


func _blink(delta: float) -> float:
	if _dead:
		return move_toward(_now[Move.BLINK], tuning.dead_lids, delta / tuning.fall_s)
	if _open_s > 0.0:
		_open_s -= delta
		_blink_t = -1.0
		return move_toward(_now[Move.BLINK], 0.0, delta / tuning.blink_open_s)
	if _left[Move.BLINK] > 0.0:
		return move_toward(_now[Move.BLINK], 1.0, delta / tuning.blink_close_s)
	if _blink_t < 0.0:
		_next_blink_s -= delta
		if _next_blink_s > 0.0:
			return move_toward(_now[Move.BLINK], 0.0, delta / tuning.blink_open_s)
		_blink_t = 0.0
		_next_blink_s = _rng.randf_range(tuning.blink_every_min_s, tuning.blink_every_max_s)
	_blink_t += delta
	if _blink_t < tuning.blink_close_s:
		return _blink_t / tuning.blink_close_s
	var opening: float = (_blink_t - tuning.blink_close_s) / tuning.blink_open_s
	if opening >= 1.0:
		_blink_t = -1.0
		return 0.0
	return 1.0 - smoothstep(0.0, 1.0, opening)


func _on_damaged(_info: HitInfo, result: HitResult) -> void:
	if _dead or result.damage_dealt < CombatActor.MIN_FLINCH_DAMAGE:
		return
	if result.stagger_s > 0.0 or result.reaction in [Enums.Reaction.STAGGER, Enums.Reaction.KNOCKDOWN]:
		act(Move.SCREAM, tuning.cry_s)
	act(Move.PAIN, tuning.pain_s)


func _on_died(_actor: CombatActor, _info: HitInfo) -> void:
	_dead = true
	_left.fill(0.0)
	act(Move.SCREAM, tuning.last_cry_s)


## The shape indices of the mesh worn now (the light mesh may order them otherwise); false if it has no face.
func _take_mesh() -> bool:
	_mesh = _body.mesh
	for m: int in range(NAMES.size()):
		_shapes[m] = _body.find_blend_shape_by_name(NAMES[m])
	if _shapes[Move.SCREAM] < 0:
		return false
	for m: int in range(NAMES.size()):
		if _shapes[m] >= 0:
			_body.set_blend_shape_value(_shapes[m], _sent[m])
	_mouth_sent = Vector3.ZERO
	for i: int in range(SPEECH.size()):
		_lips[i] = _body.find_blend_shape_by_name(SPEECH[i])
	return true


func _still() -> void:
	for m: int in range(NAMES.size()):
		_now[m] = 0.0
		if _sent[m] != 0.0:
			_sent[m] = 0.0
			_body.set_blend_shape_value(_shapes[m], 0.0)
	_line = null
	_mouth = Vector3.ZERO
	_send_mouth()
