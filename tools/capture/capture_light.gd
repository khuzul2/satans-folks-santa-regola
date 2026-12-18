class_name CaptureLight
extends RefCounted
## Placeholder day/dusk/night light settings for captures (art-direction.md 2.2). The real
## WorldEnvironmentController (M1-02) will replace this; nothing in the game uses it.

const NIGHT_HEX: String = "#7F93AD"

class HourKey extends RefCounted:
	var hour: float = 0.0
	var key_color: Color = Color.WHITE
	var key_energy: float = 1.0
	var elevation_deg: float = 45.0
	var visibility_m: float = 100.0
	var ambient_energy: float = 0.3


static func _key(h: float, color_hex: String, energy: float, elevation: float, vis: float, ambient: float) -> HourKey:
	var k: HourKey = HourKey.new()
	k.hour = h
	k.key_color = Color.html(color_hex)
	k.key_energy = energy
	k.elevation_deg = elevation
	k.visibility_m = vis
	k.ambient_energy = ambient
	return k


static func _keys() -> Array[HourKey]:
	var list: Array[HourKey] = []
	list.append(_key(0.0, NIGHT_HEX, 0.10, 40.0, 45.0, 0.06))
	list.append(_key(5.0, NIGHT_HEX, 0.10, 40.0, 45.0, 0.06))
	list.append(_key(6.5, "#C9A48A", 0.8, 8.0, 60.0, 0.4))
	list.append(_key(9.0, "#B9C0C6", 2.0, 35.0, 220.0, 0.9))
	list.append(_key(12.0, "#B9C0C6", 2.2, 50.0, 220.0, 1.0))
	list.append(_key(16.5, "#B9C0C6", 2.0, 35.0, 220.0, 0.9))
	list.append(_key(19.0, "#B0673F", 0.9, 7.0, 120.0, 0.25))
	list.append(_key(20.5, "#3F4A5C", 0.15, 3.0, 80.0, 0.1))
	list.append(_key(21.5, NIGHT_HEX, 0.10, 40.0, 45.0, 0.06))
	list.append(_key(24.0, NIGHT_HEX, 0.10, 40.0, 45.0, 0.06))
	return list


static func apply(env: Environment, sun: DirectionalLight3D, hour: float, fog_on: bool) -> void:
	var keys: Array[HourKey] = _keys()
	var h: float = fposmod(hour, 24.0)
	var lo: HourKey = keys[0]
	var hi: HourKey = keys[keys.size() - 1]
	for i: int in range(keys.size() - 1):
		if h >= keys[i].hour and h <= keys[i + 1].hour:
			lo = keys[i]
			hi = keys[i + 1]
			break
	var span: float = maxf(hi.hour - lo.hour, 0.0001)
	var t: float = clampf((h - lo.hour) / span, 0.0, 1.0)
	var key_color: Color = lo.key_color.lerp(hi.key_color, t)
	var energy: float = lerpf(lo.key_energy, hi.key_energy, t)
	var elevation: float = lerpf(lo.elevation_deg, hi.elevation_deg, t)
	var vis: float = lerpf(lo.visibility_m, hi.visibility_m, t)
	var ambient: float = lerpf(lo.ambient_energy, hi.ambient_energy, t)

	sun.light_color = key_color
	sun.light_energy = energy
	sun.rotation_degrees = Vector3(-elevation, -35.0, 0.0)

	var fog_color: Color = Color.html("#6E7B86")
	var fog_energy: float = clampf(energy * 0.5 + ambient, 0.03, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.background_mode = Environment.BG_COLOR
	env.background_color = fog_color * fog_energy
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = fog_color
	env.ambient_light_energy = ambient
	env.fog_enabled = fog_on
	env.volumetric_fog_enabled = fog_on
	if fog_on:
		env.fog_light_color = fog_color
		env.fog_light_energy = fog_energy
		env.fog_density = 2.5 / vis
		env.fog_aerial_perspective = 0.0
		env.volumetric_fog_density = 4.0 / vis
		env.volumetric_fog_albedo = fog_color
		env.volumetric_fog_length = 96.0
		env.volumetric_fog_ambient_inject = 0.5
		env.volumetric_fog_gi_inject = 0.0
