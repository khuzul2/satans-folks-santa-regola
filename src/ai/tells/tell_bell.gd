class_name TellBell
extends AmbushTell
## The Revived: a bell tolls on its own and spades bite earth. The visual twin is the ground: mounds heave where the dead will come up.

const SOIL: Color = Color(0.12, 0.12, 0.12, 1.0)      # no hue: brown earth turns dark red by lantern

var mounds: Array[MeshInstance3D] = []
var _time_s: float = 0.0


func _begin() -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.7
	mesh.height = 1.4
	mesh.radial_segments = 10
	mesh.rings = 5
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = SOIL
	mat.roughness = 1.0
	mesh.material = mat
	for m: Vector3 in marks:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		director.add_child(mi)
		mi.global_position = m + Vector3(0.0, -0.1, 0.0)
		mi.scale = Vector3(0.1, 0.01, 0.1)
		mounds.append(mi)


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	var grow: float = smoothstep(0.1, 0.9, progress)
	for i: int in range(mounds.size()):
		var mi: MeshInstance3D = mounds[i]
		var heave: float = 1.0 + 0.25 * sin(_time_s * 3.0 + float(i) * 1.9) * grow
		mi.scale = Vector3(1.0, 0.28 * heave, 1.0) * maxf(grow, 0.05)


func _finish() -> void:
	for mi: MeshInstance3D in mounds:
		if is_instance_valid(mi):
			mi.queue_free()
	mounds.clear()


func _cleanup() -> void:
	_finish()


func visible_marks() -> int:
	return mounds.size()
