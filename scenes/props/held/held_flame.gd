class_name HeldFlame
extends OmniLight3D
## Flame light of a held lantern or torch (art-direction.md 2.2, 8). Colour, range and energy are set in the scene:
## lantern 9 m steady, torch 7 m with flicker. The node is in group `lamp`, so LampRegistry decides about its shadow.
## Flicker is a sum of three incommensurate sines with a per-node phase: deterministic, no random numbers.

@export var base_energy: float = 1.0
@export_range(0.0, 1.0, 0.01) var flicker_depth: float = 0.0   # 0 = steady (lantern); fraction of base_energy
@export var flicker_hz: float = 7.0
@export var lit: bool = true : set = set_lit

var _time: float = 0.0
var _phase: float = 0.0


func _ready() -> void:
	_phase = float(absi(hash(String(name) + str(get_path()))) % 6283) / 1000.0
	light_energy = base_energy if lit else 0.0
	set_process(flicker_depth > 0.0)


func set_lit(value: bool) -> void:
	lit = value
	visible = value
	light_energy = base_energy if value else 0.0


func _process(delta: float) -> void:
	_time += delta
	if not lit:
		return
	light_energy = base_energy * flicker_factor(_time + _phase, flicker_hz, flicker_depth)


## Pure: 1.0 minus up to `depth` (never brighter than the base, never below 1 - depth).
static func flicker_factor(t: float, hz: float, depth: float) -> float:
	var w: float = TAU * hz
	var v: float = 0.5 + 0.28 * sin(w * t) + 0.14 * sin(w * 2.31 * t + 1.3) + 0.08 * sin(w * 4.77 * t + 2.9)
	return 1.0 - depth * clampf(1.0 - v, 0.0, 1.0)
