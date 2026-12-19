class_name ParrySpark
extends Node3D
## The flash of a parry (game-design.md 8.2, art-direction.md): a brief warm amber light (0.1 s, never whitens the frame) and a burst of falling sparks where
## the blades met. Frees itself once the sparks are out.

const LIGHT_S_MAX: float = 0.1             # the warm pop is brief
const LIGHT_ENERGY_MAX: float = 2.2        # never whitens the frame, whatever the feel resource says
const SPARK_AMBER: Color = Color(1.0, 0.62, 0.18)
const SPARK_HOT: Color = Color(1.0, 0.93, 0.7)

var _light: OmniLight3D
var _left: float = 0.1
var _total: float = 0.1
var _energy: float = 2.2


## `at`: world point of the contact. Added under `parent` (the camera) so a first-person capture sees it.
static func spawn(parent: Node, at: Vector3, feel: CombatFeel) -> ParrySpark:
	var f: ParrySpark = ParrySpark.new()
	f.name = "ParrySpark"
	f._left = minf(feel.parry_flash_s, LIGHT_S_MAX)
	f._total = f._left
	f._energy = minf(feel.parry_flash_energy, LIGHT_ENERGY_MAX)
	parent.add_child(f)
	f.top_level = true
	f.global_position = at
	f._build(feel)
	return f


func _build(feel: CombatFeel) -> void:
	_light = OmniLight3D.new()
	_light.light_color = SPARK_AMBER
	_light.omni_range = minf(feel.parry_flash_range, 2.0)
	_light.light_energy = _energy
	_light.shadow_enabled = false
	add_child(_light)
	# a burst of sparks: a hot white core fading to amber, flung out, pulled down by gravity, shrinking and fading
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, SPARK_HOT)
	ramp.add_point(0.35, SPARK_AMBER)
	ramp.set_color(ramp.get_point_count() - 1, Color(0.6, 0.12, 0.02, 0.0))
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.15))
	var sparks: CPUParticles3D = CPUParticles3D.new()
	sparks.amount = 36
	sparks.lifetime = 0.5
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.randomness = 0.6
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = 1.2
	sparks.initial_velocity_max = 4.5
	sparks.gravity = Vector3(0.0, -7.0, 0.0)
	sparks.damping_min = 1.0
	sparks.damping_max = 2.5
	sparks.color_ramp = ramp
	sparks.scale_amount_curve = shrink
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.03, 0.03)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	quad.material = mat
	sparks.mesh = quad
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)
	sparks.emitting = true
	# the hot point where the blades met: one small bright dot that is gone in a few frames
	var core: MeshInstance3D = MeshInstance3D.new()
	var core_quad: QuadMesh = QuadMesh.new()
	core_quad.size = Vector2(0.1, 0.1)
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(1.0, 0.9, 0.6, 0.9)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	core_quad.material = core_mat
	core.mesh = core_quad
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.name = "Core"
	add_child(core)


func current_energy() -> float:
	return _light.light_energy if _light != null else 0.0


func _process(delta: float) -> void:
	_left -= delta
	if _light != null:
		_light.light_energy = _energy * clampf(_left / maxf(_total, 0.001), 0.0, 1.0)
	var core: Node3D = get_node_or_null("Core") as Node3D
	if core != null and _left < -0.04:
		core.queue_free()
	if _left <= -0.5:
		queue_free()
