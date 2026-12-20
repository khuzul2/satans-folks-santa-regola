class_name SolidImpact
extends Node3D
## A weapon meeting something that does not bleed (P2-B): sparks off stone and iron, chips and dust off wood. A burst of
## particles that frees itself. The sound is a combat cue chosen by CombatCues.hit with the surface; this is only what is seen.

const SPARK_HOT: Color = Color(1.0, 0.9, 0.62)
const SPARK_AMBER: Color = Color(1.0, 0.55, 0.14)
const DUST: Color = Color(0.62, 0.58, 0.5)
const CHIP: Color = Color(0.45, 0.32, 0.2)

var particles: CPUParticles3D


## `at`: world point; `normal`: surface normal (the burst leaves along it); `surface`: stone, metal, wood, ...; `power` 0.3 to 2.
static func spawn(parent: Node, at: Vector3, normal: Vector3, surface: StringName, power: float) -> SolidImpact:
	var fx: SolidImpact = SolidImpact.new()
	fx.name = "SolidImpact"
	parent.add_child(fx)
	fx.top_level = true
	fx.global_position = at
	fx._build(normal, surface, clampf(power, 0.3, 2.0))
	return fx


func _build(normal: Vector3, surface: StringName, power: float) -> void:
	var sparks: bool = surface == &"stone" or surface == &"metal"
	var ramp: Gradient = Gradient.new()
	if sparks:
		ramp.set_color(0, SPARK_HOT)
		ramp.add_point(0.4, SPARK_AMBER)
		ramp.set_color(ramp.get_point_count() - 1, Color(0.5, 0.1, 0.02, 0.0))
	else:
		var base: Color = CHIP if surface == &"wood" else DUST
		ramp.set_color(0, base.lightened(0.15))
		ramp.set_color(1, Color(base.r, base.g, base.b, 0.0))
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.2))
	particles = CPUParticles3D.new()
	particles.amount = int(16.0 + 18.0 * power)
	particles.lifetime = 0.42 if sparks else 0.6
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.randomness = 0.6
	particles.direction = normal if normal.length() > 0.01 else Vector3.UP
	particles.spread = 55.0
	particles.initial_velocity_min = 1.0 * power
	particles.initial_velocity_max = (4.2 if sparks else 2.4) * power
	particles.gravity = Vector3(0.0, -7.0 if sparks else -4.0, 0.0)
	particles.damping_min = 1.0
	particles.damping_max = 2.5
	particles.color_ramp = ramp
	particles.scale_amount_curve = shrink
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.025, 0.025) if sparks else Vector2(0.045, 0.045)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	quad.material = mat
	particles.mesh = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true
	get_tree().create_timer(1.0).timeout.connect(queue_free)
