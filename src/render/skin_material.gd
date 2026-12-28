class_name SkinMaterial
extends RefCounted
## Builds a master_skin ShaderMaterial (architecture.md 11): hatch texture set, character-scale hatching.

const SHADER_PATH: String = "res://shaders/master_skin.gdshader"
const HATCH_PATH: String = "res://assets/forged/textures/tex_hatch/hatch.webp"


## params: any shader parameter by name (tint, roughness, albedo_tex ...).
static func make(params: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(SHADER_PATH) as Shader
	mat.resource_name = "skin"
	mat.set_shader_parameter(&"tex_hatch", load(HATCH_PATH) as Texture2D)
	mat.set_shader_parameter(&"hatch_scale", 0.35)
	for key: Variant in params:
		mat.set_shader_parameter(StringName(str(key)), params[key])
	return mat
