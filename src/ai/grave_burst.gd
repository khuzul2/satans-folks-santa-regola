class_name GraveBurst
extends Node3D
## The earth breaking where one of the Revived comes up (game-design.md 8.8; P3-B): a burst of dirt, a dark crack in the ground and
## a ring of soil clods that stay for the length of the fight. Everything is a plain mesh or a CPU particle: it renders everywhere.
## Made by CombatActor.begin_rise at the moment the rise starts. `kept` oldest bursts are freed when there are more than `keep`.

const GROUP: StringName = &"grave_burst"
const SOIL: Color = Color(0.17, 0.12, 0.08, 1.0)
const SOIL_DARK: Color = Color(0.05, 0.035, 0.025, 1.0)
const CRACK_RADIUS_M: float = 0.85
const CLODS: int = 7
const CLOD_RING_M: float = 0.75
const PARTICLES: int = 46
const PARTICLE_LIFE_S: float = 1.3
const GROW_S: float = 1.4

var _age_s: float = 0.0
var _crack: MeshInstance3D
var _clods: Array[MeshInstance3D] = []
var _particles: CPUParticles3D


## A burst at `ground` (a point on the floor) under `parent`; the oldest ones go when there are more than `keep`.
static func make(parent: Node, ground: Vector3, keep: int, seed_value: int = 0) -> GraveBurst:
	var tree: SceneTree = parent.get_tree()
	var olds: Array[Node] = tree.get_nodes_in_group(GROUP)
	while olds.size() >= keep and not olds.is_empty():
		var oldest: Node = olds.pop_front()
		oldest.queue_free()
	var b: GraveBurst = GraveBurst.new()
	b.name = "GraveBurst"
	parent.add_child(b)
	b.global_position = ground
	b._build(seed_value)
	return b


func _enter_tree() -> void:
	add_to_group(GROUP)


func _build(seed_value: int) -> void:
	var crack_mesh: CylinderMesh = CylinderMesh.new()
	crack_mesh.top_radius = CRACK_RADIUS_M
	crack_mesh.bottom_radius = CRACK_RADIUS_M
	crack_mesh.height = 0.02
	crack_mesh.radial_segments = 14
	crack_mesh.rings = 1
	crack_mesh.material = _material(SOIL_DARK)
	_crack = MeshInstance3D.new()
	_crack.mesh = crack_mesh
	_crack.position = Vector3(0.0, 0.03, 0.0)
	_crack.scale = Vector3(0.05, 1.0, 0.05)
	_crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crack)
	var clod_mesh: SphereMesh = SphereMesh.new()
	clod_mesh.radius = 0.22
	clod_mesh.height = 0.32
	clod_mesh.radial_segments = 7
	clod_mesh.rings = 4
	clod_mesh.material = _material(SOIL)
	var spin: float = float(seed_value % 360) * 0.017453
	for i: int in range(CLODS):
		var c: MeshInstance3D = MeshInstance3D.new()
		c.mesh = clod_mesh
		var a: float = spin + TAU * float(i) / float(CLODS)
		var r: float = CLOD_RING_M * (0.85 + 0.3 * float((i * 7) % 5) / 4.0)
		c.position = Vector3(cos(a) * r, 0.03, sin(a) * r)
		c.rotation = Vector3(float(i) * 0.7, a, float(i) * 1.3)
		c.scale = Vector3(0.01, 0.01, 0.01)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		_clods.append(c)
	_particles = CPUParticles3D.new()
	_particles.amount = PARTICLES
	_particles.lifetime = PARTICLE_LIFE_S
	_particles.one_shot = true
	_particles.explosiveness = 0.92
	_particles.direction = Vector3.UP
	_particles.spread = 55.0
	_particles.initial_velocity_min = 2.0
	_particles.initial_velocity_max = 4.6
	_particles.gravity = Vector3(0.0, -11.0, 0.0)
	_particles.scale_amount_min = 0.5
	_particles.scale_amount_max = 1.4
	var bit: BoxMesh = BoxMesh.new()
	bit.size = Vector3(0.09, 0.07, 0.09)
	bit.material = _material(SOIL)
	_particles.mesh = bit
	_particles.position = Vector3(0.0, 0.1, 0.0)
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_particles)
	_particles.emitting = true


func _material(color: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	return m


func _process(delta: float) -> void:
	_age_s += delta
	var g: float = smoothstep(0.0, GROW_S, _age_s)
	_crack.scale = Vector3(maxf(g, 0.05), 1.0, maxf(g, 0.05))
	for i: int in range(_clods.size()):
		var k: float = smoothstep(0.0, 0.5, _age_s - float(i) * 0.05)
		_clods[i].scale = Vector3(1.0, 0.55, 1.0) * k
