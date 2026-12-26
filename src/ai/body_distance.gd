class_name BodyDistance
extends Node
## A detailed body (one whose glb has a `_light` sibling) shows the light mesh while the camera is far. A child of the actor,
## made only for such a body. Once ExactBody has taken the body over (it is wounded or cut) the mesh is left alone for good.

const NODE_NAME: StringName = &"BodyDistance"
const PHASES: int = 8                       # bodies are looked at on different frames

static var _made: int = 0

var tuning: BodyDistanceTuning
var _host: Node3D
var _body: MeshInstance3D
var _detailed: Mesh
var _light: Mesh
var _lod_bias: float = 1.0
var _wait_s: float = 0.0


## Null for a body without a light sibling: it costs nothing.
static func mount(host: Node3D, model: Node) -> BodyDistance:
	if model == null:
		return null
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin == null:
			continue
		var light: Mesh = ExactBody.light_mesh(body)
		if light == null:
			return null
		var out: BodyDistance = BodyDistance.new()
		out.name = NODE_NAME
		out.tuning = BodyDistanceTuning.load_default()
		out._host = host
		out._body = body
		out._detailed = body.mesh
		out._light = light
		out._lod_bias = body.lod_bias
		out._wait_s = out.tuning.check_s * float(_made % PHASES) / float(PHASES)
		_made += 1
		host.add_child(out)
		return out
	return null


func _process(delta: float) -> void:
	_wait_s -= delta
	if _wait_s > 0.0:
		return
	_wait_s += tuning.check_s
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		look_from(camera.global_position.distance_to(_host.global_position))


## Shows what suits a camera `distance_m` away.
func look_from(distance_m: float) -> void:
	if not is_instance_valid(_body):
		set_process(false)
		return
	if _host.has_node(NodePath(ExactBody.NAME)) or (_body.mesh != _detailed and _body.mesh != _light):
		_body.lod_bias = _lod_bias
		set_process(false)
		return
	if distance_m > tuning.light_from_m:
		_show(_light)
	elif distance_m < tuning.detailed_under_m:
		_show(_detailed)
	_body.lod_bias = tuning.far_lod_bias if distance_m > tuning.far_from_m else _lod_bias


func _show(mesh: Mesh) -> void:
	if _body.mesh != mesh:
		_body.mesh = mesh
