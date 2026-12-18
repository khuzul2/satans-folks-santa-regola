class_name NightLamp
extends OmniLight3D
## A village lamp that burns from dusk to dawn (M1-10). Group `lamp` (LampRegistry gives the nearest ones their
## shadows; WeatherSystem scales the range in rain); this node only fades light_energy with the hour of day, on the same
## curve as the lit window panes (scenes/world/buildings/glow.gdshader): on from 16.8 h to 18.8 h, off from 5.0 h to 6.8 h.
## `day_floor` keeps a share of the light by day (the forge fire never goes out).

const GROUP: StringName = &"lamp"
const DUSK_FROM: float = 16.8
const DUSK_TO: float = 18.8
const DAWN_FROM: float = 5.0
const DAWN_TO: float = 6.8
const REFRESH_S: float = 0.25

@export var day_floor: float = 0.0

var _base_energy: float = 1.0
var _left: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_base_energy = light_energy
	_apply(Clock.now_hours())


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = REFRESH_S
	_apply(Clock.now_hours())


## 0 by day, 1 at night, smooth at dusk and dawn.
static func night_factor(hour: float) -> float:
	var h: float = fposmod(hour, 24.0)
	var dusk: float = smoothstep(DUSK_FROM, DUSK_TO, h)
	var dawn: float = 1.0 - smoothstep(DAWN_FROM, DAWN_TO, h)
	return maxf(dusk, dawn)


func _apply(hour: float) -> void:
	var share: float = maxf(night_factor(hour), day_floor)
	light_energy = _base_energy * share
	visible = share > 0.01
