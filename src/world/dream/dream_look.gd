class_name DreamLook
extends RefCounted
## The Dream's two looks (PM1-D1), chosen at run time so the human can pick at the taste gate:
##   MIRROR  "Drowned mirror": the water is a perfect planar mirror, the sky is the village upside down.
##   SMOKE   "Smoke and ember vision": layered umber smoke, floating church fragments, embers, far candles.
## Choose with the console (`dream_look mirror|smoke`), the launch argument `--dream-look=mirror|smoke`, or
## `DreamLook.default_kind`. This class builds the Environment of a look; DreamDressing builds its objects.

enum Kind { MIRROR, SMOKE }

const SKY_MIRROR: String = "res://shaders/dream_sky_mirror.gdshader"
const SKY_SMOKE: String = "res://shaders/dream_sky_smoke.gdshader"
const FOG_SHADER: String = "res://shaders/dream_fog.gdshader"

## The look the game ships with (the director's pick after the taste gate).
static var default_kind: Kind = Kind.MIRROR


static func kind_from_args() -> Kind:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dream-look="):
			return parse(a.substr(13))
	return default_kind


static func parse(text: String) -> Kind:
	var t: String = text.strip_edges().to_lower()
	if t.begins_with("smoke") or t == "b":
		return Kind.SMOKE
	return Kind.MIRROR


static func kind_name(kind: Kind) -> String:
	return "smoke" if kind == Kind.SMOKE else "mirror"


## The horizon colour the water and the sky meet in.
static func horizon_color(kind: Kind) -> Color:
	return Color(0.14, 0.095, 0.07) if kind == Kind.MIRROR else Color(0.105, 0.088, 0.078)


## The Environment shown while the Dream is up (pushed over the world's).
static func environment(kind: Kind) -> Environment:
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var sky_mat: ShaderMaterial = ShaderMaterial.new()
	sky_mat.shader = load(SKY_MIRROR if kind == Kind.MIRROR else SKY_SMOKE) as Shader
	sky_mat.set_shader_parameter(&"horizon_color", horizon_color(kind))
	sky_mat.set_shader_parameter(&"village_visibility", 0.0)     # the real village hangs there now (DreamVillage)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 0.6 if kind == Kind.MIRROR else 1.0
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.7
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.85
	env.adjustment_contrast = 1.08
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.volumetric_fog_enabled = true
	env.volumetric_fog_gi_inject = 0.0
	env.volumetric_fog_emission = Color.BLACK
	env.volumetric_fog_emission_energy = 0.0
	if kind == Kind.MIRROR:
		env.ambient_light_color = Color(0.42, 0.30, 0.22)
		env.ambient_light_energy = 0.9
		env.fog_light_color = horizon_color(kind)
		env.fog_density = 0.006
		env.fog_sky_affect = 0.0
		env.volumetric_fog_density = 0.004
		env.volumetric_fog_albedo = Color(0.30, 0.22, 0.16)
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_ambient_inject = 0.2
	else:
		env.adjustment_saturation = 0.5
		env.ambient_light_color = Color(0.34, 0.28, 0.23)
		env.ambient_light_energy = 0.9
		env.fog_light_color = horizon_color(kind)
		env.fog_density = 0.014
		env.fog_sky_affect = 0.35
		env.volumetric_fog_density = 0.004
		env.volumetric_fog_albedo = Color(0.40, 0.31, 0.24)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 90.0
		env.volumetric_fog_ambient_inject = 0.12
	return env


## The environment the mirror camera renders with: no volumetric fog (too dear twice), linear tone mapping (the
## main view tone maps the water again), same sky and depth fog.
static func reflection_environment(base: Environment) -> Environment:
	var env: Environment = base.duplicate() as Environment
	env.volumetric_fog_enabled = false
	env.glow_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.7
	env.adjustment_enabled = false
	return env


## The smoke volume(s) of a look.
static func build_fog_volumes(parent: Node3D, kind: Kind) -> void:
	var fog: FogVolume = FogVolume.new()
	fog.name = "Smoke"
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(FOG_SHADER) as Shader
	if kind == Kind.MIRROR:
		# a low mist lying on the water, thicker under the church, thin everywhere else
		fog.size = Vector3(60.0, 9.0, 110.0)
		fog.position = Vector3(0.0, 3.5, -20.0)
		mat.set_shader_parameter(&"base_density", 0.012)
		mat.set_shader_parameter(&"variation", 0.9)
		mat.set_shader_parameter(&"low_bias", 0.9)
		mat.set_shader_parameter(&"smoke_albedo", Color(0.30, 0.22, 0.17))
		mat.set_shader_parameter(&"glow_amount", 0.0)
	else:
		fog.size = Vector3(90.0, 26.0, 150.0)
		fog.position = Vector3(0.0, 8.0, -24.0)
		mat.set_shader_parameter(&"base_density", 0.034)
		mat.set_shader_parameter(&"variation", 1.0)
		mat.set_shader_parameter(&"low_bias", 0.5)
		mat.set_shader_parameter(&"smoke_albedo", Color(0.40, 0.31, 0.24))
		mat.set_shader_parameter(&"glow_amount", 1.0)
	fog.material = mat
	parent.add_child(fog)
