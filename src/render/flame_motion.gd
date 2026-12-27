class_name FlameMotion
extends RefCounted
## MOOD-17: the one motion of every flame (art-direction.md 10). A pure function of time and a seed: slow uneven noise, now
## and then a draught that bends the flame and lets it recover, no beat. Whoever owns a flame asks it and writes the result
## to the light's energy and colour, the light's place and the card's shape, so they agree. No random numbers.

enum Kind { CANDLE, HEARTH, FORGE, TORCH, LANTERN }

class Sample:
	var energy: float = 1.0          # factor on the light's energy, mean 1.0 over time
	var lean: Vector2 = Vector2.ZERO # sideways lean of the flame's tip (x, z), share of its height
	var height: float = 1.0          # factor on the flame's height
	var offset: Vector3 = Vector3.ZERO   # where the light source went, metres
	var draught: float = 0.0         # 0 .. 1, how much a draught has hold of it

## Per kind: [swing of the energy, dip in a draught, slow rate Hz, quick rate Hz, lean, lean in a draught, swing of the
## height, travel of the light in metres, tremble of the tip]. Both rates stay under three flashes a second.
static var SHAPE: Dictionary[int, PackedFloat32Array] = {
	Kind.CANDLE: PackedFloat32Array([0.16, 0.20, 1.1, 2.8, 0.16, 0.40, 0.18, 0.016, 0.06]),
	Kind.HEARTH: PackedFloat32Array([0.22, 0.16, 1.1, 2.8, 0.16, 0.26, 0.26, 0.050, 0.0]),
	Kind.FORGE: PackedFloat32Array([0.18, 0.14, 1.0, 2.6, 0.12, 0.20, 0.22, 0.040, 0.0]),
	Kind.TORCH: PackedFloat32Array([0.22, 0.22, 1.3, 2.8, 0.18, 0.36, 0.26, 0.020, 0.0]),
	Kind.LANTERN: PackedFloat32Array([0.10, 0.06, 0.9, 2.4, 0.06, 0.10, 0.10, 0.006, 0.0]),
}
const DRAUGHT_WINDOW_S: float = 7.0      # at most one draught in each window
const DRAUGHT_CHANCE: float = 0.45
const DRAUGHT_MIN_S: float = 1.4
const DRAUGHT_MAX_S: float = 2.8
const DRAUGHT_ATTACK: float = 0.3        # share of the draught that bends; the rest recovers
const QUICK_SHARE: float = 0.5          # of the swing, from the quick noise
const TREMBLE_HZ: float = 7.0
const FROZEN_TIME: float = 10.0          # the shaders' time in a capture, so that pictures compare

static var _frozen: int = -1             # -1 not looked yet, 0 alive, 1 still

## What draws the flames to it (VoiceSign, studio/talk/plan.md step 2): 0 = nothing does, and it costs one comparison.
static var _pull: float = 0.0
static var _pull_at: Vector3 = Vector3.ZERO
static var _pull_radius_m: float = 0.0
static var _pull_lean: float = 0.0
static var _pull_move_m: float = 0.0


## Every flame within `radius_m` of `at` leans towards it by `weight` (0 to 1), whatever the draught does: the tip by `lean`
## of its height, the light by `move_m`. Weight 0 lets them go.
static func draw_to(at: Vector3, weight: float, radius_m: float = 0.0, lean: float = 0.0, move_m: float = 0.0) -> void:
	_pull = clampf(weight, 0.0, 1.0)
	_pull_at = at
	_pull_radius_m = radius_m
	_pull_lean = lean
	_pull_move_m = move_m


static func drawn_now() -> float:
	return _pull


## The flat way from a flame at `from` to what draws it; ZERO when nothing does, or it is out of reach.
static func towards(from: Vector3) -> Vector3:
	if _pull <= 0.0 or from.distance_squared_to(_pull_at) > _pull_radius_m * _pull_radius_m:
		return Vector3.ZERO
	return Vector3(_pull_at.x - from.x, 0.0, _pull_at.z - from.z).normalized()


## The lean of a flame's tip at `from` (world x, z): `lean` of its own, or drawn over.
static func pulled_lean(from: Vector3, lean: Vector2) -> Vector2:
	if _pull <= 0.0:
		return lean
	var way: Vector3 = towards(from)
	return lean if way == Vector3.ZERO else lean.lerp(Vector2(way.x, way.z) * _pull_lean, _pull)


## The same of the light's travel, in the frame of the light's `parent`.
static func pulled_offset(from: Vector3, offset: Vector3, parent: Node3D) -> Vector3:
	if _pull <= 0.0:
		return offset
	var way: Vector3 = towards(from)
	if way == Vector3.ZERO:
		return offset
	if parent != null:
		way = (parent.global_basis.inverse() * way).normalized()
	return offset.lerp(way * _pull_move_m, _pull)


## Where a lamp stands for the rules: its place without the flame's few millimetres of travel. Whoever moves a lamp's light
## answers for it (HeldFlame) or leaves the place on it (HOME, local). Anything else is where it is.
const HOME: StringName = &"flame_home"


static func home_of(light: Node3D) -> Vector3:
	var held: HeldFlame = light as HeldFlame
	var local: Vector3 = light.position
	if held != null:
		local = held.home_position()
	elif light.has_meta(HOME):
		local = light.get_meta(HOME)
	else:
		return light.global_position
	var parent: Node3D = light.get_parent() as Node3D
	return parent.global_transform * local if parent != null else local


## Frame order (process_priority). NightLights (0) writes a lamp's share of the evening; a flame's writer must come after it,
## or the frame it writes in shows the lamp without its flame. The hearth (InnDressing) hands its factor to RoomFlames.
const ORDER_FIRE: int = 1
const ORDER_FLAMES: int = 2


## The time slot in which a shadow lamp's place was last due, when its moves are held to `hz` (a moving lamp's shadow is
## drawn anew). -1: write every frame (no limit, or no shadow). The seed staggers the lamps over the frames.
static func move_slot(light: Light3D, t: float, seed_value: float, hz: float) -> int:
	if hz <= 0.0 or not light.shadow_enabled:
		return -1
	return floori(t * hz + fposmod(seed_value, 1.0))


## True when the current camera is farther than `far_m` from `node`: its flame may rest. No camera: nothing is far.
static func unseen(node: Node3D, far_m: float) -> bool:
	if not node.is_inside_tree():
		return false
	var camera: Camera3D = node.get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_squared_to(node.global_position) > far_m * far_m


## Captures see still flames, so that before and after pictures compare; --flame-live (clips, frame times) wakes them.
static func frozen() -> bool:
	if _frozen < 0:
		_frozen = 0
		for arg: String in OS.get_cmdline_args():
			if arg.begins_with("res://tools/capture/") and not OS.get_cmdline_user_args().has("--flame-live"):
				_frozen = 1
	return _frozen == 1


## For tests: hold or wake every flame.
static func set_frozen(value: bool) -> void:
	_frozen = 1 if value else 0


static func seed_of(key: String) -> float:
	return float(absi(key.hash()) % 100000) / 97.0


## The flame `seed_value` of `kind` at `t` seconds; the resting flame while frozen. `into` is written and returned if given,
## so that a flame asked every frame makes no new object.
static func sample(t: float, seed_value: float, kind: Kind, into: Sample = null) -> Sample:
	var out: Sample = into if into != null else Sample.new()
	rest(out)
	if frozen():
		return out
	var k: PackedFloat32Array = SHAPE[kind]
	var slow: float = _noise(t * k[2], seed_value)
	var quick: float = _noise(t * k[3], seed_value + 17.0)
	var swing: float = slow * (1.0 - QUICK_SHARE) + quick * QUICK_SHARE
	var window: float = floorf(t / DRAUGHT_WINDOW_S + _hash(seed_value, 0.5))
	var at_s: float = (t / DRAUGHT_WINDOW_S + _hash(seed_value, 0.5) - window) * DRAUGHT_WINDOW_S
	var length: float = lerpf(DRAUGHT_MIN_S, DRAUGHT_MAX_S, _hash(window, seed_value + 3.0))
	var x: float = (at_s - _hash(window, seed_value + 5.0) * (DRAUGHT_WINDOW_S - length)) / length
	if _hash(window, seed_value + 7.0) < DRAUGHT_CHANCE and x > 0.0 and x < 1.0:
		out.draught = smoothstep(0.0, DRAUGHT_ATTACK, x) * (1.0 - smoothstep(DRAUGHT_ATTACK, 1.0, x))
	# a draught's envelope averages a half over its length: what it takes on average is given back
	var mean_dip: float = k[1] * DRAUGHT_CHANCE * (DRAUGHT_MIN_S + DRAUGHT_MAX_S) * 0.25 / DRAUGHT_WINDOW_S
	out.energy = 1.0 + k[0] * swing - k[1] * out.draught + mean_dip
	var way: float = _hash(window, seed_value + 11.0) * TAU
	var side: Vector2 = Vector2(_noise(t * k[2] * 1.3, seed_value + 29.0), _noise(t * k[2] * 1.1, seed_value + 41.0))
	out.lean = side * k[4] + Vector2.from_angle(way) * k[5] * out.draught
	if k[8] > 0.0:
		# short trembles, now and then: the tip only, never the light's energy
		var fit: float = smoothstep(0.35, 0.75, _noise(t * 0.45, seed_value + 53.0))
		out.lean.x += sin(t * TAU * TREMBLE_HZ + seed_value) * k[8] * fit
	out.height = 1.0 + k[6] * (quick * 0.6 + slow * 0.4) - k[6] * out.draught
	var move: Vector3 = Vector3(side.x, _noise(t * k[3], seed_value + 61.0) * 0.5, side.y)
	move += Vector3(out.lean.x, 0.0, out.lean.y)
	out.offset = (move * k[7]).limit_length(k[7])
	return out


## A flame at rest.
static func rest(s: Sample) -> void:
	s.energy = 1.0
	s.lean = Vector2.ZERO
	s.height = 1.0
	s.offset = Vector3.ZERO
	s.draught = 0.0


## The largest amount `sample().energy` leaves 1.0 by.
static func reach(kind: Kind) -> float:
	return SHAPE[kind][0] + SHAPE[kind][1]


## A dimmer flame (`factor` under 1) is redder, a brighter one a touch more yellow. The hue stays amber (26-36 degrees).
static func tint(color: Color, factor: float) -> Color:
	var d: float = clampf(factor - 1.0, -0.2, 0.2)
	return Color(color.r, color.g * (1.0 + 0.18 * d), color.b * (1.0 + 0.3 * d), color.a)


## The energy of a lamp that burns at `energy` under `factor`. A lamp at or under `rule` (RoomFlameTuning.rule_energy) is
## left alone, and no motion takes a burning lamp down to it: the rules that read lamps see no flicker.
static func lamp_energy(energy: float, factor: float, rule: float) -> float:
	if energy <= rule:
		return energy
	return maxf(energy * factor, minf(energy, rule * 1.2))


## Smooth value noise in -1 .. 1, mean 0.
static func _noise(x: float, seed_value: float) -> float:
	var i: float = floorf(x)
	var f: float = x - i
	f = f * f * (3.0 - 2.0 * f)
	return lerpf(_hash(i, seed_value), _hash(i + 1.0, seed_value), f) * 2.0 - 1.0


static func _hash(a: float, b: float) -> float:
	var h: float = sin(a * 127.1 + b * 311.7) * 43758.5453
	return h - floorf(h)
