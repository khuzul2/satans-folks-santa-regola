class_name CameraKick
extends RefCounted
## A damped spring on the camera's orientation (pitch, yaw, roll in radians) for the impulse of a swing or a landed blow
## (game-design.md 8.1). It rides on top of the look: it never changes where the player looks.

var _pos: Vector3 = Vector3.ZERO
var _vel: Vector3 = Vector3.ZERO
var _stiffness: float = 220.0
var _damping: float = 20.0
var _max_rad: float = 0.1


func _init(stiffness: float, damping: float, max_deg: float) -> void:
	_stiffness = stiffness
	_damping = damping
	_max_rad = deg_to_rad(max_deg)


## `kick_deg`: (pitch up, yaw left, roll left) in degrees, as MoveDef.camera_kick. `scale` weights it.
func impulse(kick_deg: Vector3, scale: float) -> void:
	_vel += Vector3(deg_to_rad(kick_deg.x), deg_to_rad(kick_deg.y), deg_to_rad(kick_deg.z)) * scale * sqrt(_stiffness) * 0.5


func tick(delta: float) -> Vector3:
	_vel += (-_stiffness * _pos - _damping * _vel) * delta
	_pos += _vel * delta
	_pos = _pos.clamp(Vector3.ONE * -_max_rad, Vector3.ONE * _max_rad)
	return _pos


func current() -> Vector3:
	return _pos


func is_still() -> bool:
	return _pos.length() < 0.0005 and _vel.length() < 0.005
