class_name TellCandles
extends AmbushTell
## The Penitents (game-design.md 8.8): whips and a chanted Miserere come out of the dark, and a line of candles lights up one after another among
## the trees, coming nearer as the procession does. The candles are the visual twin of the chant; they burn until the band is on the player.

const FLAME: Color = Color(1.0, 0.78, 0.4, 1.0)
const SPACING_M: float = 2.2

class Candle:
	var node: Node3D
	var light: OmniLight3D
	var flame: MeshInstance3D
	var at: float = 0.0               # progress at which it is lit


var candles: Array[Candle] = []
var _time_s: float = 0.0


func _begin() -> void:
	var gates: Array[Vector3] = director.gates()
	var centre: Vector3 = gates[0] if not gates.is_empty() else director.player.global_position + Vector3(0.0, 0.0, -20.0)
	var to: Vector3 = centre - director.player.global_position
	to.y = 0.0
	var perp: Vector3 = Vector3(to.z, 0.0, -to.x).normalized() if to.length() > 0.1 else Vector3.RIGHT
	var n: int = maxi(type.tell_visuals, 1)
	var space: PhysicsDirectSpaceState3D = director.arena.get_world_3d().direct_space_state
	marks.clear()
	for i: int in range(n):
		var off: float = (float(i) - float(n - 1) * 0.5) * SPACING_M
		var p: Vector3 = centre + perp * off
		p.x = clampf(p.x, director.tuning.yard_min_x + 1.0, director.tuning.yard_max_x - 1.0)
		p.z = clampf(p.z, director.tuning.yard_min_z + 1.0, director.tuning.yard_max_z - 1.0)
		var ground: Vector3 = WaveDirector.ground_at(space, p)
		if ground == Vector3.INF:
			ground = Vector3(p.x, 0.05, p.z)
		var c: Candle = Candle.new()
		c.node = Node3D.new()
		var wax: MeshInstance3D = MeshInstance3D.new()
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 0.03
		cyl.bottom_radius = 0.035
		cyl.height = 0.3
		wax.mesh = cyl
		wax.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.node.add_child(wax)
		c.flame = MeshInstance3D.new()
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = 0.05
		ball.height = 0.12
		ball.radial_segments = 8
		ball.rings = 4
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = FLAME
		mat.emission_enabled = true
		mat.emission = FLAME
		mat.emission_energy_multiplier = 3.0
		ball.material = mat
		c.flame.mesh = ball
		c.flame.position = Vector3(0.0, 0.22, 0.0)
		c.flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.node.add_child(c.flame)
		c.light = OmniLight3D.new()
		c.light.light_color = FLAME
		c.light.omni_range = 3.5
		c.light.light_energy = 0.0
		c.light.position = Vector3(0.0, 0.3, 0.0)
		c.light.shadow_enabled = false
		c.node.add_child(c.light)
		director.add_child(c.node)
		c.node.global_position = ground + Vector3(0.0, 0.8 + 0.9 * director.rng().randf(), 0.0)    # in the trees: at the height of a branch
		c.at = 0.1 + 0.8 * float(i) / float(n)
		candles.append(c)
		marks.append(ground)


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	for i: int in range(candles.size()):
		var c: Candle = candles[i]
		var lit: bool = progress >= c.at
		c.flame.visible = lit
		c.light.light_energy = (0.6 + 0.15 * sin(_time_s * 9.0 + float(i) * 2.1)) if lit else 0.0


func _finish() -> void:
	pass                        # the candles stay while the band comes in


func _cleanup() -> void:
	for c: Candle in candles:
		if is_instance_valid(c.node):
			c.node.queue_free()
	candles.clear()


func visible_marks() -> int:
	var n: int = 0
	for c: Candle in candles:
		if is_instance_valid(c.flame) and c.flame.visible:
			n += 1
	return n
