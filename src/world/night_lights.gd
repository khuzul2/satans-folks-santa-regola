class_name NightLights
extends Node
## Lights and glowing glass of a place that burn from dusk to dawn: lamps (group `lamp`, so LampRegistry
## and the weather's range multiplier still manage them) and emissive materials. Ramps 16:30-19:00 up
## and 05:30-07:30 down on the Clock; checks four times a second.

@export var lights: Array[Light3D] = []
@export var materials: Array[StandardMaterial3D] = []
@export var ramp_up_from: float = 16.5
@export var ramp_up_to: float = 19.0
@export var ramp_down_from: float = 5.5
@export var ramp_down_to: float = 7.5
## When set (tests, captures) the hour is not read from the Clock.
@export var hour_override: float = -1.0

var _base_energy: Array[float] = []
var _base_emission: Array[float] = []
var _left: float = 0.0
var level: float = 0.0


func _ready() -> void:
	for l: Light3D in lights:
		_base_energy.append(l.light_energy)
	for m: StandardMaterial3D in materials:
		_base_emission.append(m.emission_energy_multiplier)
	apply(_level_at(_hour()))


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = 0.25
	var target: float = _level_at(_hour())
	if not is_equal_approx(target, level):
		apply(target)


func _hour() -> float:
	return hour_override if hour_override >= 0.0 else Clock.now_hours()


## 0 in daylight, 1 at night.
func _level_at(hour: float) -> float:
	if hour >= ramp_up_from:
		return smoothstep(ramp_up_from, ramp_up_to, hour)
	return 1.0 - smoothstep(ramp_down_from, ramp_down_to, hour)


func apply(value: float) -> void:
	level = value
	for i: int in range(lights.size()):
		lights[i].light_energy = _base_energy[i] * value
		lights[i].visible = value > 0.01
	for i: int in range(materials.size()):
		materials[i].emission_energy_multiplier = _base_emission[i] * value
