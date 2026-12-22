class_name FarHaze
extends Node
## Feeds the far-hill materials (backdrop ring, far trees and terrain, shaders/far_fog.gdshaderinc) with the depth fog of the
## running environment. The WorldEnvironmentController adds it; it reads the environment and never writes it.

const TUNING_PATH: String = "res://content/light/far_land_tuning.tres"
const TREE_SHADER: String = "res://shaders/far_tree.gdshader"
const TERRAIN_MATERIAL: String = "res://scenes/world/terrain_master.tres"
const STAND_IN_SHADER: String = "res://shaders/far_terrain.gdshader"
const TREE_ATLAS: String = "res://assets/forged/textures/billboards/tree_atlas.png"
const BACKDROP_MESHES: Array[String] = [
	"res://scenes/world/chunks/backdrop_near.res",
	"res://scenes/world/chunks/backdrop_mid.res",
	"res://scenes/world/chunks/backdrop_far.res",
]

static var _trees: Dictionary = {}       # grows: bool -> ShaderMaterial
static var _stand_in: ShaderMaterial

var controller: WorldEnvironmentController
var _tuning: FarLandTuning
var _materials: Array[ShaderMaterial] = []


## The shared far-tree material. `grows`: trees of the slice, which rise out of the ground with camera distance.
static func tree_material(grows: bool) -> ShaderMaterial:
	if not _trees.has(grows):
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = load(TREE_SHADER) as Shader
		mat.set_shader_parameter(&"atlas", load(TREE_ATLAS) as Texture2D)
		if grows:
			var t: FarLandTuning = load(TUNING_PATH) as FarLandTuning
			mat.set_shader_parameter(&"grow_from", t.grow_begin)
			mat.set_shader_parameter(&"grow_to", t.grow_end)
		_trees[grows] = mat
	var found: ShaderMaterial = _trees[grows]
	return found


## The shared material of the terrain stand-ins: a small shader with the terrain material's maps and colours.
static func stand_in_material() -> ShaderMaterial:
	if _stand_in == null:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = load(STAND_IN_SHADER) as Shader
		var terrain: ShaderMaterial = load(TERRAIN_MATERIAL) as ShaderMaterial
		for info: Dictionary in mat.shader.get_shader_uniform_list():
			var name: StringName = StringName(JsonUtil.get_string(info, "name"))
			var value: Variant = terrain.get_shader_parameter(name)
			if value != null:
				mat.set_shader_parameter(name, value)
		_stand_in = mat
	return _stand_in


## 0-1: how much the daylight layering of the ridges applies (none at night, at dusk or in thick weather).
static func day_weight(sky_luminance: float, fog_end: float, t: FarLandTuning) -> float:
	return smoothstep(t.day_sky_lo, t.day_sky_hi, sky_luminance) * smoothstep(t.clear_end_lo, t.clear_end_hi, fog_end)


func _ready() -> void:
	_tuning = load(TUNING_PATH) as FarLandTuning
	for path: String in BACKDROP_MESHES:
		var mesh: Mesh = load(path) as Mesh
		_materials.append(mesh.surface_get_material(0) as ShaderMaterial)
	_materials.append(load(TERRAIN_MATERIAL) as ShaderMaterial)
	_materials.append(tree_material(true))
	_materials.append(tree_material(false))
	_materials.append(stand_in_material())


func _process(_delta: float) -> void:
	sync()


func sync() -> void:
	if controller == null or controller.environment == null:
		return
	var env: Environment = controller.environment
	var fog: Color = env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	var material: ProceduralSkyMaterial = controller.sky_material
	var horizon: Color = material.sky_horizon_color.srgb_to_linear() * material.sky_energy_multiplier
	var top: Color = material.sky_top_color.srgb_to_linear() * material.sky_energy_multiplier
	var sky: float = horizon.lerp(top, _tuning.sky_elevation_mix).get_luminance()
	var day: float = day_weight(sky, env.fog_depth_end, _tuning)
	for mat: ShaderMaterial in _materials:
		mat.set_shader_parameter(&"far_fog_color", Vector3(fog.r, fog.g, fog.b))
		mat.set_shader_parameter(&"far_fog_begin", env.fog_depth_begin)
		mat.set_shader_parameter(&"far_fog_end", env.fog_depth_end)
		mat.set_shader_parameter(&"far_fog_curve", env.fog_depth_curve)
		mat.set_shader_parameter(&"far_fog_density", env.fog_density if env.fog_enabled else 0.0)
		mat.set_shader_parameter(&"far_day", day)
		mat.set_shader_parameter(&"far_ridge_fog", Vector2(_tuning.ridge_fog_near, _tuning.ridge_fog_far))
		mat.set_shader_parameter(&"far_ridge_m", Vector2(_tuning.ridge_near_m, _tuning.ridge_far_m))
		mat.set_shader_parameter(&"far_sky_horizon", Vector3(horizon.r, horizon.g, horizon.b))
		mat.set_shader_parameter(&"far_sky_top", Vector3(top.r, top.g, top.b))
		mat.set_shader_parameter(&"far_sky_curve", material.sky_curve)
		mat.set_shader_parameter(&"far_sky_affect", env.fog_sky_affect)
		mat.set_shader_parameter(&"far_sky_gain", lerpf(_tuning.fog_sky_gain_dim, _tuning.fog_sky_gain, day))
