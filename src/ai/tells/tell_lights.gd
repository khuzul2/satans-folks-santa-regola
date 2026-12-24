class_name TellLights
extends AmbushTell
## The Three Sisters (game-design.md 8.8): three pale lights come up one after another in a triangle round the player, and a lullaby is sung in three
## voices, each from one light. The order they light in is the order the sisters will stand in, and the order they must be killed in.

const PALE: Color = Color(0.78, 0.86, 1.0, 1.0)

class Wisp:
	var node: Node3D
	var light: OmniLight3D
	var glow: MeshInstance3D
	var at: float = 0.0


var wisps: Array[Wisp] = []
var _time_s: float = 0.0


func _begin() -> void:
	marks.clear()
	var space: PhysicsDirectSpaceState3D = director.arena.get_world_3d().direct_space_state
	var centre: Vector3 = director.player.global_position
	var start: float = director.rng().randf() * TAU
	var spots: Array[Vector3] = []
	var radius: float = director.tuning.sister_triangle_m
	while radius >= 3.0 and spots.size() < 3:
		spots.clear()
		for k: int in range(3):
			var ang: float = start + TAU * float(k) / 3.0
			var p: Vector3 = centre + Vector3(sin(ang), 0.0, cos(ang)) * radius
			var ground: Vector3 = WaveDirector.ground_at(space, p)
			if ground == Vector3.INF:
				break
			spots.append(ground)
		radius -= 1.0
	while spots.size() < 3:
		var ang2: float = start + TAU * float(spots.size()) / 3.0
		spots.append(centre + Vector3(sin(ang2), 0.0, cos(ang2)) * 3.0)
	for k: int in range(3):
		var w: Wisp = Wisp.new()
		w.node = Node3D.new()
		w.glow = MeshInstance3D.new()
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = 0.13
		ball.height = 0.26
		ball.radial_segments = 10
		ball.rings = 5
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = PALE
		mat.emission_enabled = true
		mat.emission = PALE
		mat.emission_energy_multiplier = 3.5
		ball.material = mat
		w.glow.mesh = ball
		w.glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.node.add_child(w.glow)
		w.light = OmniLight3D.new()
		w.light.light_color = PALE
		w.light.omni_range = 6.0
		w.light.light_energy = 0.0
		w.light.shadow_enabled = false
		w.node.add_child(w.light)
		director.add_child(w.node)
		w.node.global_position = spots[k] + Vector3.UP * 1.9
		w.at = 0.12 + 0.25 * float(k)
		wisps.append(w)
		marks.append(spots[k])


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	for i: int in range(wisps.size()):
		var w: Wisp = wisps[i]
		var up: float = smoothstep(w.at, w.at + 0.12, progress)
		w.glow.visible = up * shown > 0.01
		w.glow.transparency = 1.0 - shown
		w.light.light_energy = 1.6 * up * shown * (0.9 + 0.1 * sin(_time_s * 5.0 + float(i)))
		w.node.position.y += sin(_time_s * 1.7 + float(i)) * 0.002


func _finish() -> void:
	for w: Wisp in wisps:
		if is_instance_valid(w.node):
			w.node.queue_free()           # the sisters carry the light on from here
	wisps.clear()


func _cleanup() -> void:
	_finish()


func visible_marks() -> int:
	var n: int = 0
	for w: Wisp in wisps:
		if is_instance_valid(w.glow) and w.glow.visible:
			n += 1
	return n
