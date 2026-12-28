class_name MakeWorldMaterial
extends Node
## Builds a master_world ShaderMaterial from a painted texture set (assets/forged/textures/<set>/).
##
## As a tool:  python tools/gd.py tool tools/import/make_world_material.tscn -- --set=tex_cobble --out=res://x/cobble.tres
##   terrain:  ... -- --terrain=1 --out=res://scenes/world/terrain_master.tres
##   optional: --triplanar=1 --object=1 --tile=2.0 --porosity=0.8 --tint=#RRGGBB --metallic=1 --roughness=0.9 --mud=0.5
## From code: MakeWorldMaterial.make("tex_cobble", {"use_triplanar": true}).
## Every key of the params dictionary is set as a shader parameter of the same name.

const SHADER_PATH: String = "res://shaders/master_world.gdshader"
const GROUND_SHADER_PATH: String = "res://shaders/master_ground.gdshader"
const SET_DIR: String = "res://assets/forged/textures/"
const TERRAIN_PATH: String = "res://scenes/world/terrain_master.tres"
const SPLAT_PATH: String = "res://assets/forged/world/splat.png"
const HATCH_PATH: String = "res://assets/forged/textures/tex_hatch/hatch.webp"
const MAPS: Dictionary = {
	"albedo": "albedo_tex",
	"normal": "normal_tex",
	"roughness": "roughness_tex",
	"ao": "ao_tex",
	"metallic": "metallic_tex",
}


## A picture under the ending it has now: tools/import/lossless_webp.py stores many of the .png as .webp.
static func stored_path(path: String) -> String:
	if ResourceLoader.exists(path):
		return path
	return path.get_basename() + (".webp" if path.get_extension() == "png" else ".png")


## A new ShaderMaterial for the set (empty set name = flat colour, no maps). The hatch texture is always set.
static func make(set_name: String, params: Dictionary = {}) -> ShaderMaterial:
	var shader: Shader = load(SHADER_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	mat.resource_name = set_name if set_name != "" else "world_flat"
	var hatch: Texture2D = load(HATCH_PATH) as Texture2D
	mat.set_shader_parameter("tex_hatch", hatch)
	if set_name != "":
		for key: String in MAPS:
			var path: String = stored_path(SET_DIR + set_name + "/" + key + ".png")
			if ResourceLoader.exists(path):
				var tex: Texture2D = load(path) as Texture2D
				var uniform_name: String = MAPS[key]
				mat.set_shader_parameter(StringName(uniform_name), tex)
	for key: Variant in params:
		var param_name: String = str(key)
		mat.set_shader_parameter(StringName(param_name), params[key])
	return mat


## Set by hand or by the world tools on the saved terrain material: a rerun keeps them.
const TERRAIN_KEPT: Array[StringName] = [&"use_ctl", &"ground_ctl", &"road_mud", &"cobble_stones", &"inn_bake"]


## The ground's four sets: the folder of each and its pictures, named as the shader names them. The mud is the terrain's own
## (tools/forge/ground/mud.py); its relief picture holds occlusion, height and roughness.
const TERRAIN_SETS: Dictionary[String, String] = {
	"mud": "tex_ground_mud", "forest_floor": "tex_forest_floor", "rock": "tex_rock", "cobble": "tex_cobble",
}
const TERRAIN_LAYERS: Dictionary[String, Array] = {
	"mud": ["albedo.webp", "normal.webp", "relief.webp"],
	"forest_floor": ["albedo.png", "normal.png", "roughness.png", "ao.png"],
	"rock": ["albedo.png", "normal.png", "roughness.png", "ao.png"],
	"cobble": ["albedo.png", "normal.png", "roughness.png", "ao.png", "height.png"],
}


## P3-97: the ground is drawn after the other opaque things, so that what stands in front of it spares its costly shading.
## Measured (2560x1440, two rounds, ten views): 1.6 to 17 % less GPU time than without it, pictures the same; why is not
## proven. The copy for the crypt cover has it too.
const TERRAIN_PRIORITY: int = 1


## The terrain ShaderMaterial: master_ground with its four ground sets (scenes/world/terrain_master.tres).
static func make_terrain() -> ShaderMaterial:
	# layer_gain is hand-tuned in the saved terrain material: keep the current value, never a stale constant here
	var gain: Vector4 = Vector4(1.0, 1.0, 1.45, 0.42)
	var current: ShaderMaterial = load(TERRAIN_PATH) as ShaderMaterial if ResourceLoader.exists(TERRAIN_PATH) else null
	if current != null:
		var stored: Variant = current.get_shader_parameter(&"layer_gain")
		if stored is Vector4:
			gain = stored
	var mat: ShaderMaterial = make("", {"saturation": 1.0, "layer_gain": gain})
	mat.shader = load(GROUND_SHADER_PATH) as Shader
	mat.resource_name = "terrain_master"
	mat.render_priority = TERRAIN_PRIORITY
	mat.set_shader_parameter(&"splat_map", load(SPLAT_PATH) as Texture2D)
	if current != null:
		for name: StringName in TERRAIN_KEPT:
			mat.set_shader_parameter(name, current.get_shader_parameter(name))
	for layer: String in TERRAIN_LAYERS:
		for key: String in TERRAIN_LAYERS[layer]:
			mat.set_shader_parameter(StringName("tex_" + layer + "_" + key.get_basename()), load(stored_path(SET_DIR + TERRAIN_SETS[layer] + "/" + key)) as Texture2D)
	return mat


static func save(mat: ShaderMaterial, out_path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path.get_base_dir()))
	mat.take_over_path(out_path)
	return ResourceSaver.save(mat, out_path)


func _ready() -> void:
	var args: Dictionary = {}
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--"):
			var body: String = raw.substr(2)
			var eq: int = body.find("=")
			if eq < 0:
				args[body] = "true"
			else:
				args[body.substr(0, eq)] = body.substr(eq + 1)
	var set_name: String = _arg(args, "set")
	var out_path: String = _arg(args, "out")
	if out_path == "" and _arg(args, "terrain") != "1":
		print("[MAKE_MATERIAL] FAIL need --out=res://...tres (and --set=tex_name)")
		get_tree().quit(1)
		return
	if _arg(args, "terrain") == "1":
		var terrain: ShaderMaterial = make_terrain()
		var terrain_out: String = out_path if out_path != "" else "res://scenes/world/terrain_master.tres"
		var terr_err: Error = save(terrain, terrain_out)
		if terr_err == OK and terrain_out == GroundMaterials.TERRAIN:
			terr_err = GroundMaterials.save_cover(terrain)     # the copy follows its source (P3-97)
		print("[MAKE_MATERIAL] terrain saved ", terrain_out, " ", error_string(terr_err))
		get_tree().quit(0 if terr_err == OK else 1)
		return
	var params: Dictionary = {}
	if _arg(args, "triplanar") == "1":
		params["use_triplanar"] = true
	if _arg(args, "object") == "1":
		params["triplanar_object_space"] = true
	if args.has("tile"):
		params["tile_metres"] = _arg(args, "tile").to_float()
	if args.has("porosity"):
		params["porosity"] = _arg(args, "porosity").to_float()
	if args.has("metallic"):
		params["metallic"] = _arg(args, "metallic").to_float()
	if args.has("roughness"):
		params["roughness"] = _arg(args, "roughness").to_float()
	if args.has("mud"):
		params["mud_line_height"] = _arg(args, "mud").to_float()
	if args.has("tint"):
		params["tint"] = Color.html(_arg(args, "tint"))
	var mat: ShaderMaterial = make(set_name, params)
	var err: Error = save(mat, out_path)
	if err != OK:
		print("[MAKE_MATERIAL] FAIL ", error_string(err))
		get_tree().quit(1)
		return
	print("[MAKE_MATERIAL] saved ", out_path)
	get_tree().quit(0)


static func _arg(args: Dictionary, key: String) -> String:
	if args.has(key):
		var value: String = args[key]
		return value
	return ""
