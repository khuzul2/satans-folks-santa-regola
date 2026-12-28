class_name LeafGreen
extends RefCounted
## The slight green of the vegetation by day (art-direction.md 2.3). Only vegetation shaders and materials take it, so the
## film grade, its tables and everything else in the world are untouched. By night the weight is 0 and every colour is the
## authored one.

const TINT: StringName = &"tint"

static var _base: Dictionary = {}   # material path -> authored Color
static var _spec: Dictionary = {}   # material path -> authored metallic_specular
static var _mats: Dictionary = {}   # material path -> Material, held: a reload from disk would drop the green
static var _glow: Dictionary = {}   # material path -> authored emission
## How much of the shade's glow the hour of the last weight() allows: apply() is given the weight alone.
static var _glow_share: float = 1.0


## 0 by night, 1 by day; wet_fade takes some of it off wet leaves (0: rain light and wetness mute it enough).
static func weight(hour: float, wetness: float, t: LeafGreenTuning) -> float:
	var h: float = fposmod(hour, 24.0)
	var day: float = smoothstep(t.dawn_from, t.dawn_full, h) * (1.0 - smoothstep(t.dusk_from, t.dusk_gone, h))
	_glow_share = 1.0 - smoothstep(t.glow_evening_from, t.glow_evening_gone, h)
	return day * (1.0 - t.wet_fade * clampf(wetness, 0.0, 1.0))


## Sets the shader globals and the engine materials for weight `w`.
static func apply(w: float, t: LeafGreenTuning) -> void:
	RenderingServer.global_shader_parameter_set(&"g_leaf_green", w)
	RenderingServer.global_shader_parameter_set(&"g_leaf_hue", t.leaf_hue)
	for path: String in t.day_colors:
		if not _base.has(path):
			var loaded: Material = load(path) as Material
			_mats[path] = loaded
			_base[path] = _color_of(loaded)
		var mat: Material = _mats[path]
		var base: Color = _base[path]
		var day: Color = t.day_colors[path]
		if t.glow_albedo.has(path):
			var under_glow: Color = t.glow_albedo[path]
			day = day.lerp(under_glow, _glow_share)
		var out: Color = base if w <= 0.0 else (day if w >= 1.0 else base.lerp(day, w))
		if _color_of(mat) != out:
			_set_color(mat, out)
	for path: String in t.shade_glow:
		var lit: Material = _mats[path]
		var shaded: BaseMaterial3D = lit as BaseMaterial3D
		if not _glow.has(path):
			_glow[path] = shaded.emission
		var authored_glow: Color = _glow[path]
		var full: Color = t.shade_glow[path]
		var share: float = w * _glow_share
		var glow: Color = authored_glow if share <= 0.0 else authored_glow.lerp(full, share)
		if shaded.emission != glow:
			shaded.emission = glow
		# the glow is its own light, so it goes down (and up) with the weather's; the albedo beneath takes that by itself
		var energy: float = 1.0 if share <= 0.0 else _light_now(t)
		if shaded.emission_energy_multiplier != energy:
			shaded.emission_energy_multiplier = energy
	for path: String in t.matte_materials:
		var held: Material = _mats[path]
		var std: BaseMaterial3D = held as BaseMaterial3D
		if not _spec.has(path):
			_spec[path] = std.metallic_specular
		var authored_spec: float = _spec[path]
		var spec: float = authored_spec if w <= 0.0 else lerpf(authored_spec, t.day_specular, w)
		if std.metallic_specular != spec:
			std.metallic_specular = spec


## The light the weather and the Shadow grade leave on a crown, 1 under a clear sky: the running controller's factors on
## sun and ambient, mixed by glow_sun_share. 1 without a controller.
static func _light_now(t: LeafGreenTuning) -> float:
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	if env == null:
		return 1.0
	var layer: LightKey = env._current_weather_layer()
	var grade: LightKey = env._current_grade()
	var hour: float = env.hour()
	var sun: float = layer.sun_energy_mul * grade.sun_energy_mul
	var ambient: float = layer.ambient_mul * grade.ambient_mul * env.drizzle_ambient_mul(hour) * env.rain_ambient_mul(hour) * env.rain_sky_mul(hour)
	return lerpf(ambient, sun, t.glow_sun_share)


## The authored colour of a material, also while the green is on it. Whoever copies a colour from a vegetation material
## takes this one: a copy of the day colour would keep the green all night.
static func authored(mat: Material) -> Color:
	if _base.has(mat.resource_path):
		return _base[mat.resource_path]
	return _color_of(mat)


static func _color_of(mat: Material) -> Color:
	var std: BaseMaterial3D = mat as BaseMaterial3D
	if std != null:
		return std.albedo_color
	var tint: Color = (mat as ShaderMaterial).get_shader_parameter(TINT)
	return tint


static func _set_color(mat: Material, c: Color) -> void:
	var std: BaseMaterial3D = mat as BaseMaterial3D
	if std != null:
		std.albedo_color = c
	else:
		(mat as ShaderMaterial).set_shader_parameter(TINT, c)
