class_name HeldFlame
extends OmniLight3D
## Flame light of a held lantern or torch (art-direction.md 2.2, 8). Colour, range and energy are set in the scene:
## lantern 9 m, almost steady, torch 7 m with flicker. The node is in group `lamp`, so LampRegistry decides about its shadow.
## It moves as every flame does (FlameMotion, MOOD-17): energy, colour and the light's place; never the range.
## `flicker_depth` 0 is the lantern behind its panes, above 0 an open torch flame.

@export var base_energy: float = 1.0
@export_range(0.0, 1.0, 0.01) var flicker_depth: float = 0.0   # 0 = steady (lantern); fraction of base_energy
@export var flicker_hz: float = 7.0
@export var lit: bool = true : set = set_lit

## Another writer's share of the energy (PlayerLantern raising and lowering it).
var share: float = 1.0
## The flame's factor on the energy as last drawn.
var motion: float = 1.0
## The motion as last drawn, for the flame that is seen (TorchFlame).
var drawn: FlameMotion.Sample = FlameMotion.Sample.new()

var _time: float = 0.0
var _phase: float = 0.0
var _color: Color = Color.WHITE
var _home: Vector3 = Vector3.ZERO
var _put: Vector3 = Vector3.INF


func _ready() -> void:
	_phase = float(absi(hash(String(name) + str(get_path()))) % 6283) / 10.0
	_color = light_color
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
	var s: FlameMotion.Sample = FlameMotion.sample(_time, _phase, FlameMotion.Kind.TORCH if flicker_depth > 0.0 else FlameMotion.Kind.LANTERN)
	drawn = s
	motion = flicker_of(s, flicker_depth)
	var to: Vector3 = _home + s.offset if lit else _home
	if not position.is_equal_approx(to):
		position = to
	_put = to
	if not lit:
		return
	light_energy = base_energy * share * motion
	light_color = FlameMotion.tint(_color, motion / maxf(1.0 - flicker_depth * 0.5, 0.01))


## The factor on the energy: a lantern swings a little round 1; a torch stays within 1 - depth .. 1, mean 1 - depth / 2.
static func flicker_of(s: FlameMotion.Sample, depth: float) -> float:
	if depth <= 0.0:
		return s.energy
	var swing: float = clampf((s.energy - 1.0) / FlameMotion.reach(FlameMotion.Kind.TORCH), -1.0, 1.0)
	return 1.0 - depth * 0.5 + depth * 0.5 * swing


## Pure: 1.0 minus up to `depth` at `t` seconds (never brighter than the base, never below 1 - depth).
static func flicker_factor(t: float, _hz: float, depth: float) -> float:
	return flicker_of(FlameMotion.sample(t, 1.0, FlameMotion.Kind.TORCH), depth)
