class_name DayWindow
extends Node3D
## MOOD-12 (trial): by day one small window lights the rented room. A probe takes the sky's ambient light out of the
## room, a shadowless spot lays a soft grey patch under the window, dust hangs in it. No global light in real time and no
## shadow map. All of it follows the sky (hour and weather) and is gone when the night's one flame takes over (MOOD-3):
## its share is what RoomFlames has not yet given to the night. tools/world/build_inn.gd makes the children.

var tuning: DayWindowTuning
var _probe: ReflectionProbe
var _patch: SpotLight3D
var _dust: GPUParticles3D
var _dust_material: StandardMaterial3D
var _curve: NightLightsCurve


func _ready() -> void:
	tuning = load(DayWindowTuning.PATH) as DayWindowTuning
	_curve = load(NightLights.CURVE_PATH) as NightLightsCurve
	_probe = get_node("Probe") as ReflectionProbe
	_patch = get_node("Patch") as SpotLight3D
	_dust = get_node("Dust") as GPUParticles3D
	var quad: QuadMesh = _dust.draw_pass_1 as QuadMesh
	_dust_material = (quad.material as StandardMaterial3D).duplicate() as StandardMaterial3D
	_dust.material_override = _dust_material
	_patch.spot_range = tuning.patch_range_m
	_patch.spot_angle = tuning.patch_angle_deg
	_patch.spot_angle_attenuation = tuning.patch_softness
	_patch.light_color = tuning.patch_color


## The day's share, 1 by day and 0 in the night.
static func day_share(hour: float, curve: NightLightsCurve) -> float:
	return 1.0 - curve.level(hour, 0.5)


## The sky's brightness, linear, which the hour and the weather set.
static func sky_of(key: LightKey) -> float:
	return key.sky_horizon_color.srgb_to_linear().get_luminance() * key.sky_energy


func _process(_delta: float) -> void:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if controller != null and controller.last != null:
		update(controller.hour(), sky_of(controller.last), controller.environment)


## Writes the room's light for `hour` under a sky of brightness `sky` (tests call it directly). `outside` is the world's
## environment: the probe's ambient light runs into its values as the day goes out, so nothing steps.
func update(hour: float, sky: float, outside: Environment) -> void:
	var day: float = day_share(hour, _curve)
	var bright: float = clampf(sky / maxf(tuning.sky_at_full, 0.001), 0.0, 1.0)
	_probe.visible = day > 0.001
	_probe.intensity = day
	var inside: Color = tuning.room_ambient * (tuning.room_ambient_energy * bright)
	var out: Color = outside.ambient_light_color * outside.ambient_light_energy
	var mixed: Color = out.lerp(inside, day)
	var energy: float = maxf(maxf(mixed.r, maxf(mixed.g, mixed.b)), 0.0001)
	_probe.ambient_color = Color(mixed.r / energy, mixed.g / energy, mixed.b / energy)
	_probe.ambient_color_energy = energy
	_patch.light_energy = tuning.patch_energy * bright * day
	_patch.visible = _patch.light_energy > 0.01
	_dust.visible = _patch.visible
	_dust_material.albedo_color = Color(tuning.patch_color, tuning.dust_alpha * bright * day)
