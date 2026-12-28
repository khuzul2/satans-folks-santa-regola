class_name WrappedDead
extends Node3D
## A grown body sewn into coarse linen, tied at chest, knees and ankles. Origin: the middle of the body, along Z, the head to -Z, the back down;
## it lies on ground that is RESTS_M under the origin. From FAR_M on a light mesh is drawn.

signal landed                                            # the body thrown with `throw` lies still

const RESTS_M: float = 0.13                              # the origin over the ground it lies on
const LONG_M: float = 2.0                                # with the gathered ends of the linen
const VARIANTS: int = 3
const FAR_M: float = 9.0
const FOLDER: String = "res://assets/forged/props/burial/wrapped_dead_%s.glb"
const NAMES: Array[String] = ["a", "b", "c"]
## Where two men take hold, by variant: the linen at the shoulders and at the feet, right hand and left hand mirror each other in x.
const HOLD_HEAD: Array[Vector3] = [Vector3(0.205, -0.060, -0.60), Vector3(0.175, -0.060, -0.57), Vector3(0.22, -0.060, -0.60)]
const HOLD_FEET: Array[Vector3] = [Vector3(0.085, -0.005, 0.86), Vector3(0.080, 0.0, 0.82), Vector3(0.09, -0.005, 0.87)]

static var _meshes: Dictionary[String, Mesh] = {}
static var _dim: Dictionary[String, Material] = {}

@export_range(0, 2) var variant: int = 0:
	set(value):
		variant = clampi(value, 0, VARIANTS - 1)
		_changed()
@export_range(0.0, 1.0) var sag: float = 0.0:            # carried by shoulders and feet it hangs through in the middle
	set(value):
		sag = clampf(value, 0.0, 1.0)
		_changed()
## The share of the light that reaches it: less down in a grave (BurialEarth.light_at).
@export_range(0.0, 1.0) var light: float = 1.0:
	set(value):
		light = clampf(value, 0.0, 1.0)
		_changed()

var _from: Transform3D
var _to: Transform3D
var _fly_s: float = -1.0
var _flight_s: float = 1.0
var _hung: float = 0.0

@onready var near: MeshInstance3D = $Near
@onready var far: MeshInstance3D = $Far


func _ready() -> void:
	set_process(_fly_s >= 0.0)
	_show()


## Lets it fly from where it is now to `to` (in the frame of its parent), as thrown by two bearers; `landed` follows. Returns the seconds it takes.
func throw(to: Transform3D) -> float:
	_from = transform
	_to = to
	_fly_s = 0.0
	_hung = sag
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
	sag = _hung * (1.0 - smoothstep(0.0, 0.5, share))
	if share >= 1.0:
		_fly_s = -1.0
		set_process(false)
		landed.emit()


func _changed() -> void:
	if is_node_ready():
		_show()


func _show() -> void:
	for lod: int in range(2):
		var body: MeshInstance3D = near if lod == 0 else far
		var mesh: Mesh = _mesh_of(NAMES[variant] + ("" if lod == 0 else "_light"))
		if body.mesh != mesh:
			body.mesh = mesh
		body.set_blend_shape_value(0, sag)
		for s: int in range(mesh.get_surface_count()):
			body.set_surface_override_material(s, null if light > 0.99 else _dimmed(mesh.surface_get_material(s), light))


static func _mesh_of(id: String) -> Mesh:
	if not _meshes.has(id):
		var scene: Node = (load(FOLDER % id) as PackedScene).instantiate()
		_meshes[id] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[id]


## One darker material for each twentieth of the light, shared by all that lie there.
static func _dimmed(from: Material, share: float) -> Material:
	var step: float = snappedf(share, 0.05)
	var key: String = "%s %.2f" % [from.resource_path, step]
	if not _dim.has(key):
		var mat: ShaderMaterial = from.duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"value_gain", step)
		_dim[key] = mat
	return _dim[key]
