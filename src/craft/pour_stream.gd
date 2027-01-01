class_name PourStream
extends MeshInstance3D
## What runs from a lip into a vessel at the bench (shaders/craft_stream.gdshader): it comes out, falls, and after the last of it a drop or two.

const SIDES: int = 10
const RINGS: int = 28
const SHADER: String = "res://shaders/craft_stream.gdshader"
const FALL_S: float = 0.13                       # from the lip to the vessel
const DRIP_AFTER_S: Array[float] = [0.22, 0.62]
const DROP_SPAN: float = 0.05

static var _tube: ArrayMesh = null

var running: bool = false
var width: float = 0.002                         # its radius at the lip
var _mat: ShaderMaterial
var _head: float = 0.0
var _tail: float = 1.0
var _since: float = 9.0


func _init() -> void:
	name = "Stream"
	mesh = _tube_mesh()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 1.0
	_mat = ShaderMaterial.new()
	_mat.shader = load(SHADER) as Shader
	material_override = _mat
	visible = false


func dress(tint: Color, value: float, thick: float) -> void:
	_mat.set_shader_parameter(&"tint", tint)
	_mat.set_shader_parameter(&"value", value)
	_mat.set_shader_parameter(&"thick", thick)


## One frame: `on` it runs from `from` to `to` (this node's frame).
func run(delta: float, on: bool, from: Vector3, to: Vector3) -> void:
	if on and not running:
		_head = 0.0
		_tail = 0.0
	if on:
		_head = minf(_head + delta / FALL_S * (0.5 + 1.2 * _head), 1.0)
		_since = 0.0
	elif running or _tail < 1.0:
		_head = minf(_head + delta / FALL_S, 1.0)
		_tail = minf(_tail + delta / FALL_S * (0.4 + 1.6 * _tail), 1.0)
		_since += delta
	else:
		_since += delta
	running = on
	var head: float = _head
	var tail: float = _tail
	var radius: float = width
	if not on and _tail >= 1.0:
		for at: float in DRIP_AFTER_S:
			var way: float = (_since - at) / FALL_S
			if way > 0.0 and way < 1.0:
				tail = way * way
				head = minf(tail + DROP_SPAN, 1.0)
				radius = width * 0.8
	visible = head > tail
	if visible:
		_mat.set_shader_parameter(&"from", from)
		_mat.set_shader_parameter(&"to", to)
		_mat.set_shader_parameter(&"radius", radius)
		_mat.set_shader_parameter(&"head", head)
		_mat.set_shader_parameter(&"tail", tail)


static func _tube_mesh() -> ArrayMesh:
	if _tube != null:
		return _tube
	var at: PackedVector3Array = PackedVector3Array()
	var out: PackedVector3Array = PackedVector3Array()
	var index: PackedInt32Array = PackedInt32Array()
	for ring: int in range(RINGS + 1):
		for side: int in range(SIDES):
			var angle: float = TAU * float(side) / float(SIDES)
			at.append(Vector3(cos(angle), float(ring) / float(RINGS), sin(angle)))
			out.append(Vector3(cos(angle), 0.0, sin(angle)))
	for ring: int in range(RINGS):
		for side: int in range(SIDES):
			var a: int = ring * SIDES + side
			var b: int = ring * SIDES + (side + 1) % SIDES
			index.append_array(PackedInt32Array([a, b, a + SIDES, b, b + SIDES, a + SIDES]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = out
	arrays[Mesh.ARRAY_INDEX] = index
	_tube = ArrayMesh.new()
	_tube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _tube
