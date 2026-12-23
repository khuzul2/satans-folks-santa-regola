class_name GraveBurst
extends Node3D
## The earth breaking where one of the Revived comes up (game-design.md 8.8; P3-B): a burst of dirt, a dark crack in the ground and
## a ring of soil clods that stay for the length of the fight. Everything is a plain mesh or a CPU particle: it renders everywhere.
## Made by CombatActor.begin_rise at the moment the rise starts. `kept` oldest bursts are freed when there are more than `keep`.

const GROUP: StringName = &"grave_burst"
const SOIL: Color = Color(0.13, 0.13, 0.13, 1.0)      # no hue, like the mounds of TellBell: brown earth turns dark red by lantern
const STONE: Color = Color(0.30, 0.30, 0.31, 1.0)
const SOIL_DARK: Color = Color(0.037, 0.037, 0.037, 1.0)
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
	clod_mesh.radial_segments = 6
	clod_mesh.rings = 3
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
	# P3-L: the flying bits are clods (lumpy, soft-edged, dark soil) and a few stones (grey, faceted), not cubes.
	var clod_bit: SphereMesh = SphereMesh.new()
	clod_bit.radius = 0.06
	clod_bit.height = 0.09
	clod_bit.radial_segments = 6
	clod_bit.rings = 3
	clod_bit.material = _material(SOIL)
	_particles.mesh = clod_bit
	_particles.position = Vector3(0.0, 0.1, 0.0)
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.angular_velocity_min = -240.0
	_particles.angular_velocity_max = 240.0
	add_child(_particles)
	_particles.emitting = true
	var stones: CPUParticles3D = CPUParticles3D.new()
	stones.name = "Stones"
	stones.amount = 12
	stones.lifetime = PARTICLE_LIFE_S
	stones.one_shot = true
	stones.explosiveness = 0.95
	stones.direction = Vector3.UP
	stones.spread = 50.0
	stones.initial_velocity_min = 2.5
	stones.initial_velocity_max = 5.0
	stones.gravity = Vector3(0.0, -11.0, 0.0)
	stones.scale_amount_min = 0.6
	stones.scale_amount_max = 1.5
	stones.angular_velocity_min = -400.0
	stones.angular_velocity_max = 400.0
	var stone_bit: SphereMesh = SphereMesh.new()      # four segments and two rings: a faceted pebble
	stone_bit.radius = 0.05
	stone_bit.height = 0.08
	stone_bit.radial_segments = 5
	stone_bit.rings = 2
	stone_bit.material = _material(STONE)
	stones.mesh = stone_bit
	stones.position = Vector3(0.0, 0.1, 0.0)
	stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stones)
	stones.emitting = true
	# a few of the ring that stays are stones too
	for k: int in range(0, _clods.size(), 3):
		var m: StandardMaterial3D = _material(STONE)
		_clods[k].material_override = m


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
