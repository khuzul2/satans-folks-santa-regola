class_name ThrownEarth
extends Node3D
## A spadeful of earth in the air (SpadeHeld): it leaves the blade in one, comes apart into a few clods as it flies, and is gone when it has fallen
## among the rest.

const FALL: float = 9.8
const SINKS_S: float = 0.16                              # ...into the heap, once it is there
const CLODS: Array[Vector3] = [Vector3(0.03, 0.02, 0.05), Vector3(0.34, 0.20, -0.22), Vector3(-0.30, -0.16, 0.26), Vector3(0.05, 0.36, 0.30), Vector3(-0.16, 0.10, -0.40)]      # the way each goes, m/s
const SIZES: Array[float] = [1.0, 0.62, 0.54, 0.44, 0.36]
const LOSES: float = 0.4                                 # of its size, as it comes apart

var _speed: Vector3 = Vector3.ZERO
var _flies_s: float = 0.5
var _age_s: float = 0.0
var _middle: Vector3 = Vector3.ZERO                      # of the mesh, which is made where it lies on the blade
var _spin: Vector3 = Vector3(2.1, 0.7, 1.4)
var _clods: Array[MeshInstance3D] = []


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## What lay on the blade as `earth` flies to `to` in `seconds`.
func fly(earth: MeshInstance3D, to: Vector3, seconds: float) -> void:
	_middle = earth.mesh.get_aabb().get_center()
	global_transform = earth.global_transform.translated_local(_middle)
	_flies_s = seconds
	_speed = (to - global_position) / seconds + Vector3.UP * FALL * seconds * 0.5
	for i: int in range(CLODS.size()):
		var clod: MeshInstance3D = MeshInstance3D.new()
		clod.mesh = earth.mesh
		add_child(clod)
		_clods.append(clod)
	_place()


func _process(delta: float) -> void:
	_age_s += delta
	global_position += _speed * delta - Vector3.UP * FALL * delta * delta * 0.5
	_speed.y -= FALL * delta
	global_basis = Basis.from_euler(_spin * delta) * global_basis
	_place()
	if _age_s >= _flies_s + SINKS_S:
		queue_free()


func _place() -> void:
	var there: float = maxf(1.0 - smoothstep(_flies_s - 0.04, _flies_s + SINKS_S, _age_s), 0.01)
	var apart: float = clampf(_age_s / _flies_s, 0.0, 1.0)
	for i: int in range(_clods.size()):
		var size: float = SIZES[i] * there * (1.0 - LOSES * apart)
		var turned: Basis = Basis.from_euler(Vector3(1.3, 2.1, 0.7) * float(i)).scaled(Vector3.ONE * size)
		_clods[i].transform = Transform3D(turned, CLODS[i] * _age_s - turned * _middle)
