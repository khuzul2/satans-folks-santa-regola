class_name SolidImpact
extends Node3D
## A weapon meeting something that does not bleed (P2-B): off stone and iron a few thin bright sparks and a little dust, off wood splinters and dust. It frees
## itself. The sound is a combat cue chosen by CombatCues.hit with the surface; this is only what is seen. Nothing here has a hard edge near the eye: the
## sparks are slivers a few millimetres wide, the dust is a soft round puff, and both fade out as they come near the camera (P3-Z3).

## Fire colours (art-direction.md: one of the few that stay): saturated enough that the mood grade keeps them.
const SPARK_HOT: Color = Color(1.0, 0.72, 0.22)
const SPARK_AMBER: Color = Color(1.0, 0.46, 0.04)
const DUST: Color = Color(0.55, 0.53, 0.5)
const CHIP: Color = Color(0.45, 0.32, 0.2)
const SPARK_SIZE: Vector3 = Vector3(0.0035, 0.03, 0.0035)    # a sliver along its flight
const CHIP_SIZE: Vector3 = Vector3(0.006, 0.028, 0.004)
const DUST_SIZE_M: float = 0.09
const SPARK_LIFE_S: float = 0.22
const NEAR_GONE_M: float = 0.18                 # nearer the eye than this a particle is not drawn ...
const NEAR_FULL_M: float = 0.55                 # ... and from here on it is drawn in full
const DUST_NEAR_GONE_M: float = 0.35
const DUST_NEAR_FULL_M: float = 1.1
const DUST_ALPHA: float = 0.22

static var _puff_texture: GradientTexture2D

var sparks_fx: CPUParticles3D                   # null off wood and soft things
var chips_fx: CPUParticles3D                    # wood only
var dust_fx: CPUParticles3D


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
	var out: Vector3 = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	if surface == &"stone" or surface == &"metal":
		sparks_fx = _burst(out, int(5.0 + 4.0 * power), SPARK_LIFE_S, 1.5 * power, 3.6 * power, 50.0, -7.0)
		sparks_fx.color_ramp = _fade(SPARK_HOT, SPARK_AMBER, 0.45)
		sparks_fx.particle_flag_align_y = true
		sparks_fx.mesh = _sliver(SPARK_SIZE)
	elif surface == &"wood":
		chips_fx = _burst(out, int(4.0 + 3.0 * power), 0.45, 0.8 * power, 2.0 * power, 55.0, -6.0)
		chips_fx.color_ramp = _fade(CHIP.lightened(0.15), CHIP, 0.7)
		chips_fx.particle_flag_align_y = true
		chips_fx.mesh = _sliver(CHIP_SIZE)
	var base: Color = CHIP.lerp(DUST, 0.6) if surface == &"wood" else DUST
	dust_fx = _burst(out, int(3.0 + 2.0 * power), 0.55, 0.15, 0.55 * power, 40.0, -0.4)
	dust_fx.color_ramp = _fade(Color(base, DUST_ALPHA), Color(base, DUST_ALPHA * 0.6), 0.5)
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.0))
	dust_fx.scale_amount_curve = grow
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * DUST_SIZE_M
	var mat: StandardMaterial3D = _material(DUST_NEAR_GONE_M, DUST_NEAR_FULL_M)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _puff()
	quad.material = mat
	dust_fx.mesh = quad
	for p: CPUParticles3D in [sparks_fx, chips_fx, dust_fx]:
		if p != null:
			p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(queue_free)


func _burst(out: Vector3, amount: int, life: float, slow: float, fast: float, spread: float, fall: float) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.emitting = false
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.randomness = 0.6
	p.direction = out
	p.spread = spread
	p.initial_velocity_min = slow
	p.initial_velocity_max = fast
	p.gravity = Vector3(0.0, fall, 0.0)
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## From `from` over `mid` (at `at` of the life) to nothing.
static func _fade(from: Color, mid: Color, at: float) -> Gradient:
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, from)
	ramp.set_color(1, Color(mid, 0.0))
	ramp.add_point(at, mid)
	return ramp


static func _material(gone_m: float, full_m: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true            # the ramps are written as they are meant to be seen
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = gone_m
	mat.distance_fade_max_distance = full_m
	return mat


static func _sliver(size: Vector3) -> BoxMesh:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	box.material = _material(NEAR_GONE_M, NEAR_FULL_M)
	return box


## A round puff, clear at its rim.
static func _puff() -> GradientTexture2D:
	if _puff_texture == null:
		var g: Gradient = Gradient.new()
		g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		g.add_point(0.5, Color(1.0, 1.0, 1.0, 0.55))
		_puff_texture = GradientTexture2D.new()
		_puff_texture.gradient = g
		_puff_texture.fill = GradientTexture2D.FILL_RADIAL
		_puff_texture.fill_from = Vector2(0.5, 0.5)
		_puff_texture.fill_to = Vector2(1.0, 0.5)
		_puff_texture.width = 64
		_puff_texture.height = 64
	return _puff_texture
