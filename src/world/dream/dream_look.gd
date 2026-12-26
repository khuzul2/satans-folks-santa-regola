class_name DreamLook
extends RefCounted
## The Dream's look, "cold moonlight" (art-direction.md 7; chosen by the owner, 2026-12-26): a church hung over a
## calm mirror of water in a pale blue-grey haze, the village upside down behind it. This class builds the
## Environment and the church's mist; DreamLight, DreamWater, DreamCandles and DreamVillage build the rest.

const SKY_SHADER: String = "res://shaders/dream_sky.gdshader"
## The haze: the sky, the far water and the depth fog all end in this one colour.
const HAZE: Color = Color(0.33, 0.37, 0.41)
const EXPOSURE: float = 1.55
## The mirror is written linear and toned again by the main view: this exposure makes the reflection read bright.
const MIRROR_EXPOSURE: float = 1.7
const FOG_ALBEDO: Color = Color(0.8, 0.85, 0.9)
const GLOW_LEVELS: PackedFloat32Array = [0.0, 0.3, 0.7, 1.0, 1.0, 0.8, 0.5]
## The mist lies inside the church only: over the whole space it would hide the village.
const MIST_SIZE: Vector3 = Vector3(24.0, 17.0, 58.0)
const MIST_AT: Vector3 = Vector3(0.0, 8.0, -22.0)
const MIST_DENSITY: float = 0.016


## The Environment shown while the Dream is up (pushed over the world's).
static func environment() -> Environment:
	var env: Environment = Environment.new()
	var sky_mat: ShaderMaterial = ShaderMaterial.new()
	sky_mat.shader = load(SKY_SHADER) as Shader
	sky_mat.set_shader_parameter(&"haze_color", HAZE)
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.55, 0.70)
	env.ambient_light_energy = 0.28
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = EXPOSURE
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.85
	env.adjustment_contrast = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.8
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for i: int in range(GLOW_LEVELS.size()):
		env.set_glow_level(i, GLOW_LEVELS[i])
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = HAZE
	env.fog_light_energy = 1.0
	env.fog_density = 0.0019                       # thin: the village stays readable
	env.fog_sky_affect = 0.0
	env.fog_height = DreamWorld.DEPTH_M + 0.6      # world height: a little thicker on the water
	env.fog_height_density = 0.02
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0               # only the church's FogVolume (church_mist)
	env.volumetric_fog_albedo = FOG_ALBEDO
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 75.0
	env.volumetric_fog_gi_inject = 0.0
	env.volumetric_fog_ambient_inject = 0.0
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	return env


## The environment the mirror camera renders with: no volumetric fog, ambient occlusion or glow (too dear twice),
## linear tone mapping (the main view tone maps the water again), same sky and depth fog.
static func reflection_environment(base: Environment) -> Environment:
	var env: Environment = base.duplicate() as Environment
	env.volumetric_fog_enabled = false
	env.ssao_enabled = false
	env.glow_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = MIRROR_EXPOSURE
	env.adjustment_enabled = false
	return env


## The mist inside the church, in which the moon's shafts show.
static func church_mist() -> FogVolume:
	var fog: FogVolume = FogVolume.new()
	fog.name = "Mist"
	fog.size = MIST_SIZE
	fog.position = MIST_AT
	var mat: FogMaterial = FogMaterial.new()
	mat.density = MIST_DENSITY
	mat.albedo = FOG_ALBEDO
	mat.edge_fade = 0.25
	fog.material = mat
	return fog
