class_name LanternFar
extends MeshInstance3D
## The far point of an iron lantern (VIS-24, PM1-F2; shaders/lantern_far.gdshader): lit with its place's NightLights,
## hidden whenever they are out, and dimmed by the scene's fog, which it is handed here every frame.

const LIT: float = 0.01

@export var night: NightLights


func _process(_delta: float) -> void:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	update(night.level if night != null else 0.0, controller.environment if controller != null else null)


## Shows the point at `level` (0-1) in the air of `env` (tests call it directly).
func update(level: float, env: Environment) -> void:
	visible = level > LIT
	var mat: ShaderMaterial = material_override as ShaderMaterial
	if not visible or mat == null:
		return
	mat.set_shader_parameter(&"level", level)
	if env == null:
		return
	mat.set_shader_parameter(&"fog_begin", env.fog_depth_begin)
	mat.set_shader_parameter(&"fog_end", env.fog_depth_end)
	mat.set_shader_parameter(&"fog_curve", env.fog_depth_curve)
	mat.set_shader_parameter(&"fog_density", env.fog_density if env.fog_enabled else 0.0)
	mat.set_shader_parameter(&"air_density", env.volumetric_fog_density if env.volumetric_fog_enabled else 0.0)
	mat.set_shader_parameter(&"air_length", env.volumetric_fog_length)
