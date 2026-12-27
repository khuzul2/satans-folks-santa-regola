class_name NightLights
extends Node
## The one script that puts a place's lights on the clock: lamps (group `lamp`, so LampRegistry and the weather's
## range multiplier keep managing them), emissive materials (the inn's glass) and the window glow panes
## (scenes/world/buildings/glow.gdshader, fed through its per-instance `night_level`). The curve is
## content/world/night_lights.tres (NightLightsCurve): lights come on one by one between ~19:00 and 20:30, each
## building at a start drawn from the hash of its node path. Without exports it finds the `lamp` lights below its
## parent and the parent's `Glow` mesh itself. A light with meta `day_floor` keeps that share by day (the forge fire).

const GROUP: StringName = &"night_lights"
const CURVE_PATH: String = "res://content/world/night_lights.tres"
const GLOW_PARAM: StringName = &"night_level"
const DAWN_PARAM: StringName = &"dawn_level"
const REFRESH_S: float = 0.25

@export var lights: Array[Light3D] = []
@export var materials: Array[StandardMaterial3D] = []
@export var glow_meshes: Array[GeometryInstance3D] = []
## When set (tests, captures) the hour is not read from the Clock.
@export var hour_override: float = -1.0

var level: float = -1.0
var key01: float = 0.0
var dawn: float = -1.0
var hush: float = 0.0                   # share of the window glow shut away (SkyHunt); lamps are not touched
var _curve: NightLightsCurve
var _base_energy: Array[float] = []
var _day_floor: Array[float] = []
var _base_emission: Array[float] = []
var _left: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_curve = load(CURVE_PATH) as NightLightsCurve
	if _curve == null:
		_curve = NightLightsCurve.new()
	var parent: Node = get_parent()
	key01 = NightLightsCurve.key_from(String(parent.get_path()) if parent != null else String(name))
	if lights.is_empty() and materials.is_empty() and glow_meshes.is_empty() and parent != null:
		_discover(parent)
	for l: Light3D in lights:
		l.add_to_group(GroupNames.LAMP)
		_base_energy.append(l.light_energy)
		var floor_meta: Variant = l.get_meta(&"day_floor", 0.0)
		_day_floor.append(floor_meta if floor_meta is float else 0.0)
	for m: StandardMaterial3D in materials:
		_base_emission.append(m.emission_energy_multiplier)
	apply(level_at(_hour()))
	_apply_dawn(_curve.dawn(_hour()))


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = REFRESH_S
	var target: float = level_at(_hour())
	if not is_equal_approx(target, level):
		apply(target)
	var glow_now: float = _curve.dawn(_hour())
	if not is_equal_approx(glow_now, dawn):
		_apply_dawn(glow_now)


func _apply_dawn(value: float) -> void:
	dawn = value
	for g: GeometryInstance3D in glow_meshes:
		g.set_instance_shader_parameter(DAWN_PARAM, value)


func _hour() -> float:
	return hour_override if hour_override >= 0.0 else Clock.now_hours()


## 0 by day, 1 at night for this place, on the shared curve.
func level_at(hour: float) -> float:
	return _curve.level(hour, key01)


## Drives every light and glass of the place to `value` (0 off, 1 full).
func apply(value: float) -> void:
	level = value
	for i: int in range(lights.size()):
		var share: float = maxf(value, _day_floor[i])
		lights[i].light_energy = _base_energy[i] * share
		lights[i].visible = share > 0.01
	for i: int in range(materials.size()):
		materials[i].emission_energy_multiplier = _base_emission[i] * value
	for g: GeometryInstance3D in glow_meshes:
		g.set_instance_shader_parameter(GLOW_PARAM, value * (1.0 - hush))


func set_hush(amount: float) -> void:
	if is_equal_approx(amount, hush):
		return
	hush = amount
	for g: GeometryInstance3D in glow_meshes:
		g.set_instance_shader_parameter(GLOW_PARAM, level * (1.0 - hush))


func _discover(root: Node) -> void:
	for node: Node in root.find_children("*", "Light3D", true, false):
		if node.is_in_group(GroupNames.LAMP):
			lights.append(node as Light3D)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi != null and mi.name == &"Glow":
			glow_meshes.append(mi)
