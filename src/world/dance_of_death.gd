class_name DanceOfDeath
extends Node3D
## The Dance of Death on the church's outside wall (game-design.md 12.4): a black arrow stands in a figure at the next dawn
## after that one of the key cast has died. A child of the church POI, in its own coordinates (PlaceLoader; the Dream's
## church gets none). The figures' places come from the painting's own dance.json: u along `right`, v up, from the lower left
## corner, at the breast. Which arrows stand is read from the valley's dead alone, so they hold for later runs. No arrow
## comes or goes while the wall is in view. Nothing can be done with them: no body, no text, no prompt.

const DATA_PATH: String = "res://assets/forged/textures/tex_dance/dance.json"
const ARROW_PATH: String = "res://assets/forged/held/arrow.glb"
const SOUL_PATH: String = "res://content/rules/soul.tres"
const GROUP: StringName = &"dance_of_death"
## Of the 13, the two that are not in the key cast of the village (SoulTuning.key_cast has the other 11). Neither has a
## body yet: their death may be only a flag, without a day.
const INQUISITOR: StringName = &"npc_inquisitor"
const MICLET: StringName = &"npc_miclet"

const CHECK_S: float = 0.5
const FAR_M: float = 90.0              # beyond this the fog hides the wall
const VIEW_MARGIN: float = 1.2         # the frustum is grown by this share...
const VIEW_SLACK_M: float = 0.8        # ...and by this much
const SAMPLE_M: float = 1.2
const ARROW_LENGTH_M: float = 0.7      # its head is at -Z, its nock at the origin
const SUNK_M: float = 0.06
const TILT_DEG: Vector2 = Vector2(-16.0, 4.0)      # the nock hangs low more often than it stands up
const TURN_DEG: float = 14.0
const BLACK: Color = Color(0.018, 0.017, 0.016)
const CRACK: Color = Color(0.09, 0.085, 0.08)
const CRACKS: int = 6
const CRACK_M: Vector2 = Vector2(0.03, 0.11)
const CRACK_WIDTH_M: float = 0.006

var data_path: String = DATA_PATH      # tests set this before adding it to the tree
var arrows: Dictionary[StringName, Node3D] = {}

var _figures: Dictionary[StringName, Vector3] = {}       # id -> the breast on the wall, in this node's coordinates
var _normal: Vector3 = Vector3.RIGHT
var _samples: PackedVector3Array = PackedVector3Array()  # over the whole panel
var _left: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_read()
	Bus.day_started.connect(_on_day)
	refresh(false)                     # as loaded: at once


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = CHECK_S
		refresh()


func _on_day(_day: int) -> void:
	refresh()


## The 13 who have a figure that can take an arrow. The child and the devil are not among them.
static func cast() -> Array[StringName]:
	var out: Array[StringName] = [INQUISITOR, MICLET]
	out.append_array((load(SOUL_PATH) as SoulTuning).key_cast)
	return out


## Those of the cast who died before today (a day begins at 05:00).
static func due(dead: Dictionary[StringName, int], today: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in cast():
		if dead.has(id) and dead[id] < today:
			out.append(id)
	return out


## The Inquisitor and Miclet may be dead by a flag alone: the day it is noticed goes into the valley's dead, where
## everybody else's already is, so their arrow comes at the next dawn and outlives the run.
func _notice() -> void:
	var dead: Dictionary[StringName, int] = Game.state.valley.dead_npcs
	if Game.state.miclet.dead and not dead.has(MICLET):
		dead[MICLET] = Clock.day()
	if Game.state.church.inquisitor_dead and not dead.has(INQUISITOR):
		dead[INQUISITOR] = Clock.day()


## Brings the wall up to date. With `seen_matters` nothing changes while the wall is in view.
func refresh(seen_matters: bool = true) -> void:
	_notice()
	var want: Array[StringName] = due(Game.state.valley.dead_npcs, Clock.day())
	var changed: Array[StringName] = []
	for id: StringName in want:
		if _figures.has(id) and not arrows.has(id):
			changed.append(id)
	for id: StringName in arrows:
		if not want.has(id):
			changed.append(id)          # the yard put back what was never true
	if changed.is_empty() or (seen_matters and in_view(get_viewport().get_camera_3d())):
		return
	for id: StringName in changed:
		if arrows.has(id):
			arrows[id].queue_free()
			arrows.erase(id)
		else:
			arrows[id] = _make_arrow(id)


## Whether any of the wall is inside the camera's frustum, grown, and nearer than the fog. Walls are not trusted to hide it.
func in_view(cam: Camera3D) -> bool:
	if cam == null:
		return false
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var tan_v: float = tan(deg_to_rad(cam.fov) * 0.5)
	var tan_h: float = tan_v * size.x / maxf(size.y, 1.0)
	var to_cam: Transform3D = cam.global_transform.affine_inverse()
	for s: Vector3 in _samples:
		var p: Vector3 = to_cam * (global_transform * s)
		var depth: float = -p.z
		if depth <= -VIEW_SLACK_M or p.length() > FAR_M:
			continue
		if absf(p.x) <= maxf(depth, 0.0) * tan_h * VIEW_MARGIN + VIEW_SLACK_M \
				and absf(p.y) <= maxf(depth, 0.0) * tan_v * VIEW_MARGIN + VIEW_SLACK_M:
			return true
	return false


## A missing or broken file leaves the wall without arrows, quietly.
func _read() -> void:
	if not FileAccess.file_exists(data_path):
		return
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(data_path)) != OK or not json.data is Dictionary:
		return
	var root: Dictionary = json.data
	var panel: Dictionary = JsonUtil.get_dict(root, "panel")
	var origin: Vector3 = JsonUtil.get_vec3(panel, "origin")
	var right: Vector3 = JsonUtil.get_vec3(panel, "right").normalized()
	var normal: Vector3 = JsonUtil.get_vec3(panel, "normal").normalized()
	var width: float = JsonUtil.get_float(panel, "width_m")
	var height: float = JsonUtil.get_float(panel, "height_m")
	if width <= 0.0 or height <= 0.0 or right.is_zero_approx() or normal.is_zero_approx():
		return
	_normal = normal
	var across: int = ceili(width / SAMPLE_M)
	var up: int = ceili(height / SAMPLE_M)
	for i: int in range(across + 1):
		for j: int in range(up + 1):
			_samples.append(origin + right * (width * i / across) + Vector3.UP * (height * j / up))
	var known: Array[StringName] = cast()
	for entry: Variant in JsonUtil.get_array(root, "figures"):
		if not entry is Dictionary:
			continue
		var figure: Dictionary = entry
		var id: StringName = StringName(JsonUtil.get_string(figure, "id"))
		if known.has(id) and figure.has("u_m") and figure.has("v_m"):
			_figures[id] = origin + right * JsonUtil.get_float(figure, "u_m") + Vector3.UP * JsonUtil.get_float(figure, "v_m")


## The arrow and the cracked plaster round it, leaning its own way (seeded by the valley and the figure).
func _make_arrow(id: StringName) -> Node3D:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([Game.state.valley.world_seed, "dance", String(id)])
	var root: Node3D = Node3D.new()
	root.name = String(id)
	root.position = _figures[id]
	add_child(root)
	# the node's +Z points out of the wall, so the arrow's head (-Z) points into it
	var out: Basis = Basis.looking_at(-_normal, Vector3.UP)
	var lean: Basis = Basis(Vector3.UP, deg_to_rad(rng.randf_range(-TURN_DEG, TURN_DEG))) \
			* Basis(out.x, deg_to_rad(-rng.randf_range(TILT_DEG.x, TILT_DEG.y)))
	var packed: PackedScene = load(ARROW_PATH) as PackedScene
	if packed != null:
		var arrow: Node3D = packed.instantiate() as Node3D
		arrow.name = "Arrow"
		var basis: Basis = lean * out
		arrow.transform = Transform3D(basis, -_normal * SUNK_M + basis.z * ARROW_LENGTH_M)
		var black: StandardMaterial3D = _flat(BLACK)
		for node: Node in arrow.find_children("*", "MeshInstance3D", true, false):
			(node as MeshInstance3D).material_override = black
		root.add_child(arrow)
	root.add_child(_cracks(rng, out))
	return root


func _cracks(rng: RandomNumberGenerator, out: Basis) -> MeshInstance3D:
	var points: PackedVector3Array = PackedVector3Array()
	var lift: Vector3 = _normal * 0.004
	for i: int in range(CRACKS):
		var angle: float = TAU * (i + rng.randf_range(-0.3, 0.3)) / CRACKS
		var along: Vector3 = out.x * cos(angle) + out.y * sin(angle)
		var side: Vector3 = _normal.cross(along) * CRACK_WIDTH_M
		points.append_array([lift - side, lift + along * rng.randf_range(CRACK_M.x, CRACK_M.y), lift + side])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(points.size())
	normals.fill(_normal)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material: StandardMaterial3D = _flat(CRACK)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Cracks"
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _flat(colour: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.95
	m.metallic_specular = 0.15
	return m
