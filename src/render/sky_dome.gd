class_name SkyDome
extends RefCounted
## What the sky is drawn with (shaders/valley_sky.gdshader). The WorldEnvironmentController keeps writing its
## ProceduralSkyMaterial, which others read; this copies it into the shader, only when a value has changed, so that the
## engine does not build the reflection radiance again for nothing.

const SHADER: String = "res://shaders/valley_sky.gdshader"
const CURVE_FACTOR: float = 0.6    # ProceduralSkyMaterial: the shader's exponent is this over the curve

var material: ShaderMaterial = ShaderMaterial.new()
var _set: Dictionary = {}          # parameter -> the value last written


func _init() -> void:
	material.shader = load(SHADER) as Shader


## `moon` 0-1: the moonlit night's glow at the foot of the sky (LOOK-6), numbers in `land`.
func sync(from: ProceduralSkyMaterial, moon: float, land: FarLandTuning) -> void:
	var energy: float = from.sky_energy_multiplier
	_put(&"sky_top_color", _scaled(from.sky_top_color, energy))
	_put(&"sky_horizon_color", _scaled(from.sky_horizon_color, energy))
	_put(&"inv_sky_curve", CURVE_FACTOR / from.sky_curve)
	_put(&"ground_bottom_color", _scaled(from.ground_bottom_color, from.ground_energy_multiplier))
	_put(&"ground_horizon_color", _scaled(from.ground_horizon_color, from.ground_energy_multiplier))
	_put(&"inv_ground_curve", CURVE_FACTOR / from.ground_curve)
	_put(&"moon_glow", moon)
	_put(&"moon_glow_color", land.moon_sky_color)
	_put(&"moon_glow_height", Vector2(land.moon_sky_full_y, land.moon_sky_none_y))


static func _scaled(c: Color, energy: float) -> Color:
	return Color(c.r * energy, c.g * energy, c.b * energy, 1.0)


func _put(name: StringName, value: Variant) -> void:
	if _set.get(name) == value:
		return
	_set[name] = value
	material.set_shader_parameter(name, value)
