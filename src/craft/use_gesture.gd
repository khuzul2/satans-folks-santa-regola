class_name UseGesture
extends Node3D
## The two seconds a potion takes (StateInteract, game-design.md 9.1): the paste is rubbed from its pot along the blade, the hemlock dripped along it; an arrow
## or a bolt is dipped; the poultice goes from the pot to the wound; the tincture is drunk. Weapon and light are aside meanwhile (HandsAside), the light at the
## belt; the blade seen is a second one like it (FpRig.copy_of). What the use is worth, and when, stays Craft's.

enum Kind { BLADE, SHOT, DRESS, DRINK }

const R: StringName = &"r"
const L: StringName = &"l"
const SHOULDERS: Vector3 = Vector3(0.0, -0.19, 0.05)          # from the eye
const POLE: Vector3 = Vector3(0.80, -0.62, 0.20)              # where the right elbow points
const BELT: Vector3 = Vector3(-0.26, 0.92, -0.16)             # where the light hangs, from the feet
const OUT_AT: float = 0.80                                    # share of the time when the hands begin to go down again
const FIST: StringName = &"fist_30"
# all in the frame of the look
const BLADE_GRIP: Vector3 = Vector3(0.235, -0.215, -0.40)     # the fist that holds the weapon across...
const BLADE_ALONG: Vector3 = Vector3(-0.86, 0.36, -0.16)      # ...its point up to the left...
const BLADE_BACK: Vector3 = Vector3(0.34, 0.80, 0.30)         # ...the flat up
const STROKE_M: float = 0.30                                  # the longest stretch that is coated before the eyes
const NEAR_M: float = 0.10                                    # from the fist
const LONG_M: float = 0.62                                    # a longer weapon is held nearer to its head
const SHOWN_AT: Vector3 = Vector3(-0.075, -0.165, -0.38)      # the vessel, before it is tipped
const ARROW_GRIP: Vector3 = Vector3(0.165, -0.145, -0.40)     # the hand with an arrow under the dripping vial...
const ARROW_ALONG: Vector3 = Vector3(-0.90, 0.24, -0.14)      # ...towards its point
const POT_AT: Vector3 = Vector3(-0.155, -0.165, -0.42)        # the pot in the left hand, its mouth towards the right
const POT_UP: Vector3 = Vector3(0.80, 0.58, 0.10)
const DRESS_POT: Vector3 = Vector3(-0.030, -0.130, -0.50)      # held across, his own forearm before him
const DRINK_FROM: Vector3 = Vector3(0.055, -0.120, -0.33)     # of the vial's mouth, before he drinks...
const MOUTH_AT: Vector3 = Vector3(0.010, -0.105, -0.115)      # ...and when he does
## How far a hand may turn off its hold for the wrist's sake (CraftHands.take), degrees; what is not named: HOLD_LOOSE_DEG.
const LOOSE_DEG: Dictionary[StringName, float] = {&"dip": 70.0, &"dip_again": 70.0, &"rub": 60.0, &"rub_again": 60.0, &"down": 120.0}
const HOLD_LOOSE_DEG: float = 16.0
const COAT_SHADER: String = "res://shaders/craft_coat.gdshader"

var kind: Kind = Kind.DRINK
var hands: CraftHands

var _player: Player
var _item: StringName
var _aside: HandsAside = HandsAside.new()
var _view: BrewViewTuning
var _length: float = 2.0
var _clock: float = 0.0
var _vessel: Node3D
var _pot: bool = false
var _rounded: StringName = &""                                 # the hand whose next hold is a round one: its elbow goes where that wants it
var _on: Transform3D = Transform3D.IDENTITY                   # the hand's grip on the vessel, the vessel's frame
var _weapon: Node3D
var _fist: StringName = FIST
var _stroke: Vector2 = Vector2(0.1, 0.4)
var _hold_up: float = 0.0                                     # the fist is so far up the weapon
var _shot: Node3D
var _shot_m: float = 0.7
var _stream: PourStream
var _filled: float = 0.62
var _materials: Array[ShaderMaterial] = []
var _coat: ShaderMaterial
var _coated: Node3D                                          # what is coated: the weapon, the arrow, the arms
var _spread: float = 0.0                                      # how far it is coated
var _leaving: float = -1.0


## Both hands go to `item`; it takes `seconds`.
static func begin(player: Player, item: StringName, seconds: float) -> UseGesture:
	var g: UseGesture = UseGesture.new()
	g.name = "UseGesture"
	g._player = player
	g._item = item
	g._length = seconds
	player.get_parent().add_child(g)
	g._begin()
	return g


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _exit_tree() -> void:
	if is_instance_valid(_coated):
		_overlay(null)
	_coat = null
	if is_instance_valid(_player) and _player.is_inside_tree():
		_aside.give_back(false)


func _begin() -> void:
	_view = load(BrewViewTuning.PATH) as BrewViewTuning
	var def: ItemDef = Content.item(_item)
	var held: WeaponDef = _player.combat.weapon
	match def.use_kind:
		Craft.DRESS:
			kind = Kind.DRESS
		Craft.DRINK:
			kind = Kind.DRINK
		_:
			var shoots: bool = [PlayerRanged.Kind.BOW, PlayerRanged.Kind.CROSSBOW].has(PlayerRanged.kind_of(held))
			kind = Kind.SHOT if shoots else Kind.BLADE
	_pot = _view.pot_outputs.has(_item)
	_vessel = BrewThings.scene("paste_pot" if _pot else "vial")
	add_child(_vessel)
	_open_vessel()
	if held != null and kind == Kind.BLADE:
		_weapon = _player.combat.rig.copy_of(held)
		_fist = FpRig.fist_of(held)
		add_child(_weapon)
		var point: float = _player.combat.rig.length_of(held)
		_hold_up = maxf(point - LONG_M, 0.0) if held.hands >= 2 else 0.0
		var far: float = minf(point - _hold_up - 0.025, NEAR_M + 0.40)
		_stroke = Vector2(maxf(far - STROKE_M, NEAR_M), far)
	elif kind == Kind.SHOT:
		var bow: bool = PlayerRanged.kind_of(held) == PlayerRanged.Kind.BOW
		_shot = ProjectileModel.build(Content.get_def(PlayerRanged.SPEC_ARROW if bow else PlayerRanged.SPEC_BOLT) as ProjectileSpec)
		_shot_m = ProjectileModel.length_of(_shot)
		add_child(_shot)
	hands = CraftHands.new()
	add_child(hands)
	hands.setup()
	var both: bool = kind != Kind.DRINK
	if both:
		_aside.light = LaidLight.set_down(_player, _player, _player.global_transform * Transform3D(Basis.IDENTITY, BELT), false)
	_aside.take(_player, both)
	hands.arms.set_arm_shown(L, both)
	hands.stand(CraftHands.shoulders_of(_eye(), SHOULDERS))
	for side: StringName in FpArms.SIDES:
		hands.place(side, _below(side))
	_follow(0.0)


## The time is up, or it was stopped (`at_once`: he is thrown down). The hands go and the weapon comes back.
func end(at_once: bool) -> void:
	if at_once:
		_aside.give_back(false)
		queue_free()
	elif _leaving < 0.0:
		_leaving = 0.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		queue_free()
		return
	_aside.tick()
	if _leaving < 0.0:
		return
	_leaving += delta
	if HandsAside.at_once(_player, _player.state_id):
		end(true)
	elif _leaving >= _view.leave_s * (0.35 if _clock >= _length * 0.95 else 1.0):
		_aside.give_back(true)
		queue_free()


func _process(delta: float) -> void:
	if hands == null or not is_instance_valid(_player):
		return
	_clock += delta
	hands.stand(CraftHands.shoulders_of(_eye(), SHOULDERS))
	_follow(delta)
	hands.pose_arms(delta)


## Where he looks from, as it is drawn now, without the nod of the head: what he holds stays where his body is.
func _eye() -> Transform3D:
	var camera: Transform3D = _player.camera.get_global_transform_interpolated()
	var turn: Vector3 = camera.basis.get_euler()
	return Transform3D(Basis.from_euler(Vector3(clampf(turn.x, -0.45, 0.30), turn.y, 0.0)), camera.origin)


func _below(side: StringName) -> Transform3D:
	var out: float = 1.0 if side == R else -1.0
	return _eye() * CraftHands.frame(Vector3(0.24 * out, -0.55, -0.16), Vector3(-0.3 * out, 0.6, -0.7), Vector3(out, 0.5, 0.2))


func _take(delta: float, side: StringName, key: StringName, at: Transform3D, pose: StringName, seconds: float, lift: float = 0.0) -> void:
	var pole: Vector3 = POLE
	if side == L:
		pole.x = -pole.x
	if _rounded == side:
		pole = hands.pole_of(side)
		_rounded = &""
	hands.take(delta, side, key, _eye() * at, pose, seconds, lift, pole, LOOSE_DEG[key] if LOOSE_DEG.has(key) else HOLD_LOOSE_DEG)


func _follow(delta: float) -> void:
	var t: float = clampf(_clock / maxf(_length, 0.1), 0.0, 1.0)
	if _leaving >= 0.0 or t > OUT_AT:
		_go(delta)
		return
	match kind:
		Kind.BLADE:
			_blade(delta, t)
		Kind.SHOT:
			_dip(delta, t)
		Kind.DRESS:
			_dress(delta, t)
		Kind.DRINK:
			_drink(delta, t)


func _go(delta: float) -> void:
	for side: StringName in FpArms.SIDES:
		var pose: StringName = _vessel_pose() if side == _vessel_side() else ((_fist if kind == Kind.BLADE else &"pinch") if side == R else &"relaxed")
		hands.take(delta, side, &"down", _below(side), pose, _length * (1.0 - OUT_AT) + 0.06, 0.0, POLE * Vector3(1.0 if side == R else -1.0, 1.0, 1.0),
				LOOSE_DEG[&"down"])
	if _stream != null:
		_stream.run(delta, false, Vector3.ZERO, Vector3.ZERO)
	_carry()
	if _coat != null and kind != Kind.DRESS:
		var at: Transform3D = hands.grip_of(R)
		_coat.set_shader_parameter(&"fist", at.origin)
		_coat.set_shader_parameter(&"axis", at.basis.y * (-1.0 if kind == Kind.SHOT and _pot else 1.0))
		_coat.set_shader_parameter(&"across", at.basis.x)


# --- the four of them ----------------------------------------------------------------------------------------------------------------------------

func _vessel_side() -> StringName:
	return R if kind == Kind.DRINK else L


func _vessel_pose() -> StringName:
	return &"mortar_hold" if _pot else &"vial_hold"


## The hand's grip on the vessel that stands at `stood` (the frame of the look), the same frame: round it as the forearm comes.
func _held_vessel(stood: Transform3D) -> Transform3D:
	if kind == Kind.DRINK:                                                     # near the face the elbow hangs: the forearm from below, never into the sleeve's mouth
		_on = CraftHands.frame(_view.vial_grip_at, Vector3.UP, Vector3(1.0, 0.0, 0.35))
		return stood * _on
	var side: StringName = _vessel_side()
	var centre: Vector3 = stood * (Vector3(0.0, 0.030, 0.0) if _pot else _view.vial_grip_at)
	var grip: Transform3D = _round(side, centre, stood.basis.y, _view.pot_radius if _pot else 0.0)
	_on = stood.affine_inverse() * grip
	return grip


## Round a thing, the frame of the look.
func _round(side: StringName, centre: Vector3, along: Vector3, radius: float = 0.0) -> Transform3D:
	var eye: Transform3D = _eye()
	_rounded = side
	return eye.affine_inverse() * hands.round_hold(side, eye * centre, eye.basis * along, POLE * Vector3(1.0 if side == R else -1.0, 1.0, 1.0), radius)


## The vessel stands at `at` (the frame of the look) with its mouth towards `up`, turned about it by `yaw`.
func _stand_vessel(at: Vector3, up: Vector3, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Quaternion(Vector3.UP, up.normalized())) * Basis(Vector3.UP, yaw), at)


## What the hands hold goes with them.
func _carry() -> void:
	_vessel.global_transform = hands.grip_of(_vessel_side()) * _on.affine_inverse()
	if _weapon != null:
		_weapon.global_transform = hands.grip_of(R) * Transform3D(Basis.IDENTITY, Vector3(0.0, -_hold_up, 0.0))
	if _shot != null:
		# built with its point at the origin and its feathers to +Z; the thumb is on the side of the point, or of the feathers when it is dipped from above
		var to: float = -1.0 if _pot else 1.0
		_shot.global_transform = hands.grip_of(R) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * to), Vector3(0.0, _shot_grip_m() * to, 0.0))


## The fingers hold the shaft so far from its point.
func _shot_grip_m() -> float:
	return minf(_shot_m * 0.42, 0.27 if _pot else 0.24)


## A hand at `at` with its fingers towards `fingers` and its back towards `back` (the frame of the look).
static func _reaching(side: StringName, at: Vector3, fingers: Vector3, back: Vector3) -> Transform3D:
	var f: Vector3 = fingers.normalized()
	var b: Vector3 = (back - f * f.dot(back)).normalized()
	return CraftHands.frame(at, b.cross(f) * (1.0 if side == R else -1.0), b)


## Paste: the pot is there, and its lip goes along the flat, out and back, and leaves its smear. Hemlock: the vial over it, dripping.
func _blade(delta: float, t: float) -> void:
	var held: Transform3D = CraftHands.frame(BLADE_GRIP, BLADE_ALONG, BLADE_BACK)
	held.origin += Vector3(0.0, 0.006 * sin(_clock * 5.0), 0.0)
	_take(delta, R, &"blade", held, _fist, 0.44)
	_treat(delta, t, held, _stroke, _weapon)


## The vessel in the left hand along `held`, from `stroke.x` to `stroke.y` of the hand's grip.
func _treat(delta: float, t: float, held: Transform3D, stroke: Vector2, what: Node3D) -> void:
	if t < 0.25:
		_take(delta, L, &"shown", _held_vessel(_stand_vessel(SHOWN_AT, Vector3(0.22, 1.0, 0.20))), _vessel_pose(), 0.40, 0.03)
		_carry()
		return
	var s: float = clampf((t - 0.33) / (OUT_AT - 0.35), 0.0, 1.0)
	var there: float = 0.5 - 0.5 * cos(TAU * s * (0.78 if _pot else 0.5))
	var along: float = lerpf(stroke.x, stroke.y, there)
	var on_it: Vector3 = held * Vector3(0.0, along, 0.0)
	var flat: Vector3 = held.basis.z
	var way: Vector3 = held.basis.y
	var stood: Transform3D
	if _pot:
		# its mouth against the near edge of the steel, on its side: no wrist holds it upside down
		var up: Vector3 = (-flat * 0.35 + way * 0.50 + held.basis.x * 0.70).normalized()
		stood = _stand_vessel(on_it + flat * 0.022 - up * 0.058, up, 0.4)
	else:
		var tip: Vector3 = Vector3(0.78, -0.12 - 0.20 * s, 0.05)
		stood = _stand_vessel(on_it + flat * 0.070 - tip.normalized() * 0.096, tip)
	_take(delta, L, &"vessel", _held_vessel(stood), _vessel_pose(), 0.30, 0.02)
	_carry()
	if s > 0.0:
		_spread = maxf(_spread, along)
	var at: Transform3D = hands.grip_of(R)
	_coat_on(what, at.origin, at.basis.y, at.basis.x, stroke.x - 0.012, _spread)
	if _pot:
		return
	_level(lerpf(0.66, 0.30, s))
	var mouth: Vector3 = _vessel.global_transform * Vector3(0.0, 0.096, 0.0)
	var runs: bool = s > 0.04 and s < 0.94 and hands.arrived(L)
	if _stream == null:
		_stream = PourStream.new()
		add_child(_stream)
		_stream.dress(_tint(), _view.stream_value, _view.stream_m * 0.6)
	_stream.run(delta, runs, mouth, Vector3(mouth.x, (_eye() * on_it).y, mouth.z))


## The head of an arrow or a bolt in the pot, turned in it, out, and in again; or under the vial.
func _dip(delta: float, t: float) -> void:
	if not _pot:
		var held: Transform3D = _round(R, ARROW_GRIP, ARROW_ALONG)
		_take(delta, R, &"shaft", held, &"pinch", 0.44)
		_treat(delta, t, held, Vector2(_shot_grip_m() - 0.075, _shot_grip_m() - 0.012), _shot)
		return
	var tipped: float = smoothstep(0.18, 0.34, t)                             # upright first: he sees what it is
	var up: Vector3 = POT_UP.normalized()
	var stood: Transform3D = _stand_vessel(SHOWN_AT.lerp(POT_AT, tipped), Vector3(0.2, 1.0, 0.2).lerp(up, tipped))
	_take(delta, L, &"vessel", _held_vessel(stood), _vessel_pose(), 0.42)
	var mouth: Vector3 = _stand_vessel(POT_AT, up) * Vector3(0.0, 0.0555, 0.0)
	var s: float = clampf((t - 0.28) / (OUT_AT - 0.28), 0.0, 1.0)
	var deep: float = smoothstep(0.0, 0.18, s) * (1.0 - smoothstep(0.38, 0.52, s)) + smoothstep(0.52, 0.66, s) * (1.0 - smoothstep(0.84, 1.0, s))
	var point: Vector3 = mouth + up * lerpf(0.055, -0.034, deep)
	point += Vector3(0.0, cos(_clock * 11.0), sin(_clock * 11.0)) * 0.007 * deep
	_take(delta, R, &"shaft", _round(R, point + up * _shot_grip_m(), up), &"pinch", 0.44)
	_carry()
	if s > 0.12:
		var at: Transform3D = hands.grip_of(R)
		_coat_on(_shot, at.origin, -at.basis.y, at.basis.x, _shot_grip_m() - 0.034, _shot_grip_m() + 0.02)


## Two fingers take the paste out of the pot and draw it along the hurt arm, twice.
func _dress(delta: float, t: float) -> void:
	var stood: Transform3D = _stand_vessel(DRESS_POT, Vector3(0.28, 1.0, 0.24))
	_take(delta, L, &"vessel", _held_vessel(stood), _vessel_pose(), 0.40)
	var again: bool = t >= 0.52
	var from: float = 0.64 if again else 0.32
	if t < from:
		var circle: Vector3 = Vector3(cos(_clock * 9.0), 0.0, sin(_clock * 9.0)) * 0.007
		var dip: Transform3D = _reaching(R, stood * Vector3(0.0, 0.058, 0.0) + circle, Vector3(-0.60, -0.62, -0.42), Vector3(-0.05, 0.80, -0.45))
		_take(delta, R, &"dip_again" if again else &"dip", dip, &"pinch", 0.26 if again else 0.40, 0.05)
	else:
		var s: float = clampf((t - from) / 0.17, 0.0, 1.0)
		var wrist: Vector3 = hands.arms.wrist_world(L)
		var arm: Vector3 = hands.arms.skeleton.global_transform * hands.arms.sides[L].elbow - wrist
		var look: Transform3D = _eye()
		var skin: Vector3 = look.basis * Vector3(0.10, 0.85, 0.50)
		skin = (skin - arm.normalized() * arm.normalized().dot(skin)).normalized()
		var way: float = lerpf(0.0, 0.24, smoothstep(0.15, 1.0, s))
		var on_it: Vector3 = look.affine_inverse() * (wrist + arm * way + skin * 0.045)
		_take(delta, R, &"rub_again" if again else &"rub", _reaching(R, on_it, Vector3(-0.80, -0.40, -0.45), Vector3(-0.10, 0.85, -0.10)), &"pinch", 0.22, 0.03)
		if s > 0.15:
			_spread = maxf(_spread, arm.length() * way)
		_coat_on(hands.arms, wrist, arm.normalized(), arm.normalized().cross(skin), 0.0, _spread, 0.075)
	_carry()


## Before his eyes, then up to the mouth and its foot high, the head back, and down.
func _drink(delta: float, t: float) -> void:
	var s: float = smoothstep(0.34, 0.60, t)
	var up: Vector3 = Vector3(-0.16, 1.0, 0.10).lerp(Vector3(-0.06, -0.40, 0.92), s)
	var stood: Transform3D = _stand_vessel(DRINK_FROM.lerp(MOUTH_AT, smoothstep(0.28, 0.50, t)) - up.normalized() * 0.096, up)
	_take(delta, R, &"vessel", _held_vessel(stood), _vessel_pose(), 0.42)
	_level(lerpf(0.66, 0.02, smoothstep(0.42, 0.78, t)))
	_carry()


## What was spread on `what`, from `from` to `to` metres along `axis` from `fist` (world).
func _coat_on(what: Node3D, fist: Vector3, axis: Vector3, across: Vector3, from: float, to: float, radius: float = 1.0) -> void:
	if what == null:
		return
	if _coat == null:
		_coat = ShaderMaterial.new()
		_coat.shader = load(COAT_SHADER) as Shader
		_coat.set_shader_parameter(&"tint", _tint())
		_coat.set_shader_parameter(&"wet", 0.0 if _pot else 1.0)
		_coated = what
		_overlay(_coat)
	_coat.set_shader_parameter(&"radius", radius)
	_coat.set_shader_parameter(&"fist", fist)
	_coat.set_shader_parameter(&"axis", axis.normalized())
	_coat.set_shader_parameter(&"across", across.normalized())
	_coat.set_shader_parameter(&"from_m", from)
	_coat.set_shader_parameter(&"to_m", to)


func _overlay(material: ShaderMaterial) -> void:
	for node: Node in _coated.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = material


# --- the vessel -------------------------------------------------------------------------------------------------------------------------------------

## Cork and lid are off, and in it is what it is.
func _open_vessel() -> void:
	for shut: String in ["Cork", "Lid", "LidOn"]:
		var own: Node3D = BrewThings.part(_vessel, shut)
		if own != null:
			own.visible = false
	var fluid: MeshInstance3D = BrewThings.part(_vessel, "Fill" if _pot else "Liquid") as MeshInstance3D
	if fluid == null:
		return
	fluid.visible = true
	var own_material: ShaderMaterial = fluid.get_active_material(0) as ShaderMaterial
	if own_material == null:
		return
	own_material = own_material.duplicate() as ShaderMaterial
	fluid.material_override = own_material
	_materials.append(own_material)
	own_material.set_shader_parameter(&"tint", _tint())
	if not _pot:
		own_material.set_shader_parameter(&"value", _view.vial_value)
		own_material.set_shader_parameter(&"hue_keep", _view.vial_hue_keep)
	_level(0.66)


func _tint() -> Color:
	return _view.tints[_item] if _view.tints.has(_item) else Color(0.3, 0.3, 0.2)


func _level(share: float) -> void:
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter(&"fill", share)
