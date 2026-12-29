class_name NardisFall
extends Node3D
## The Nardis Waterfall (game-design.md 3): a long white fall on the west wall, outside the slice. The forge's cliff
## and water (assets/forged/world/nardis/), a few cards of spray, the trees of the spur and a low roar that is heard
## by distance. It stands where nardis.json says, not on the slice's ground, which does not reach there. The rock is
## drawn as the backdrop is, so it is fogged and takes the snow line with it; the water stays free.

const JSON_PATH: String = "res://assets/forged/world/nardis/nardis.json"
const CLIFF_PATH: String = "res://assets/forged/world/nardis/nardis_cliff.glb"
const WATER_PATH: String = "res://assets/forged/world/nardis/nardis_water.glb"
const ROCK_MATERIAL: String = "res://assets/forged/materials/mat_nardis_rock.tres"
const WATER_SHADER: String = "res://shaders/fall_water.gdshader"
const MIST_SHADER: String = "res://shaders/fall_mist.gdshader"
const SOUND_CUE: StringName = &"cue_loop_waterfall"
const GROUP: StringName = &"nardis_fall"
const FULL_M: float = 55.0                   # the roar is at its full level this near the sound's place; the far end is the cue's max_distance
const INDOOR_DB: float = -30.0               # under a roof with the door shut nothing of it is left to hear
const FADE_DB_PER_S: float = 30.0
const SILENT_DB: float = -60.0
const RUN_LOST_M: Vector2 = Vector2(14.0, 40.0)      # metres below the pool
const CARDS_PER_PLACE: int = 4

static var _data: Dictionary = {}
static var _outline: PackedVector2Array = PackedVector2Array()
static var _water_materials: Dictionary = {}   # opacity -> ShaderMaterial; shared, so FarHaze.follow gets no new ones
static var _mist_material: ShaderMaterial

var _player: AudioStreamPlayer3D
var _cue: AudioCue
var _sound_at: Vector3


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data


static func point(key: String) -> Vector3:
	return _vec(JsonUtil.get_array(data(), key))


static func _vec(a: Array) -> Vector3:
	return Vector3(JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))


## The ground (x, z) that takes no far tree: the spur and the strip before the lower fall.
static func outline() -> PackedVector2Array:
	if _outline.is_empty():
		for entry: Variant in JsonUtil.get_array(data(), "outline"):
			var pair: Array = entry
			_outline.append(Vector2(JsonUtil.to_float(pair[0]), JsonUtil.to_float(pair[1])))
	return _outline


## The roar's level (dB, the cue's own included) for a listener `distance` metres from its place.
static func level_db(distance: float, cue: AudioCue) -> float:
	var near: float = clampf((cue.max_distance - distance) / (cue.max_distance - FULL_M), 0.0, 1.0)
	if near <= 0.0:
		return SILENT_DB
	return maxf(cue.volume_db + linear_to_db(near * near), SILENT_DB)


func _ready() -> void:
	add_to_group(GROUP)
	global_position = point("position")
	rotation = Vector3(0.0, deg_to_rad(JsonUtil.get_float(data(), "yaw_deg")), 0.0)
	_add_rock()
	_add_water()
	_add_mist()
	_add_trees()
	_add_sound()


func _add_rock() -> void:
	var cliff: Node3D = (load(CLIFF_PATH) as PackedScene).instantiate() as Node3D
	cliff.name = "Cliff"
	add_child(cliff)
	# The forge's material: the backdrop's shader, so the far fog and the snow line are fed to it as to the ring.
	var rock: ShaderMaterial = load(ROCK_MATERIAL) as ShaderMaterial
	FarHaze.follow(rock)
	SnowLine.follow(rock)
	_dress(cliff, rock)


func _add_water() -> void:
	var water: Node3D = (load(WATER_PATH) as PackedScene).instantiate() as Node3D
	water.name = "Water"
	add_child(water)
	# The two falls are solid white; the run below the pool is thinner and the trickles beside them thinner still. The woods below the cliff
	# take the run in: its lower end stood in the mist as a white splinter over the square's roofs.
	var falls: ShaderMaterial = _water_material(0.97)
	var run: ShaderMaterial = _water_material(0.7)
	run.set_shader_parameter(&"lost_m", RUN_LOST_M)
	var trickle: ShaderMaterial = _water_material(0.45)
	_dress(water, falls)
	for node: Node in water.find_children("water_trickle*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = trickle
	for node: Node in water.find_children("water_run", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = run


static func _water_material(opacity: float) -> ShaderMaterial:
	if not _water_materials.has(opacity):
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = load(WATER_SHADER) as Shader
		mat.set_shader_parameter(&"opacity", opacity)
		FarHaze.follow(mat)
		_water_materials[opacity] = mat
	var found: ShaderMaterial = _water_materials[opacity]
	return found


static func _shared_mist_material() -> ShaderMaterial:
	if _mist_material == null:
		_mist_material = ShaderMaterial.new()
		_mist_material.shader = load(MIST_SHADER) as Shader
		FarHaze.follow(_mist_material)
	return _mist_material


static func _dress(root: Node, material: Material) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var inst: MeshInstance3D = node as MeshInstance3D
		inst.material_override = material
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_mist() -> void:
	var places: Array = JsonUtil.get_array(data(), "mist")
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mm.mesh = quad
	mm.instance_count = places.size() * CARDS_PER_PLACE
	var i: int = 0
	for entry: Variant in places:
		var place: Dictionary = entry
		var at: Vector3 = _vec(JsonUtil.get_array(place, "at"))
		var radius: float = JsonUtil.get_float(place, "radius")
		for k: int in CARDS_PER_PLACE:
			var turn: float = TAU * float(k) / float(CARDS_PER_PLACE) + float(i)
			var off: Vector3 = Vector3(cos(turn) * 0.55, 0.12 * float(k) - 0.1, sin(turn) * 0.55) * radius
			var size: float = radius * (0.55 + 0.12 * float(k))
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), to_local(at + off)))
			mm.set_instance_custom_data(i, Color(JsonUtil.get_float(place, "strength"), 0.0, 0.0))
			i += 1
	_add_cards("Mist", mm, _shared_mist_material(), 20.0)


## The trees that stand on the spur ([x, y, z, scale]): the ridge trees' cards, so the snow falls on them too.
func _add_trees() -> void:
	var trees: Array = JsonUtil.get_array(data(), "trees")
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = FarForest.card_mesh()
	mm.instance_count = trees.size()
	for i: int in trees.size():
		var tree: Array = trees[i]
		var size: float = JsonUtil.to_float(tree[3])
		var at: Vector3 = _vec(tree) - Vector3(0.0, FarForest.SINK, 0.0)
		var xf: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * size), to_local(at))
		mm.set_instance_transform(i, Transform3D(global_basis.inverse() * Basis.from_scale(Vector3.ONE * size), xf.origin))
	_add_cards("Trees", mm, FarHaze.tree_material(false), FarForest.CARD_REACH)


func _add_cards(part: String, mm: MultiMesh, material: Material, margin: float) -> void:
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = part
	inst.multimesh = mm
	inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.extra_cull_margin = margin
	add_child(inst)


func _add_sound() -> void:
	_cue = Content.get_def(SOUND_CUE) as AudioCue
	_sound_at = point("sound")
	_player = AudioStreamPlayer3D.new()
	_player.name = "Roar"
	_player.stream = _cue.streams[0]
	_player.bus = _cue.bus
	_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED     # the level is level_db's
	_player.panning_strength = 0.6
	_player.volume_db = SILENT_DB
	add_child(_player)
	_player.global_position = _sound_at


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or _player == null:
		return
	advance(delta, camera.global_position, IndoorZone.player_is_indoors(), get_tree().get_first_node_in_group(DreamWorld.GROUP) != null)


## Moves the roar toward its level for this listener; it stops when there is nothing to hear.
func advance(delta: float, listener: Vector3, indoors: bool, dreaming: bool) -> void:
	var want: float = SILENT_DB if dreaming else level_db(listener.distance_to(_sound_at), _cue)
	if indoors:
		want = maxf(want + INDOOR_DB, SILENT_DB)
	_player.volume_db = move_toward(_player.volume_db, want, FADE_DB_PER_S * delta)
	if _player.volume_db > SILENT_DB + 0.5:
		if not _player.playing:
			_player.play()
	elif _player.playing:
		_player.stop()


func sound_db() -> float:
	return _player.volume_db
