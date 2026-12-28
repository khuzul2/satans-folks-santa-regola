class_name SkyDome
extends RefCounted
## What the sky is drawn with (shaders/valley_sky.gdshader). The WorldEnvironmentController keeps writing its
## ProceduralSkyMaterial, which others read; this copies it into the shader, only when a value has changed, so that the
## engine does not build the reflection radiance again for nothing.

const SHADER: String = "res://shaders/valley_sky.gdshader"
const CLOUDS: String = "res://assets/forged/textures/tex_sky_clouds/clouds.webp"
const MOON: String = "res://assets/forged/textures/tex_sky_moon/moon.webp"
const CURVE_FACTOR: float = 0.6    # ProceduralSkyMaterial: the shader's exponent is this over the curve

var material: ShaderMaterial = ShaderMaterial.new()
var _set: Dictionary = {}          # parameter -> the value last written


func _init() -> void:
	material.shader = load(SHADER) as Shader
	material.set_shader_parameter(&"cloud_tex", load(CLOUDS) as Texture2D)
	material.set_shader_parameter(&"moon_tex", load(MOON) as Texture2D)


## 0-1: how much cloud the hour shows (LOOK-7): full by day, fainter at dawn and dusk, none at night (`night` is the
## night's share of the hour).
static func cloud_weight(hour: float, night: float, t: LightTuning) -> float:
	var h: float = fposmod(hour, 24.0)
	var day: float = smoothstep(t.cloud_day_in_from, t.cloud_day_in_to, h) * (1.0 - smoothstep(t.cloud_day_out_from, t.cloud_day_out_to, h))
	return lerpf(t.cloud_twilight, 1.0, day) * (1.0 - night)


## How far the clouds have turned round the valley at `hour`, in whole turns: in steps, so that the sky is not drawn anew
## every frame.
static func cloud_drift(hour: float, t: LightTuning) -> float:
	return t.cloud_noon_turn + (snappedf(fposmod(hour, 24.0), t.cloud_step_h) - 12.0) * t.cloud_turns_per_hour


## 0-1: how much of the moon is seen (`moonlit` is the moonlit night's weight): it is gone at the highest Shadow (art direction 4).
static func moon_shown(moonlit: float, shadow_level: float) -> float:
	return moonlit * (1.0 - clampf(shadow_level - 5.0, 0.0, 1.0))


## `clouds` 0-1 and `drift` as above; `moon` 0-1: the moonlit night's glow at the foot of the sky (LOOK-6), numbers in `land`.
func sync(from: ProceduralSkyMaterial, clouds: float, drift: float, moon: float, t: LightTuning, land: FarLandTuning) -> void:
	var energy: float = from.sky_energy_multiplier
	_put(&"sky_top_color", _scaled(from.sky_top_color, energy))
	_put(&"sky_horizon_color", _scaled(from.sky_horizon_color, energy))
	_put(&"inv_sky_curve", CURVE_FACTOR / from.sky_curve)
	_put(&"ground_bottom_color", _scaled(from.ground_bottom_color, from.ground_energy_multiplier))
	_put(&"ground_horizon_color", _scaled(from.ground_horizon_color, from.ground_energy_multiplier))
	_put(&"inv_ground_curve", CURVE_FACTOR / from.ground_curve)
	_put(&"cloud_weight", snappedf(clouds, 0.005))
	_put(&"cloud_drift", drift if clouds > 0.0 else 0.0)
	_put(&"cloud_depth", t.cloud_depth)
	_put(&"moon_glow", moon)
	_put(&"moon_glow_color", land.moon_sky_color)
	_put(&"moon_glow_height", Vector2(land.moon_sky_full_y, land.moon_sky_none_y))
	_put(&"moon_radius", deg_to_rad(land.moon_radius_deg))
	_put(&"moon_disc", land.moon_disc)
	_put(&"moon_light_color", land.moon_light_color)
	_put(&"moon_halo", land.moon_halo)
	_put(&"moon_reach", deg_to_rad(land.moon_reach_deg))
	_put(&"moon_torn", land.moon_torn)
	_put(&"moon_thin_max", land.moon_thin_max)
	_put(&"moon_cover", land.moon_cover)
	_put(&"moon_follow", land.moon_follow)


static func _scaled(c: Color, energy: float) -> Color:
	return Color(c.r * energy, c.g * energy, c.b * energy, 1.0)


func _put(name: StringName, value: Variant) -> void:
	if _set.get(name) == value:
		return
	_set[name] = value
	material.set_shader_parameter(name, value)
