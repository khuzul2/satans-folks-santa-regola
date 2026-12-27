class_name BodyDistance
extends Node
## A detailed body (one whose glb has a `_light` sibling) shows the light mesh while the camera is far. A child of the actor,
## made only for such a body. Once ExactBody has taken the body over (it is wounded or cut) the mesh is left alone for good.

const NODE_NAME: StringName = &"BodyDistance"
const PHASES: int = 8                       # bodies are looked at on different frames

static var _made: int = 0
static var _wanting: Dictionary[BodyDistance, float] = {}     # near enough for the detailed mesh, and how they rank for it
static var _in_world: Dictionary[BodyDistance, bool] = {}      # those in the tree and still swapped: the limit counts them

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
		var to: Vector3 = _host.global_position - camera.global_position
		var behind: bool = to.dot(camera.global_basis.z) > 0.0
		look_from(to.length(), behind, _host.is_visible_in_tree())


## A body that comes into the world over the limit starts with the light mesh.
func _enter_tree() -> void:
	if not is_instance_valid(_body) or (_body.mesh != _detailed and _body.mesh != _light):
		return
	if _body.mesh == _detailed and _detailed_in_world(false) >= tuning.max_detailed:
		_body.mesh = _light
	_in_world[self] = true


func _exit_tree() -> void:
	_wanting.erase(self)
	_in_world.erase(self)


## Shows what suits a camera `distance_m` away. No more than `max_detailed` show the detailed mesh, the nearest first; those behind
## the camera or not shown at all come last. One goes up only while fewer than that show it, so that others' looks of a moment
## ago (before the camera turned) never add up to more.
func look_from(distance_m: float, behind: bool = false, shown: bool = true) -> void:
	if not is_instance_valid(_body):
		set_process(false)
		return
	if _host.has_node(NodePath(ExactBody.NAME)) or (_body.mesh != _detailed and _body.mesh != _light):
		_body.lod_bias = _lod_bias
		_wanting.erase(self)
		_in_world.erase(self)
		set_process(false)
		return
	var detailed: bool = _body.mesh == _detailed
	if not shown or distance_m > tuning.light_from_m or (not detailed and distance_m >= tuning.detailed_under_m):
		_wanting.erase(self)
		_show(_light)
	else:
		# one already detailed is held a little nearer in the ranking, so that two at the limit do not swap with every step
		var rank: float = distance_m + (tuning.light_from_m if behind else 0.0) - (tuning.keep_m if detailed else 0.0)
		_wanting[self] = rank
		var up: bool = _ahead_of(rank) < tuning.max_detailed and (detailed or _detailed_in_world(true) < tuning.max_detailed)
		_show(_detailed if up else _light)
	_body.lod_bias = tuning.far_lod_bias if distance_m > tuning.far_from_m else _lod_bias


func _ahead_of(rank: float) -> int:
	var n: int = 0
	for other: BodyDistance in _wanting:
		n += 1 if other != self and _wanting[other] < rank else 0
	return n


## The others with the detailed mesh; `seen_only`: not the hidden ones (a body asleep must not hold a place from one in sight).
func _detailed_in_world(seen_only: bool) -> int:
	var n: int = 0
	for other: BodyDistance in _in_world:
		if other != self and is_instance_valid(other._body) and other._body.mesh == other._detailed \
				and (not seen_only or other._host.is_visible_in_tree()):
			n += 1
	return n


func _show(mesh: Mesh) -> void:
	if _body.mesh != mesh:
		_body.mesh = mesh
