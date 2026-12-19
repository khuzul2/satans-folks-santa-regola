class_name ParrySpark
extends Node3D
## The flash of a parry (game-design.md 8.2, art-direction.md): a short, bright steel-white light and a few sparks where
## the blades met. Lives 0.14 s, then frees itself.

var _light: OmniLight3D
var _left: float = 0.14
var _total: float = 0.14
var _energy: float = 5.0


## `at`: world point of the contact. Added under `parent` (the camera) so a first-person capture sees it.
static func spawn(parent: Node, at: Vector3, feel: CombatFeel) -> ParrySpark:
	var f: ParrySpark = ParrySpark.new()
	f.name = "ParrySpark"
	f._left = feel.parry_flash_s
	f._total = feel.parry_flash_s
	f._energy = feel.parry_flash_energy
	parent.add_child(f)
	f.top_level = true
	f.global_position = at
	f._build(feel)
	return f


func _build(feel: CombatFeel) -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(0.85, 0.92, 1.0)
	_light.omni_range = feel.parry_flash_range
	_light.light_energy = _energy
	_light.shadow_enabled = false
	add_child(_light)
	var sparks: CPUParticles3D = CPUParticles3D.new()
	sparks.amount = 14
	sparks.lifetime = 0.22
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 4.0
	sparks.gravity = Vector3(0.0, -6.0, 0.0)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.005, 0.005)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.95, 0.8)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = mat
	sparks.mesh = quad
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)
	sparks.emitting = true


func current_energy() -> float:
	return _light.light_energy if _light != null else 0.0


func _process(delta: float) -> void:
	_left -= delta
	if _light != null:
		_light.light_energy = _energy * clampf(_left / maxf(_total, 0.001), 0.0, 1.0)
	if _left <= -0.2:
		queue_free()
