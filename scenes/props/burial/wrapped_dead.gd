class_name WrappedDead
extends Node3D
## A grown body sewn into coarse linen, tied at chest, knees and ankles. Origin: the middle of the body, along Z, the head to -Z, the back down;
## it lies on ground that is RESTS_M under the origin. A light mesh from as far as a villager shows theirs.

signal landed                                            # the body thrown with `throw` lies still

const RESTS_M: float = 0.13                              # the origin over the ground it lies on
const LONG_M: float = 1.74
const VARIANTS: int = 3

@export_range(0, 2) var variant: int = 0:
	set(value):
		variant = clampi(value, 0, VARIANTS - 1)
		_show()
@export_range(0.0, 1.0) var sag: float = 0.0:            # carried by shoulders and feet it hangs through in the middle
	set(value):
		sag = clampf(value, 0.0, 1.0)
		_show()

var _from: Transform3D
var _to: Transform3D
var _fly_s: float = -1.0
var _flight_s: float = 1.0


func _ready() -> void:
	_show()
	set_process(false)


## Lets it fly from where it is now to `to` (in the frame of its parent), as thrown by two bearers; `landed` follows. Returns the seconds it takes.
func throw(to: Transform3D) -> float:
	_from = transform
	_to = to
	_fly_s = 0.0
	_flight_s = flight_s(_from.origin.y - _to.origin.y)
	set_process(true)
	return _flight_s


## Seconds of a fall by `down_m` that begins with a little upward swing.
static func flight_s(down_m: float) -> float:
	const UP: float = 1.1
	return (UP + sqrt(maxf(UP * UP + 2.0 * 9.8 * down_m, 0.0))) / 9.8


func _process(delta: float) -> void:
	_fly_s += delta
	var share: float = minf(_fly_s / _flight_s, 1.0)
	var at: Vector3 = _from.origin.lerp(_to.origin, share)
	at.y = _from.origin.y + 1.1 * _fly_s - 4.9 * _fly_s * _fly_s if share < 1.0 else _to.origin.y
	transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(_to.basis.get_rotation_quaternion(), smoothstep(0.0, 1.0, share))), at)
	if share >= 1.0:
		set_process(false)
		landed.emit()


func _show() -> void:
	pass
