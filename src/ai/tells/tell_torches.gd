class_name TellTorches
extends AmbushTell
## The Brigands: torches moving between distant places in the dark and a hunting horn. Each torch walks a path of three points (the last
## is a gate, where its man will come in) over the length of the tell.

const WARM: Color = Color(1.0, 0.58, 0.22, 1.0)
const CARRY_M: float = 1.5

class Torch:
	var node: Node3D
	var light: OmniLight3D
	var path: Array[Vector3] = []


var torches: Array[Torch] = []
var _time_s: float = 0.0


func _begin() -> void:
	var gates: Array[Vector3] = director.gates()
	var spare: Array[Vector3] = director.mark_spots(maxi(type.tell_visuals, 0) * 2)
	for i: int in range(maxi(type.tell_visuals, 0)):
		var t: Torch = Torch.new()
		t.path = [spare[(i * 2) % spare.size()], spare[(i * 2 + 1) % spare.size()], gates[i % gates.size()]]
		t.node = Node3D.new()
		var flame: MeshInstance3D = MeshInstance3D.new()
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = 0.09
		ball.height = 0.18
		ball.radial_segments = 8
		ball.rings = 4
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = WARM
		mat.emission_enabled = true
		mat.emission = WARM
		mat.emission_energy_multiplier = 3.0
		ball.material = mat
		flame.mesh = ball
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.node.add_child(flame)
		t.light = OmniLight3D.new()
		t.light.light_color = WARM
		t.light.light_energy = 1.4
		t.light.omni_range = 6.0
		t.light.shadow_enabled = false
		t.node.add_child(t.light)
		director.add_child(t.node)
		t.node.global_position = t.path[0] + Vector3.UP * CARRY_M
		torches.append(t)
		marks.append(t.path[2])


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	for i: int in range(torches.size()):
		var t: Torch = torches[i]
		var u: float = clampf(progress, 0.0, 1.0) * 2.0           # two legs
		var leg: int = mini(int(u), 1)
		var f: float = smoothstep(0.0, 1.0, u - float(leg))
		var at: Vector3 = t.path[leg].lerp(t.path[leg + 1], f)
		t.node.global_position = at + Vector3(0.0, CARRY_M + 0.08 * sin(_time_s * 5.0 + float(i)), 0.0)
		t.light.light_energy = 1.4 * (0.8 + 0.2 * sin(_time_s * 11.0 + float(i) * 1.7))


func _finish() -> void:
	for t: Torch in torches:
		if is_instance_valid(t.node):
			t.node.queue_free()
	torches.clear()


func _cleanup() -> void:
	_finish()


func visible_marks() -> int:
	return torches.size()
