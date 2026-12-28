class_name ThrownEarth
extends MeshInstance3D
## A spadeful of earth in the air (SpadeHeld): it flies, breaks apart a little, and is gone once it has fallen among the rest.

const LIVES_S: float = 0.75
const FALL: float = 9.8

var speed: Vector3 = Vector3.ZERO

var _age_s: float = 0.0
var _spin: Vector3 = Vector3(2.1, 0.7, 1.4)


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	_age_s += delta
	speed.y -= FALL * delta
	var spun: Basis = Basis.from_euler(_spin * delta) * global_transform.basis
	var share: float = _age_s / LIVES_S
	global_transform = Transform3D(spun.orthonormalized() * Basis.from_scale(Vector3.ONE * (1.0 + 0.5 * share) * (1.0 - smoothstep(0.75, 1.0, share))), global_position + speed * delta)
	if _age_s >= LIVES_S - delta:
		queue_free()
