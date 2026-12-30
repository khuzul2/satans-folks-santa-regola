class_name WrappedDead
extends Node3D
## A grown body sewn into coarse linen, tied at chest, knees and ankles. Origin: the middle of the body, along Z, the head to -Z, the back down;
## it lies on ground that is RESTS_M under the origin. From FAR_M on a light mesh is drawn.

signal landed                                            # the body thrown with `throw` lies still

const RESTS_M: float = 0.13                              # the origin over the ground it lies on
const LONG_M: float = 2.0                                # with the gathered ends of the linen
const VARIANTS: int = 3
const FAR_M: float = 9.0
const SOILED_THROWN: float = 0.45                        # `soiled` of one who was thrown into a grave
const HELD_M: float = 1.0                                # so high over the ground two bearers let go of it
const GAIN_DOWN: float = 0.85                            # of the linen's paleness left where `light` is 0...
const SKY_DOWN: float = 0.6                              # ...of the sky's light...
const GAIN_SOILED: float = 0.72                          # ...and of its paleness with all the earth on it
const MUD_M: Vector2 = Vector2(0.05, 0.22)               # how high the earth goes up its sides, from a little to all of it
const MUD_UNEVEN: float = 0.22
const EARTH: Color = Color(0.17, 0.145, 0.12)            # what is trodden into the linen in broad patches
const FOLDER: String = "res://assets/forged/props/burial/wrapped_dead_%s.glb"
const NAMES: Array[String] = ["a", "b", "c"]
## Where two men take hold, by variant: the linen at the shoulders and at the feet, right hand and left hand mirror each other in x.
const HOLD_HEAD: Array[Vector3] = [Vector3(0.205, -0.060, -0.60), Vector3(0.175, -0.060, -0.57), Vector3(0.22, -0.060, -0.60)]
const HOLD_FEET: Array[Vector3] = [Vector3(0.085, -0.005, 0.86), Vector3(0.080, 0.0, 0.82), Vector3(0.09, -0.005, 0.87)]

static var _meshes: Dictionary[String, Mesh] = {}
static var _materials: Dictionary[String, Material] = {}

@export_range(0, 2) var variant: int = 0:
	set(value):
		variant = clampi(value, 0, VARIANTS - 1)
		_changed()
@export_range(0.0, 1.0) var sag: float = 0.0:            # carried by shoulders and feet it hangs through in the middle
	set(value):
		sag = clampf(value, 0.0, 1.0)
		_changed()
## The share of the light that reaches it: less down in a grave (BurialEarth.light_at). Linen stays paler than the earth it lies on.
@export_range(0.0, 1.0) var light: float = 1.0:
	set(value):
		light = clampf(value, 0.0, 1.0)
		_changed()
## How much earth is on its linen: up from the ground it lies on, and trodden into it. Set it when it lies where it stays.
@export_range(0.0, 1.0) var soiled: float = 0.0:
	set(value):
		soiled = clampf(value, 0.0, 1.0)
		_changed()

var _from: Transform3D
var _to: Transform3D
var _fly_s: float = -1.0
var _flight_s: float = 1.0
var _hung: float = 0.0
var _lit: float = 1.0
var _lit_there: float = 1.0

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
	_lit = light
	_lit_there = minf(light, BurialEarth.light_at(_from.origin.y - _to.origin.y - HELD_M))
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
	light = lerpf(_lit, _lit_there, smoothstep(0.4, 1.0, share))
	if share >= 1.0:
		_fly_s = -1.0
		soiled = maxf(soiled, SOILED_THROWN)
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
			RainCover.spare(body)
		body.set_blend_shape_value(0, sag)
		for s: int in range(mesh.get_surface_count()):
			body.set_surface_override_material(s, null if light > 0.99 and soiled < 0.01 else _lying_there(mesh.surface_get_material(s), light, soiled))
		if soiled > 0.0 and is_inside_tree():
			body.set_instance_shader_parameter(&"ground_y", global_position.y - RESTS_M)


static func _mesh_of(id: String) -> Mesh:
	if not _meshes.has(id):
		var scene: Node = (load(FOLDER % id) as PackedScene).instantiate()
		_meshes[id] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[id]


## One material for each tenth of the light and of the earth on it, shared by all that lie so. The light of the sky comes in less down there
## (`ambient_share`), the sun where it reaches as bright as ever: by `value_gain` alone the linen got darker than the floor, which mirrors the sky.
static func _lying_there(from: Material, share: float, earth: float) -> Material:
	var step: float = snappedf(share, 0.1)
	var dirt: float = snappedf(earth, 0.1)
	var key: String = "%s %.1f %.1f" % [from.resource_path, step, dirt]
	if not _materials.has(key):
		var mat: ShaderMaterial = from.duplicate() as ShaderMaterial
		var worn: float = mat.get_shader_parameter(&"grime_amount")
		mat.set_shader_parameter(&"value_gain", lerpf(GAIN_DOWN, 1.0, step) * lerpf(1.0, GAIN_SOILED, dirt))
		mat.set_shader_parameter(&"ambient_share", lerpf(SKY_DOWN, 1.0, step))
		mat.set_shader_parameter(&"grime_amount", lerpf(worn, 1.0, dirt))
		if dirt > 0.0:
			mat.set_shader_parameter(&"mud_line_height", lerpf(MUD_M.x, MUD_M.y, dirt))
			mat.set_shader_parameter(&"mud_line_noise", MUD_UNEVEN)
			mat.set_shader_parameter(&"soot_color", EARTH)
			mat.set_shader_parameter(&"soot_amount", minf(dirt * 1.6, 1.0))
		_materials[key] = mat
	return _materials[key]
