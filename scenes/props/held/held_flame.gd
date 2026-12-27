class_name HeldFlame
extends OmniLight3D
## Flame light of a held lantern or torch (art-direction.md 2.2, 8). Colour, range and energy are set in the scene:
## lantern 9 m, almost steady, torch 7 m with flicker. The node is in group `lamp`, so LampRegistry decides about its shadow.
## It moves as every flame does (FlameMotion, MOOD-17): energy, colour and the light's place; never the range.
## `flicker_depth` 0 is the lantern behind its panes, above 0 an open torch flame.
## A tell may take the flame over (`override_color`): it then gutters in that colour as it always has, without moving.

@export var base_energy: float = 1.0
@export_range(0.0, 1.0, 0.01) var flicker_depth: float = 0.0   # 0 = steady (lantern); fraction of base_energy
@export var flicker_hz: float = 7.0              # the rate of a guttering flame (override_color); scenes set it
@export var lit: bool = true : set = set_lit

## Another writer's share of the energy (PlayerLantern raising and lowering it).
var share: float = 1.0
## The flame's factor on the energy as last drawn.
var motion: float = 1.0
## The motion as last drawn, for the flame that is seen (TorchFlame).
var drawn: FlameMotion.Sample = FlameMotion.Sample.new()
## The colour of a tell that has the flame (TellEyes); alpha 0: the flame's own.
var override_color: Color = Color(0.0, 0.0, 0.0, 0.0)
## The authored colour, which the motion only shifts.
var base_color: Color = Color.WHITE

var _time: float = 0.0
var _phase: float = 0.0
var _far_m: float = 0.0
var _shadow_hz: float = 0.0
var _slot: int = -1
var _home: Vector3 = Vector3.ZERO
var _put: Vector3 = Vector3.INF


func _ready() -> void:
	_phase = float(absi(hash(String(name) + str(get_path()))) % 6283) / 10.0
	base_color = light_color
	var flames: LivingFlameTuning = load(LivingFlameTuning.PATH) as LivingFlameTuning
	_far_m = flames.flame_far_m
	_shadow_hz = flames.shadow_move_hz
	motion = 1.0 - flicker_depth * 0.5      # a torch burns at this share on average
	light_energy = base_energy * motion if lit else 0.0


## Taken out of a hand (dropped, reparented): nobody lowers it any more.
func _exit_tree() -> void:
	share = 1.0


func set_lit(value: bool) -> void:
	lit = value
	visible = value
	light_energy = base_energy * share * motion if value else 0.0


func _process(delta: float) -> void:
	_time += delta
	if not position.is_equal_approx(_put):
		_home = position      # the scene or whoever holds it placed the light: that is its place
	var guttering: bool = override_color.a > 0.0
	if not lit or guttering or not is_visible_in_tree() or FlameMotion.unseen(self, _far_m):
		_stand()
		if lit and guttering:
			motion = gutter_factor(_time + _phase, flicker_hz, flicker_depth)
			light_energy = base_energy * share * motion
			light_color = override_color
		return
	FlameMotion.sample(_time, _phase, FlameMotion.Kind.TORCH if flicker_depth > 0.0 else FlameMotion.Kind.LANTERN, drawn)
	motion = flicker_of(drawn, flicker_depth)
	if FlameMotion.drawn_now() > 0.0:      # something near draws every flame to it: the light and the seen flame both
		drawn.offset = FlameMotion.pulled_offset(global_position, drawn.offset, get_parent() as Node3D)
		drawn.lean = FlameMotion.pulled_lean(global_position, drawn.lean)
	var to: Vector3 = _home + drawn.offset
	var slot: int = FlameMotion.move_slot(self, _time, _phase, _shadow_hz)
	if slot < 0 or slot != _slot:
		if not position.is_equal_approx(to):
			position = to
		_put = to
	_slot = slot
	light_energy = base_energy * share * motion
	light_color = own_color()


## The light goes back to its place and the flame rests (once: nothing is written when it already does).
func _stand() -> void:
	if not position.is_equal_approx(_home):
		position = _home
	_put = _home
	_slot = -1
	FlameMotion.rest(drawn)


## Its own colour at this moment's motion.
func own_color() -> Color:
	return FlameMotion.tint(base_color, motion / maxf(1.0 - flicker_depth * 0.5, 0.01))


## Where the light stands without the flame's travel (local), for the rules.
func home_position() -> Vector3:
	return _home if position.is_equal_approx(_put) else position


## The guttering of a tell's flame: 1.0 minus up to `depth`, at `hz` (a lantern's 0 Hz holds still, dimmed).
static func gutter_factor(t: float, hz: float, depth: float) -> float:
	var w: float = TAU * hz
	var v: float = 0.5 + 0.28 * sin(w * t) + 0.14 * sin(w * 2.31 * t + 1.3) + 0.08 * sin(w * 4.77 * t + 2.9)
	return 1.0 - depth * clampf(1.0 - v, 0.0, 1.0)


## The factor on the energy: a lantern swings a little round 1; a torch stays within 1 - depth .. 1, mean 1 - depth / 2.
static func flicker_of(s: FlameMotion.Sample, depth: float) -> float:
	if depth <= 0.0:
		return s.energy
	var swing: float = clampf((s.energy - 1.0) / FlameMotion.reach(FlameMotion.Kind.TORCH), -1.0, 1.0)
	return 1.0 - depth * 0.5 + depth * 0.5 * swing


## Pure: 1.0 minus up to `depth` at `t` seconds (never brighter than the base, never below 1 - depth).
static func flicker_factor(t: float, _hz: float, depth: float) -> float:
	return flicker_of(FlameMotion.sample(t, 1.0, FlameMotion.Kind.TORCH), depth)
