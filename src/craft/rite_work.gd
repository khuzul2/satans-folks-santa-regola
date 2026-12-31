class_name RiteWork
extends Node3D
## The hands and the body at the work of the first rite: digging the mandrake out and pulling it, scratching the ring with a stick, laying the root down and
## setting and lighting the candle, cupping its flame (studio/craft/plan.md 1). What the work is worth is Mandrake's and RiteCircle's; this shows it. While it
## goes on the player is in StateRitual, which has it `steer` the feet, the eyes and how low they are; weapon and light are aside (HandsAside) and come back
## whatever ends it. It lives a moment longer than the state, for the way back.

enum Kind { NONE, DIG, PULL, HOLD_UP, SCRATCH, LAY, TAKE_UP, CHANT }

const GROUP: StringName = &"rite_work"
const R: StringName = &"r"
const L: StringName = &"l"
const ROOT: String = "res://scenes/props/craft/mandrake_root.tscn"
const STICK: String = "res://scenes/props/craft/ring_stick.tscn"
const SPILL: String = "res://scenes/props/craft/candle_spill.tscn"
## How far each hold may turn for the wrist's sake (CraftHands.take), degrees; what is not named is a fist round something.
const LOOSE_DEG: Dictionary[StringName, float] = {&"dig": 45.0, &"linger": 70.0, &"brace": 70.0, &"wait": 60.0, &"spill": 45.0, &"spill_away": 120.0,
		&"stick": 30.0, &"gone": 120.0}
const STICK_FLAT: float = 0.62                    # the stick is never flatter: so much of its length on the ground
const SPILL_S: float = 1.42                       # the lighting of the candle, whole
const SLEEVE_M: float = 0.075                     # half the width of the sleeve where it ends
const SLEEVE_BACK_M: float = 0.16
## The day he dug, plus one (RunState.flags): the earth is on his fingers for the rest of that night.
const SOIL_FLAG: StringName = &"rite_soil_day"
const SOIL_LEFT: float = 0.7                      # of it, once he has wiped them
const FLAME_SHADER: String = "res://shaders/held_candle_flame.gdshader"
## Kinds that leave the light in the left hand; the others need both.
const ONE_HAND: Array[Kind] = [Kind.SCRATCH, Kind.LAY, Kind.TAKE_UP]

var player: Player
var kind: Kind = Kind.NONE
var over: bool = false                            # nothing left to do: the state may go
var hands: CraftHands
var _rounded: bool = false                       # the next hold of the right hand is a round one: its elbow goes where that wants it
var aside: HandsAside = HandsAside.new()
var frame: Transform3D = Transform3D.IDENTITY     # the ground at the work's middle; -Z away from the player
var drawn: float = 0.0                            # SCRATCH: how much of the ring is there
var seat_x: float = 0.4
var thing: Node3D                                 # LAY, TAKE_UP: what is laid, and where it lies (world)
var thing_at: Transform3D = Transform3D.IDENTITY
var candle: CorpseCandle
var cup: bool = false                             # CHANT: a hand at the flame

var _tuning: RiteTuning
var _clock: float = 0.0                           # seconds of this kind of work
var _time: float = 0.0
var _ratio: float = 0.0
var _way: Glide = Glide.new()                     # of what the right hand carries, or of the point of the stick
var _way_s: float = 0.3
var _gap: float = 0.0                             # it had to go through the air
var _root: Node3D
var _stick: Node3D
var _spill: Node3D
var _spill_flame: MeshInstance3D
var _spill_light: OmniLight3D
var _earth: CPUParticles3D
var _side: float = 1.0                            # CHANT: on which side of the ring he kneels
var _relight: bool = false                        # CHANT: the candle was out
var _look: Vector2 = Vector2.ZERO                 # yaw, pitch as they are eased
var _look_speed: Vector2 = Vector2.ZERO
var _drop: float = 0.0                            # metres the eye is lowered
var _drop_speed: float = 0.0
var _bent: float = 0.0                            # 0 upright .. 1 over the work
var _risen_at: float = 0.0                        # when he got up from what he laid
var _leaving: float = -1.0                        # seconds since the state let go; below 0: at work
var _left_drop: float = 0.0
var _cup_s: float = 9.0                           # since the hand was wanted at the flame
var _told: Dictionary[StringName, bool] = {}


## The work that goes on now, or null.
static func current() -> RiteWork:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for node: Node in tree.get_nodes_in_group(GROUP):
		var w: RiteWork = node as RiteWork
		if w != null and w._leaving < 0.0 and w.kind != Kind.NONE and not w.is_queued_for_deletion():
			return w
	return null


## Hands that hold what lies in the ring, or are at the chant: nothing else there is to be used.
static func hands_full() -> bool:
	var w: RiteWork = current()
	return w != null and (w.kind == Kind.LAY or w.kind == Kind.TAKE_UP or w.kind == Kind.CHANT)


## `p` sets to work of `p_kind` at `at` (world, the ground). Null, and nothing is shown, when the hands are not free for it.
static func begin(p: Player, parent: Node, p_kind: Kind, at: Vector3) -> RiteWork:
	if p == null or not p.is_inside_tree() or p.wounds.dead or p.boxed or p.combat.phase != PlayerCombat.Phase.NONE or p.combat.scripted_pose_on:
		return null
	var work: RiteWork = parent.get_node_or_null(^"RiteWork") as RiteWork
	if work != null and work.is_queued_for_deletion():
		work.name = "RiteWorkGone"
		work = null
	if work == null:
		work = RiteWork.new()
		work.name = "RiteWork"
		work.player = p
		parent.add_child(work)
	var had: Kind = work.kind
	work.kind = p_kind
	work._leaving = -1.0
	if p.state_id != PlayerFsm.Id.RITUAL and not p.request_state(PlayerFsm.Id.RITUAL):
		work.kind = had
		work.leave(false)
		return null
	work._start(at)
	return work


func _enter_tree() -> void:
	add_to_group(GROUP)


func _exit_tree() -> void:
	if is_instance_valid(player) and player.is_inside_tree():
		_give_back(false)
		if player.state_id != PlayerFsm.Id.DOWN:
			player.view_drop = 0.0


func _ready() -> void:
	top_level = true
	_tuning = Rites.tuning()
	process_physics_priority = 10
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _start(at: Vector3) -> void:
	_clock = 0.0
	_ratio = 0.0
	over = false
	_told.clear()
	var from: Vector3 = player.global_position
	var to: Vector3 = Vector3(at.x - from.x, 0.0, at.z - from.z)
	var yaw: float = atan2(-to.x, -to.z) if to.length() > 0.15 else player.rotation.y
	# digging and then pulling is one work: the body stays
	if kind != Kind.PULL or frame.origin.distance_to(at) > 0.05:
		frame = Transform3D(Basis(Vector3.UP, yaw), at)
	_look = Vector2(player.rotation.y, player.head.rotation.x)
	_look_speed = Vector2.ZERO
	_drop = player.view_drop
	_drop_speed = 0.0
	if hands == null:
		hands = CraftHands.new()
		add_child(hands)
		hands.setup(_tuning.arm_scale)
		_stand_hands()
		for s: StringName in FpArms.SIDES:
			hands.place(s, _out_of_sight(s))
		if Game.state.run.flags.get(SOIL_FLAG, 0) == Clock.day() + 1:
			hands.soil = SOIL_LEFT
	var both: bool = not ONE_HAND.has(kind)
	if both and not aside.on and [Kind.DIG, Kind.PULL].has(kind):
		var beside: Vector3 = frame * _tuning.light_beside
		beside.y = _ground(beside)
		aside.set_down_light(player, get_parent(), Transform3D(frame.basis, beside))
	if not aside.on or both:
		aside.take(player, both)
	hands.visible = true
	hands.arms.set_arm_shown(L, both)


## How far the held key has got.
func progress(ratio: float) -> void:
	_ratio = ratio


# --- the body, from StateRitual ------------------------------------------------------------------------------------------------------------

## Where the feet should be (world), what the eyes look at, how high they are over the ground.
func _stance() -> Array:
	match kind:
		Kind.DIG:
			return [frame * Vector3(0.0, 0.0, _tuning.kneel_m), frame * Vector3(0.0, 0.04, 0.03), _tuning.dig_eye_m]
		Kind.PULL:
			return [frame * Vector3(0.0, 0.0, _tuning.kneel_m), frame * Vector3(0.0, 0.06, 0.0), _tuning.dig_eye_m + 0.06 * _ratio]
		Kind.HOLD_UP:
			return [frame * Vector3(0.0, 0.0, _tuning.kneel_m + 0.06), frame * Vector3(0.0, _tuning.held_eye_m - 0.10, -0.4), _tuning.held_eye_m]
		Kind.SCRATCH:
			var at: Vector2 = RingPath.tip(drawn, seat_x)
			var feet: Vector3 = Vector3(at.x, 0.0, at.y).normalized() * _tuning.scratch_walk_m
			if drawn >= RingPath.RING_END - 0.002:
				feet = Vector3(0.3 * at.x, 0.0, -_tuning.marks_back_m)
			return [frame * feet, _way.at.origin if _way.placed else tip(), _tuning.scratch_eye_m]
		Kind.LAY, Kind.TAKE_UP when _told.has(&"rise"):
			return [frame * Vector3(0.0, 0.0, _tuning.rise_back_m), frame * Vector3(0.0, 0.10, 0.0), player.eye_base_y()]
		Kind.LAY, Kind.TAKE_UP:
			return [frame * Vector3(0.0, 0.0, _tuning.lay_back_m), frame * Vector3(0.0, 0.06, 0.0), _tuning.lay_eye_m]
		Kind.CHANT:
			return [frame * Vector3(_tuning.chant_at.x, 0.0, _side * _tuning.chant_at.y), frame * Vector3(seat_x * _tuning.chant_look_share, 0.10, 0.0),
					_tuning.chant_eye_m]
	return [player.global_position, player.camera.global_position - player.camera.global_basis.z, player.eye_base_y()]


## One tick of the feet and the eyes. `look`: the eyes are led too; false: they are the player's.
func steer(delta: float, look: bool = true) -> void:
	var stance: Array = _stance()
	var feet: Vector3 = stance[0]
	var seen: Vector3 = stance[1]
	var eye: float = stance[2]
	var way: Vector3 = Vector3(feet.x - player.global_position.x, 0.0, feet.z - player.global_position.z)
	player.accelerate_to((way * _tuning.step_gain).limit_length(_tuning.step_mps) if way.length() > 0.015 else Vector3.ZERO, delta)
	player.apply_gravity(delta)
	player.move_with_steps(delta)
	player.after_move(delta)
	var want: float = eye - player.eye_base_y()
	_drop_speed += ((want - _drop) * _tuning.eye_stiff - _drop_speed * 2.0 * sqrt(_tuning.eye_stiff)) * delta
	_drop += _drop_speed * delta
	player.view_drop = _drop
	if not look:
		return
	var to: Vector3 = seen - player.camera.global_position
	var yaw: float = atan2(-to.x, -to.z)
	var pitch: float = atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.10))
	var gap: Vector2 = Vector2(wrapf(yaw - _look.x, -PI, PI), pitch - _look.y)
	var stiff: float = _tuning.look_stiff
	_look_speed += (gap * stiff - _look_speed * 2.0 * sqrt(stiff)) * delta
	_look += _look_speed * delta
	player.set_look(_look.x, _look.y)


## The player was taken elsewhere (a teleport, a shove): there is no work any more.
func is_far() -> bool:
	return Vector2(frame.origin.x - player.global_position.x, frame.origin.z - player.global_position.z).length() > _tuning.far_m


## A step or a blow of the player's own may end what is only shown (the root held up, the last of a gesture).
func may_leave() -> bool:
	match kind:
		Kind.HOLD_UP:
			return _clock > _tuning.held_least_s
		Kind.DIG, Kind.PULL:
			return _told.has(&"linger")
		Kind.LAY, Kind.TAKE_UP:
			return _told.has(&"rise")
	return false


# --- the end ---------------------------------------------------------------------------------------------------------------------------------

## The key was let go, the player hit, or it is done: StateRitual is left.
func leave(at_once: bool) -> void:
	if _leaving >= 0.0:
		return
	_leaving = 0.0
	_left_drop = _drop if player.state_id != PlayerFsm.Id.DOWN else 0.0
	over = true
	if thing != null and is_instance_valid(thing):          # it lies where it belongs, or is in the pocket, whoever let go of it
		if kind == Kind.TAKE_UP:
			thing.queue_free()
		else:
			thing.global_transform = thing_at
			if candle != null and not candle.burning:
				candle.light_up(false)
	thing = null
	if at_once:
		_give_back(false)
		queue_free()


func _give_back(animate: bool) -> void:
	if hands != null:
		hands.visible = false
	for own: Node3D in [_root, _stick, _spill]:
		if own != null:
			own.visible = false
	aside.give_back(animate)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		queue_free()
		return
	aside.tick()
	aside.near_light(lerpf(1.0, _tuning.near_light, smoothstep(0.55, 0.95, -player.view_drop)))
	if _leaving < 0.0:
		return
	_leaving += delta
	if HandsAside.at_once(player, player.state_id):
		_give_back(false)
		queue_free()
		return
	player.view_drop = _left_drop * (1.0 - smoothstep(0.0, 1.0, _leaving / _tuning.return_s))
	if _leaving >= _tuning.leave_s:
		_give_back(true)
	if _leaving >= maxf(_tuning.return_s, _tuning.leave_s):
		player.view_drop = 0.0
		queue_free()


# --- the hands -----------------------------------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if hands == null or not hands.visible or not is_instance_valid(player):
		return
	_time += delta
	_clock += delta
	_bent = lerpf(_bent, 0.0 if kind == Kind.HOLD_UP or _leaving >= 0.0 else 1.0, 1.0 - exp(-6.0 * delta))
	_stand_hands()
	if _leaving >= 0.0:
		for s: StringName in FpArms.SIDES:
			_hand(delta, s, &"gone", _out_of_sight(s), &"relaxed", _tuning.leave_s, 0.0)
		_carry_on(delta)
		if _earth != null:
			_earth.emitting = false
	else:
		match kind:
			Kind.DIG:
				_dig(delta)
			Kind.PULL:
				_pull(delta)
			Kind.HOLD_UP:
				_hold_up(delta)
			Kind.SCRATCH:
				_scratch(delta)
			Kind.LAY:
				_lay(delta)
			Kind.TAKE_UP:
				_take_up(delta)
			Kind.CHANT:
				_chant(delta)
	hands.pose_arms(delta)


func _stand_hands() -> void:
	hands.stand(_shoulders())


## The steeper he looks down, the farther back they are: the cut end of a sleeve never comes into the picture.
func _shoulders() -> Transform3D:
	var eye: Transform3D = player.camera.get_global_transform_interpolated()
	var at: Transform3D = CraftHands.shoulders_of(eye, _tuning.shoulders_below.lerp(_tuning.shoulders_lean, _bent))
	var seen: Vector3 = eye.affine_inverse() * at.origin
	var pitch: float = -eye.basis.get_euler().x
	var slope: float = tan(deg_to_rad(player.camera.fov) * 0.5)
	var into: float = seen.y - seen.z * slope + SLEEVE_M                      # metres inside the lower edge of the picture
	if into > 0.0 and pitch > 0.0:
		at.origin += at.basis.z * minf(into / maxf(sin(pitch) + slope * cos(pitch), 0.3), SLEEVE_BACK_M)
	return at


func _out_of_sight(side: StringName) -> Transform3D:
	var out: float = 1.0 if side == R else -1.0
	return _shoulders() * CraftHands.frame(Vector3(0.24 * out, -0.42, -0.10), Vector3(-0.4 * out, 0.2, -1.0), Vector3(out, 0.6, 0.0))


func _hand(delta: float, side: StringName, key: StringName, grip: Transform3D, pose: StringName, seconds: float, lift: float = 0.04,
		loose_deg: float = CraftHands.HOLD_SLACK_DEG) -> void:
	var pole: Vector3 = _tuning.pole_right
	if side == L:
		pole.x = -pole.x
	elif _rounded:
		pole = hands.pole_of(R)
		_rounded = false
	hands.take(delta, side, key, grip, pose, seconds, lift, pole, LOOSE_DEG[key] if LOOSE_DEG.has(key) else loose_deg)


## The right hand round a stick, a spill, a candle, a root (CraftHands.round_hold), world.
func _round(centre: Vector3, along: Vector3) -> Transform3D:
	_rounded = true
	return hands.round_hold(R, centre, along, _tuning.pole_right)


func _once(what: StringName) -> bool:
	if _told.has(what):
		return false
	_told[what] = true
	return true


func _ground(at: Vector3) -> float:
	var field: HeightField = HeightField.shared()
	return field.height_at(at.x, at.z) if field != null else frame.origin.y


# --- digging ----------------------------------------------------------------------------------------------------------------------------------------

## One scoop, from phase 0: into the earth before the plant, back towards him, up and aside, over again. The right hand's, the work's frame; the left has it
## mirrored. And with it how steep the fingers point down, and how far the hand is turned over to throw it off, degrees.
const SCOOP: Array[Vector3] = [Vector3(0.080, 0.095, -0.030), Vector3(0.068, 0.040, -0.012), Vector3(0.058, 0.032, 0.050), Vector3(0.085, 0.060, 0.095),
		Vector3(0.165, 0.100, 0.085), Vector3(0.135, 0.115, 0.010)]
const SCOOP_TURN: Array[Vector2] = [Vector2(38.0, 0.0), Vector2(62.0, 0.0), Vector2(78.0, 0.0), Vector2(40.0, 25.0), Vector2(12.0, 58.0), Vector2(18.0, 22.0)]


## A hand with its fingers forward and a little inward, `down` degrees steep, turned outward by `over` degrees.
static func digger(at: Vector3, out: float, down: float, over: float) -> Transform3D:
	var steep: float = deg_to_rad(down)
	var fingers: Vector3 = Vector3(-0.30 * out, -sin(steep), -cos(steep)).normalized()
	var back: Vector3 = (Vector3(0.0, 1.0, -0.25) - fingers * fingers.dot(Vector3(0.0, 1.0, -0.25))).normalized()
	back = back.rotated(fingers, deg_to_rad(over) * out)
	return CraftHands.frame(at, back.cross(fingers) * out, back)


static func scoop_turn(phase: float) -> Vector2:
	var n: int = SCOOP_TURN.size()
	var at: float = fposmod(phase, 1.0) * float(n)
	var i: int = floori(at)
	return SCOOP_TURN[i % n].cubic_interpolate(SCOOP_TURN[(i + 1) % n], SCOOP_TURN[(i - 1 + n) % n], SCOOP_TURN[(i + 2) % n], at - float(i))


static func scoop(phase: float) -> Vector3:
	var n: int = SCOOP.size()
	var at: float = fposmod(phase, 1.0) * float(n)
	var i: int = floori(at)
	return SCOOP[i % n].cubic_interpolate(SCOOP[(i + 1) % n], SCOOP[(i - 1 + n) % n], SCOOP[(i + 2) % n], at - float(i))


## Another place for every scoop, taken up while the hand is in the air.
static func _wander(phase: float, k: float) -> float:
	var n: float = floorf(phase)
	return lerpf(sin(n * k), sin((n + 1.0) * k), smoothstep(0.70, 1.0, phase - n))


func _dig(delta: float) -> void:
	if _told.has(&"linger"):
		_linger(delta)
		return
	var turn: float = _clock / maxf(_tuning.scoop_s, 0.1)
	hands.soil = maxf(hands.soil, smoothstep(0.02, 0.6, _ratio))
	if _ratio > 0.3:
		Game.state.run.flags[SOIL_FLAG] = Clock.day() + 1
	for side: StringName in FpArms.SIDES:
		var out: float = 1.0 if side == R else -1.0
		var phase: float = turn + (0.0 if side == R else 0.47)
		var at: Vector3 = scoop(phase)
		# deeper as the hole grows, and the other way round the plant each time
		at.y -= 0.022 * _ratio * smoothstep(0.075, 0.035, at.y)
		at.x = (at.x + 0.012 * _wander(phase, 2.4)) * out
		at.z += 0.018 * _wander(phase, 1.7)
		var turned: Vector2 = scoop_turn(phase)
		_hand(delta, side, &"dig", frame * digger(at, out, turned.x, turned.y), &"dig", 0.68, 0.05)
		if side == R:
			_soil(fposmod(phase, 1.0) > 0.18 and fposmod(phase, 1.0) < 0.72, frame * Vector3(0.0, 0.02, 0.03))


## Dug out: the hands lie at the hole's edge until the key goes down again or he turns away.
func _linger(delta: float) -> void:
	_soil(false, frame.origin)
	for side: StringName in FpArms.SIDES:
		var out: float = 1.0 if side == R else -1.0
		var at: Vector3 = Vector3(0.150 * out, 0.066 + 0.002 * sin(_time * 1.7 + out), 0.085)
		_hand(delta, side, &"linger", frame * digger(at, out, 24.0, 6.0), &"relaxed", 0.45, 0.03)
	if _clock > _tuning.linger_s:
		over = true


## The hole is dug: `Mandrake` said so.
func dug() -> void:
	_told[&"linger"] = true
	_clock = 0.0


func _soil(on: bool, at: Vector3) -> void:
	if _earth == null:
		if not on:
			return
		_earth = _make_earth()
	_earth.global_position = at
	_earth.emitting = on


func _make_earth() -> CPUParticles3D:
	var clod: SphereMesh = SphereMesh.new()
	clod.radius = 0.0045
	clod.height = 0.007
	clod.radial_segments = 6
	clod.rings = 3
	var mud: StandardMaterial3D = StandardMaterial3D.new()
	mud.albedo_color = Color(0.085, 0.070, 0.055)
	mud.roughness = 0.95
	clod.material = mud
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Earth"
	p.mesh = clod
	p.amount = 46
	p.lifetime = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.06
	p.direction = Vector3(0.0, 1.0, 0.35)
	p.spread = 55.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 1.15
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.angle_max = 360.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 1.5
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


# --- pulling ----------------------------------------------------------------------------------------------------------------------------------------

## The fist round the stalks over the crown, trembling harder and harder; the other hand braces in the earth.
func _pull(delta: float) -> void:
	if _told.has(&"linger"):
		_linger(delta)
		return
	_soil(_ratio > 0.55, frame * Vector3(0.0, 0.0, 0.0))
	var strain: float = smoothstep(0.15, 1.0, _ratio)
	var shake: Vector3 = Vector3(sin(_time * 47.0), 0.0, sin(_time * 41.0 + 1.0)) * 0.0022 * strain
	var fist: Vector3 = _tuning.crown_at + Vector3(0.0, 0.030 * strain * strain, 0.012 * strain) + shake
	_hand(delta, R, &"crown", frame * CraftHands.frame(fist, Vector3(0.08, 1.0, 0.10), Vector3(1.0, 0.0, -0.15)), &"pull", 0.42, 0.05)
	_hand(delta, L, &"brace", frame * CraftHands.frame(Vector3(-0.150, 0.022, 0.075), Vector3(0.80, -0.05, -0.55), Vector3(-0.3, 0.9, 0.35)), &"dig", 0.45, 0.03)


## It has come: up in one jerk with the earth on it, before the eyes while it screams, and away.
func pulled() -> void:
	kind = Kind.HOLD_UP
	_clock = 0.0
	_told.clear()
	if _root == null:
		_root = (load(ROOT) as PackedScene).instantiate() as Node3D
		add_child(_root)
	_root.visible = true
	_way.place(hands.grip_of(R))
	_soil(true, frame.origin)


func _hold_up(delta: float) -> void:
	_soil(_clock < 0.16, frame * Vector3(0.0, 0.05, 0.0))
	var camera: Transform3D = player.camera.get_global_transform_interpolated()
	var kick: float = exp(-_clock * 1.1)
	var writhe: Vector3 = Vector3(sin(_time * 31.0) + 0.6 * sin(_time * 53.0), 0.4 * sin(_time * 37.0), 0.0) * 0.0035 * kick
	var held: Transform3D
	var seconds: float = _tuning.jerk_s
	var key: StringName = &"up"
	if _clock < _tuning.held_s:
		held = camera * CraftHands.frame(_tuning.held_at + writhe, Vector3(0.05 + 0.05 * sin(_time * 29.0) * kick, 1.0, 0.0), Vector3(1.0, 0.0, -0.3))
	else:
		key = &"away"
		seconds = 0.45
		held = camera * CraftHands.frame(Vector3(0.22, -0.55, -0.30), Vector3(0.1, 1.0, -0.2), Vector3(1.0, 0.0, -0.3))
	if hands.key_of(R) != key:
		hands.take(delta, R, key, held, &"pull", seconds, 0.0, _tuning.pole_right)
	else:
		_hand(delta, R, key, held, &"pull", seconds, 0.0)
	_hold_root()
	_hand(delta, L, &"gone", _out_of_sight(L), &"relaxed", 0.5, 0.0)
	if _clock > _tuning.held_s + 0.42:
		over = true


## The root hangs from the right fist by its stalks.
func _hold_root() -> void:
	var mark: Node3D = _root.get_node_or_null(^"Grip") as Node3D
	_root.global_transform = hands.grip_of(R) * (mark.transform if mark != null else Transform3D.IDENTITY).affine_inverse()


# --- the ring ------------------------------------------------------------------------------------------------------------------------------------------

## The point of the stick on the ground, world.
func tip() -> Vector3:
	var at: Vector2 = RingPath.tip(drawn, seat_x)
	var world: Vector3 = frame * Vector3(at.x, 0.0, at.y)
	world.y = _ground(world)
	return world


## The ring's own frame: +Z where the stick begins. Its marks are scratched, and the things laid, from its -Z side.
func scratch_from(ring: Transform3D, seat: float) -> void:
	frame = ring
	seat_x = seat
	drawn = 0.0
	_way = Glide.new()
	if _stick == null:
		_stick = (load(STICK) as PackedScene).instantiate() as Node3D
		add_child(_stick)
	_stick.visible = true


func _scratch(delta: float) -> void:
	var stroke: int = RingPath.stroke_of(drawn)
	var key: StringName = StringName("s%d" % stroke)
	if not _way.placed:
		_way.place(Transform3D(Basis.IDENTITY, tip() + Vector3(0.0, 0.45, 0.0)))
	if _way.key != key:
		_gap = _way.at.origin.distance_to(tip())
		_way_s = _tuning.scratch_lead_s if stroke == 0 else clampf(_gap / _tuning.scratch_lift_mps, 0.06, 0.8)
	_way.follow(delta, key, Transform3D(Basis.IDENTITY, tip()), _way_s, Vector3.UP * (0.0 if stroke == 0 else 0.2 * _gap))
	var tip_at: Vector3 = _way.at.origin
	if _way.arrived():
		tip_at.y += 0.004 * absf(sin(_time * 21.0))                 # it hops over clods
	var body: Vector3 = player.get_global_transform_interpolated().origin * Vector3(1.0, 0.0, 1.0)
	var out: Vector3 = Vector3(tip_at.x, 0.0, tip_at.z) - body
	var away: float = maxf(out.length(), 0.2)
	out = out.normalized()
	var beside: Vector3 = Vector3(-out.z, 0.0, out.x)                         # to his right
	var long: float = _tuning.stick_grip_m
	var reach: float = minf(_tuning.stick_hand_m, away - 0.05)
	var side: float = _tuning.stick_side_m
	var most: float = reach + sqrt(maxf(pow(long * STICK_FLAT, 2.0) - side * side, 0.04))
	if away > most:                                                           # he is not there yet: the point waits in the air before him
		tip_at -= out * (away - most)
		tip_at.y += minf(away - most, 0.4) * 0.5
	var gap: Vector3 = body + out * reach + beside * side - Vector3(tip_at.x, 0.0, tip_at.z)
	var flat: float = minf(gap.length(), long * STICK_FLAT)
	var grip: Vector3 = tip_at + gap.normalized() * flat + Vector3.UP * sqrt(maxf(long * long - flat * flat, 0.01))
	# held as a walking stick is: the thumb away from the point
	var held: Transform3D = _round(grip, grip - tip_at)
	_hand(delta, R, &"stick", held, &"fist_23", 0.45, 0.0)
	# the stick is in the fist; its point is where the furrow grows
	var shown: Transform3D = hands.grip_of(R)
	var axis: Vector3 = (shown.origin - tip_at).normalized() if hands.arrived(R) else shown.basis.y
	_stick.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, axis)), shown.origin - axis * long)
	_hand(delta, L, &"gone", _out_of_sight(L), &"relaxed", 0.4, 0.0)


# --- laying -------------------------------------------------------------------------------------------------------------------------------------------------

## What the seat gets: the thing comes out of sight in the hand and lies at `at` (world) in the end.
func lay(what: Node3D, at: Transform3D) -> void:
	thing = what
	thing_at = at
	candle = what as CorpseCandle
	_way = Glide.new()
	_way.place(_from_pocket())
	thing.global_transform = _way.at
	if candle != null and _spill == null:
		_make_spill()


func _from_pocket() -> Transform3D:
	var eye: Transform3D = CraftHands.shoulders_of(player.camera.get_global_transform_interpolated(), Vector3.ZERO)
	return Transform3D(thing_at.basis, eye * Vector3(0.28, -0.46, 0.16))


func _thing_grip() -> Transform3D:
	if candle != null:
		var up: Transform3D = _way.at
		return _round(up * Vector3(0.0, _tuning.candle_grip_m, 0.0), up.basis.y)
	var mark: Node3D = thing.get_node_or_null(^"Grip") as Node3D
	var stalks: Transform3D = _way.at * (mark.transform if mark != null else Transform3D.IDENTITY)
	return _round(stalks.origin, stalks.basis.y)


func _lay(delta: float) -> void:
	_hand(delta, L, &"gone", _out_of_sight(L), &"relaxed", 0.4, 0.0)
	if thing == null or not is_instance_valid(thing) or _told.has(&"rise"):
		_rise(delta)
		return
	var pose: StringName = &"vial_hold" if candle != null else &"pull"
	if _clock < _tuning.lay_wait_s:
		_way.place(_from_pocket())
	else:
		_way.follow(delta, &"seat", thing_at, _tuning.lay_s, Vector3.UP * 0.05)
	thing.global_transform = _way.at
	var set_at: float = _tuning.lay_wait_s + _tuning.lay_s
	if _clock < set_at + 0.06:
		if _told.has(&"held"):
			# out of the pocket the hand has it as it can; when it lies, as it should
			_hand(delta, R, &"thing", _thing_grip(), pose, 0.05, 0.0, lerpf(90.0, CraftHands.HOLD_SLACK_DEG, smoothstep(0.35, 0.85, _way.share)))
		else:
			_told[&"held"] = true
			hands.place(R, _thing_grip(), pose)
	elif candle == null or _clock < set_at + 0.36:
		_hand(delta, R, &"gone", _out_of_sight(R), &"relaxed", 0.40, 0.05)
		if candle == null and _clock > set_at + 0.24:
			_rise(delta)
	else:
		_light(delta, _clock - set_at - 0.36)


## The hand goes to it, lifts it and it is in the pocket; a candle is out first.
func take_away(what: Node3D) -> void:
	thing = what
	thing_at = what.global_transform
	candle = what as CorpseCandle
	if candle != null:
		candle.snuff()
	_way = Glide.new()
	_way.place(thing_at)


func _take_up(delta: float) -> void:
	_hand(delta, L, &"gone", _out_of_sight(L), &"relaxed", 0.4, 0.0)
	if thing == null or not is_instance_valid(thing):
		_rise(delta)
		return
	var pose: StringName = &"vial_hold" if candle != null else &"pull"
	if _clock < _tuning.take_reach_s:
		_hand(delta, R, &"reach", _thing_grip(), pose, _tuning.take_reach_s, 0.05)
		return
	_way.follow(delta, &"pocket", _from_pocket(), _tuning.lay_s * 0.7, Vector3.UP * 0.05)
	thing.global_transform = _way.at
	_hand(delta, R, &"reach", _thing_grip(), pose, _tuning.take_reach_s, 0.05)
	if _clock > _tuning.take_reach_s + _tuning.lay_s * 0.7:
		thing.queue_free()
		thing = null
		_rise(delta)


## Up and a step back, his eyes on it: he sees what lies there now. Any step of his own ends it.
func _rise(delta: float) -> void:
	if _once(&"rise"):
		_risen_at = _clock
	_hand(delta, R, &"gone", _out_of_sight(R), &"relaxed", 0.40, 0.05)
	if _spill != null and _spill.visible:
		_hold_spill(false)
	if _clock > _risen_at + _tuning.rise_s:
		over = true


## A burning spill from below, to the wick until it has caught, and out.
func _light(delta: float, c: float) -> void:
	var wick: Node3D = candle.get_node(^"Wick") as Node3D
	var flame: Vector3 = wick.global_position + Vector3(0.0, 0.006, 0.0)
	var turn: Basis = Basis(Vector3.UP, player.rotation.y)
	var up: Vector3 = (turn * Vector3(-0.50, 0.42, -0.62)).normalized()
	var long: float = _tuning.spill_grip_m
	var grip: Vector3
	var key: StringName = &"spill"
	var seconds: float = 0.62
	if c < 1.02:
		grip = flame - up * long + Vector3(0.0, 0.0016 * sin(_time * 9.0), 0.0)
	else:
		key = &"spill_away"
		seconds = 0.4
		grip = _out_of_sight(R).origin
	var held: Transform3D = _round(grip, up)
	if not _spill.visible:
		hands.place(R, Transform3D(held.basis, _out_of_sight(R).origin))
	_hand(delta, R, key, held, &"pinch", seconds, 0.0)
	_hold_spill(c < 1.10)
	if c > 0.74 and _once(&"lit"):
		candle.light_up(false)
	if c > SPILL_S and kind == Kind.LAY:
		_rise(delta)


func _hold_spill(burns: bool) -> void:
	_spill.visible = true
	var shown: Transform3D = hands.grip_of(R)
	_spill.global_transform = Transform3D(shown.basis, shown.origin - shown.basis.y * _tuning.spill_held_m)
	_burn_spill(burns)


func _make_spill() -> void:
	_spill = (load(SPILL) as PackedScene).instantiate() as Node3D
	_spill.visible = false
	add_child(_spill)
	var card: ShaderMaterial = ShaderMaterial.new()
	card.shader = load(FLAME_SHADER) as Shader
	_spill_flame = MeshInstance3D.new()
	_spill_flame.mesh = QuadMesh.new()
	_spill_flame.material_override = card
	_spill_flame.scale = Vector3(0.010, 0.026, 1.0)
	_spill_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spill_flame.top_level = true
	_spill.add_child(_spill_flame)
	_spill_light = OmniLight3D.new()
	_spill_light.light_color = Color(1.0, 0.60, 0.28)
	_spill_light.omni_range = 1.6
	_spill_light.light_energy = 0.0
	_spill.add_child(_spill_light)


func _burn_spill(on: bool) -> void:
	var end: Node3D = _spill.get_node_or_null(^"Tip") as Node3D
	var at: Vector3 = end.global_position if end != null else _spill.global_position
	var jump: float = 1.0 + 0.10 * sin(_time * 17.0) + 0.06 * sin(_time * 31.0)
	_spill_flame.visible = on
	_spill_flame.global_transform = Transform3D(Basis.from_scale(Vector3(0.010, 0.026 * jump, 1.0)), at - Vector3(0.0, 0.002, 0.0))
	_spill_light.global_position = at + Vector3(0.0, 0.016, 0.0)
	_spill_light.light_energy = _tuning.spill_energy * jump if on else 0.0


# --- the chant --------------------------------------------------------------------------------------------------------------------------------------------------

## He kneels to the ring on the side he comes from, the laid things in the light of the candle; its flame is lit again if it was out.
func chant_at(ring: Transform3D, seat: float, p_candle: CorpseCandle) -> void:
	var from: Vector3 = ring.affine_inverse() * player.global_position
	_side = -1.0 if from.z <= 0.0 else 1.0
	frame = ring
	seat_x = seat
	candle = p_candle
	_cup_s = 9.0
	_relight = candle != null and not candle.burning
	if _relight and _spill == null:
		_make_spill()


## The hand is round the flame.
func is_cupping() -> bool:
	return kind == Kind.CHANT and _cup_s < _tuning.cup_s


## The hands wait low on both sides of the candle; against the wind the left goes round the flame.
func _chant(delta: float) -> void:
	if candle == null or not is_instance_valid(candle):
		return
	var turn: Basis = Basis(Vector3.UP, player.rotation.y)
	var wick: Node3D = candle.get_node(^"Wick") as Node3D
	var flame: Vector3 = wick.global_position + Vector3(0.0, 0.028, 0.0)
	_cup_s = 0.0 if cup else _cup_s + delta
	cup = false
	if _cup_s < _tuning.cup_s:
		var give: Vector3 = turn * Vector3(0.0012 * sin(_time * 8.0), 0.0008 * sin(_time * 6.3), 0.0)
		_hand(delta, L, &"cup", CraftHands.frame(flame + give, turn * Vector3(0.10, 1.0, 0.10), turn * Vector3(-1.0, 0.15, -0.25)), &"cup_flame", _tuning.cup_reach_s, 0.03)
	else:
		var wait: Vector3 = candle.global_position + turn * Vector3(-0.17, 0.075 + 0.003 * sin(_time * 1.5), 0.13)
		_hand(delta, L, &"wait", CraftHands.frame(wait, turn * Vector3(0.55, 0.35, -0.75), turn * Vector3(-0.7, 0.7, 0.1)), &"relaxed", 0.6, 0.02)
	if _relight and _clock < SPILL_S:
		_light(delta, _clock)
		return
	if _spill != null:
		_spill.visible = false
	var other: Vector3 = candle.global_position + turn * Vector3(0.23, 0.040 + 0.003 * sin(_time * 1.5 + 1.0), 0.17)
	_hand(delta, R, &"wait", CraftHands.frame(other, turn * Vector3(-0.60, 0.15, -0.75), turn * Vector3(0.35, 0.95, 0.1)), &"relaxed", 0.6, 0.02)


## What a hand still holds goes with it.
func _carry_on(_delta: float) -> void:
	if _root != null and _root.visible:
		_hold_root()
	if _stick != null and _stick.visible:
		var shown: Transform3D = hands.grip_of(R)
		_stick.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, shown.basis.y)), shown.origin - shown.basis.y * _tuning.stick_grip_m)
	if _spill != null and _spill.visible:
		var held: Transform3D = hands.grip_of(R)
		_spill.global_transform = Transform3D(held.basis, held.origin - held.basis.y * _tuning.spill_held_m)
		_burn_spill(false)
