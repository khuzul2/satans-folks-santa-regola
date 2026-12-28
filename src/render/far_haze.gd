class_name FarHaze
extends Node
## Feeds the far-hill materials (backdrop ring, far trees and terrain, shaders/far_fog.gdshaderinc) with the depth fog of the
## running environment. The WorldEnvironmentController adds it; it reads the environment and never writes it.

const TUNING_PATH: String = "res://content/light/far_land_tuning.tres"
const TREE_SHADER: String = "res://shaders/far_tree.gdshader"
const TERRAIN_MATERIAL: String = "res://scenes/world/terrain_master.tres"
const STAND_IN_SHADER: String = "res://shaders/far_terrain.gdshader"
const TREE_ATLAS: String = "res://assets/forged/textures/billboards/tree_atlas.webp"
const BILLBOARD_SHADER: String = "res://shaders/far_billboard.gdshader"
const BILLBOARD_MATERIAL: String = "res://assets/forged/materials/mat_billboard_tree.tres"
const BILLBOARD_DEAD_MATERIAL: String = "res://assets/forged/materials/mat_billboard_dead.tres"
## Tall bare pines (MOOD-10): the live cards, but the day's green leaves their trunks grey.
const BILLBOARD_TALL_MATERIAL: String = "res://assets/forged/materials/mat_billboard_tall.tres"
const MASTER_SHADER: String = "res://shaders/master_world.gdshader"
const TWIG_SHADER: String = "res://shaders/needles.gdshader"
const BACKDROP_MESHES: Array[String] = [
	"res://scenes/world/chunks/backdrop_near.res",
	"res://scenes/world/chunks/backdrop_mid.res",
	"res://scenes/world/chunks/backdrop_far.res",
]

static var _trees: Dictionary = {}       # grows: bool -> ShaderMaterial
static var _south: ShaderMaterial
static var _stand_in: ShaderMaterial
static var _billboards: Dictionary = {}  # the plain material's path -> ShaderMaterial
static var _trunks: Dictionary = {}      # a bark or twig material -> its copy that takes the foot mist
static var _meshes: Dictionary = {}      # a mesh -> its copy whose surfaces take the foot mist
static var _followers: Array[ShaderMaterial] = []    # other far materials (the Nardis fall), fed like the rest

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


## The material of the trees behind the arrival (FarForest.south_cells): the far trees', full size but from very near.
static func south_tree_material() -> ShaderMaterial:
	if _south == null:
		var t: FarLandTuning = load(TUNING_PATH) as FarLandTuning
		_south = tree_material(false).duplicate() as ShaderMaterial
		_south.set_shader_parameter(&"grow_from", t.south_grow_begin)
		_south.set_shader_parameter(&"grow_to", t.south_grow_end)
	return _south


## What the slice's own trees wear as billboards (VegetationField): the plain billboard material's picture with the foot
## mist. `path` is mat_billboard_tree, mat_billboard_tall or mat_billboard_dead.
static func billboard_material(path: String = BILLBOARD_MATERIAL) -> ShaderMaterial:
	if not _billboards.has(path):
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = load(BILLBOARD_SHADER) as Shader
		var plain: BaseMaterial3D = load(path) as BaseMaterial3D
		mat.set_shader_parameter(&"atlas", plain.albedo_texture)
		mat.set_shader_parameter(&"alpha_cut", plain.alpha_scissor_threshold)
		mat.set_shader_parameter(&"surface_roughness", plain.roughness)
		mat.set_shader_parameter(&"bark_stays", 1.0 if path == BILLBOARD_TALL_MATERIAL else 0.0)
		_billboards[path] = mat
		_copy_billboard_colour(path)
	var found: ShaderMaterial = _billboards[path]
	return found


## A far material that is made elsewhere takes the same fog and mist.
static func follow(material: ShaderMaterial) -> void:
	if not _followers.has(material):
		_followers.append(material)


## `mesh` as it is drawn far off (VegetationField, the trees of one level): the same, with the foot mist on its bark and
## its leaves. Near the camera the two look alike, since the mist begins further out than any mesh of the other trees.
static func misted_mesh(mesh: Mesh) -> Mesh:
	if not _meshes.has(mesh):
		var copy: Mesh = mesh.duplicate() as Mesh
		for i: int in range(copy.get_surface_count()):
			var own: Material = mesh.surface_get_material(i)
			var leaves: BaseMaterial3D = own as BaseMaterial3D
			var bark: ShaderMaterial = own as ShaderMaterial
			if leaves != null and leaves.resource_path.ends_with(".tres") and leaves.albedo_texture != null \
					and leaves.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				copy.surface_set_material(i, billboard_material(leaves.resource_path))
			elif bark != null and bark.shader != null and bark.shader.resource_path in [MASTER_SHADER, TWIG_SHADER]:
				copy.surface_set_material(i, _trunk_material(bark))
		_meshes[mesh] = copy
	var found: Mesh = _meshes[mesh]
	return found


static func _trunk_material(plain: ShaderMaterial) -> ShaderMaterial:
	if not _trunks.has(plain):
		var copy: ShaderMaterial = plain.duplicate() as ShaderMaterial
		copy.set_shader_parameter(&"takes_far_mist", true)
		_trunks[plain] = copy
	var found: ShaderMaterial = _trunks[plain]
	return found


## The plain billboard material's colour and shine, which LeafGreen changes with the hour.
static func _copy_billboard_colour(path: String) -> void:
	var plain: BaseMaterial3D = load(path) as BaseMaterial3D
	var mat: ShaderMaterial = _billboards[path]
	mat.set_shader_parameter(&"tint", plain.albedo_color)
	mat.set_shader_parameter(&"specular_share", plain.metallic_specular)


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


## 0-1: how thick the mist at the foot of the wood is (LOOK-1). `weather` is the weather's own share (mist_by_weather),
## `night` the night's share of the hour (none on a plain night), `combat` the combat mist's strength, which takes it away.
static func mist_strength(hour: float, weather: float, night: float, combat: float, t: FarLandTuning) -> float:
	var h: float = fposmod(hour, 24.0)
	var dawn: float = smoothstep(t.mist_dawn_in_from, t.mist_dawn_in_to, h) * (1.0 - smoothstep(t.mist_dawn_out_from, t.mist_dawn_out_to, h))
	return lerpf(weather, 1.0, dawn) * (1.0 - night) * (1.0 - combat)


func _ready() -> void:
	_tuning = load(TUNING_PATH) as FarLandTuning
	for path: String in BACKDROP_MESHES:
		var mesh: Mesh = load(path) as Mesh
		_materials.append(mesh.surface_get_material(0) as ShaderMaterial)
	_materials.append_array(GroundMaterials.all())
	_materials.append(tree_material(true))
	_materials.append(tree_material(false))
	_materials.append(south_tree_material())
	_materials.append(stand_in_material())
	billboard_material()
	billboard_material(BILLBOARD_TALL_MATERIAL)
	billboard_material(BILLBOARD_DEAD_MATERIAL)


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
	for path: String in _billboards:
		_copy_billboard_colour(path)
	var hour: float = controller.hour()
	var mist: float = mist_strength(hour, controller.weather_mix(_tuning.mist_by_weather),
			WorldEnvironmentController.night_glow_weight(hour, controller.tuning), controller.combat_mist_strength(), _tuning) * _tuning.mist_max
	var mist_c: Color = horizon * _tuning.mist_tint * controller.weather_mix(_tuning.mist_gain_by_weather)
	# A moonlit night lays its own cold mist there, in its own light (LOOK-6); the day's share is none by then.
	var moon: float = controller.moonlit_weight() * _tuning.moon_mist_max
	var top_m: Vector2 = Vector2(controller.weather_mix(_tuning.mist_full_by_weather), _tuning.mist_none_m)
	var noise: Vector2 = Vector2(controller.weather_mix(_tuning.mist_noise_size_by_weather), controller.weather_mix(_tuning.mist_noise_height_by_weather))
	var high: float = 0.0
	if moon > 0.0:
		mist_c = mist_c.lerp(_tuning.moon_mist_color, moon / (mist + moon))
		top_m = top_m.lerp(Vector2(_tuning.moon_mist_full_m, _tuning.moon_mist_none_m), moon / (mist + moon))
		if moon >= mist:
			noise = Vector2(_tuning.moon_mist_noise_size_m, _tuning.moon_mist_noise_height_m)
		high = _tuning.moon_mist_high * moon / (mist + moon)
		mist = mist + moon
	var drift: float = sin(hour / 24.0 * TAU) * _tuning.mist_drift_m
	var fed: Array[ShaderMaterial] = _materials.duplicate()
	fed.append_array(_followers)
	for copies: Dictionary in [_billboards, _trunks]:
		for copy: ShaderMaterial in copies.values():
			fed.append(copy)
	for mat: ShaderMaterial in fed:
		mat.set_shader_parameter(&"far_mist", mist)
		mat.set_shader_parameter(&"far_mist_color", Vector3(mist_c.r, mist_c.g, mist_c.b))
		mat.set_shader_parameter(&"far_mist_m", Vector2(_tuning.mist_near_m, _tuning.mist_far_m))
		mat.set_shader_parameter(&"far_mist_height", Vector3(_tuning.mist_floor_y, top_m.x, top_m.y))
		mat.set_shader_parameter(&"far_mist_noise", noise)
		mat.set_shader_parameter(&"far_mist_drift", drift)
		mat.set_shader_parameter(&"far_mist_high", high)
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
