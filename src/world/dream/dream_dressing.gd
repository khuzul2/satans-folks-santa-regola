class_name DreamDressing
extends Node3D
## What rises out of the water: pale drops falling upward and a little warm ash, both slowly. Also the Dream's own
## random numbers for cosmetic placement (`_rng`).

## Cosmetic placement only: a fixed seed per builder, never the game's saved random streams.
const SEED: int = 1347

var _particles: Array[GPUParticles3D] = []


func build() -> void:
	name = "Dressing"
	_rising("Drops", 150, Vector2(0.014, 0.05), Color(0.55, 0.72, 0.9), Vector2(0.12, 0.4), 0.15)
	_rising("Ash", 90, Vector2(0.03, 0.03), Color(0.75, 0.5, 0.32), Vector2(0.08, 0.3), 0.7)


## Fewer, slower movements when the player asked for reduced motion.
func set_calm(v: float) -> void:
	for p: GPUParticles3D in _particles:
		p.speed_scale = v


static func _rng(salt: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED + salt
	return rng


func _rising(node_name: String, amount: int, size: Vector2, color: Color, speed: Vector2, turbulence: float) -> void:
	var p: GPUParticles3D = GPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.visibility_aabb = AABB(Vector3(-28.0, -1.0, -44.0), Vector3(56.0, 12.0, 88.0))
	p.layers = DreamWorld.RENDER_LAYER
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0.0, 0.05, -20.0)
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(14.0, 0.05, 27.0)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 8.0
	pm.initial_velocity_min = speed.x
	pm.initial_velocity_max = speed.y
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = turbulence
	pm.turbulence_noise_scale = 3.5
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.1
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.08, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	p.process_material = pm
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.disable_fog = true
	var dot: GradientTexture2D = GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	var soft: Gradient = Gradient.new()
	soft.offsets = PackedFloat32Array([0.0, 1.0])
	soft.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	dot.gradient = soft
	mat.albedo_texture = dot
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	_particles.append(p)
