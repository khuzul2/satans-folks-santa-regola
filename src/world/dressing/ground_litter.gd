class_name GroundLitter
extends Node3D
## The small things on the ground of the village and its roads: field stones, gravel, clods, straw, twigs, scraps. Patches about a metre
## across (tools/forge/ground/litter.py) lie where tools/world/scatter_litter.py put them, each tilted with the ground under it; heights
## are never baked. One MultiMesh per kind and cell, made when the player first comes near and shown while they are; the last metres before
## `reach` the shader lets every piece sink into the ground. Nothing here is solid. DressingField adds it to the world, and with it the
## forest's floor (ForestFloor), which lays its own patches the same way.

const DATA_PATH: String = "res://content_src/world/out/litter.json"
const MESHES_PATH: String = "res://assets/forged/world/ground_litter.glb"
const MATERIAL_PATH: String = "res://scenes/world/ground_litter.tres"
const CELL_M: float = 12.0
const CHECK_S: float = 0.25
## Kinds that lie flat: their shadow is no more than what the ground's own shading shows.
const FLAT: Array[String] = ["straw", "gravel"]
## The ground is measured this far from a patch's middle on each side to find how it leans.
const LEAN_M: float = 0.45

var reach: float = 26.0
var shadows: bool = true
var placed: int = 0
var data_path: String = DATA_PATH
var meshes_path: String = MESHES_PATH
var cell_m: float = CELL_M
## The material of a kind by the part of its name before "_"; "" is every other kind's.
var material_paths: Dictionary[String, String] = {"": MATERIAL_PATH}
var flat_kinds: Array[String] = FLAT

var _kinds: PackedStringArray = PackedStringArray()
var _meshes: Dictionary[String, Mesh] = {}
var _materials: Dictionary[String, ShaderMaterial] = {}
var _field: HeightField = null
var _items: Dictionary[Vector2i, Array] = {}
var _cells: Dictionary[Vector2i, Node3D] = {}
var _timer: float = CHECK_S
var _last_eye: Vector3 = Vector3.ZERO


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if not _load():
		set_process(false)
		return
	apply_quality()
	Settings.graphics_changed.connect(apply_quality)


## The level's reach and whether the pieces cast shadows (GraphicsTuning).
func apply_quality() -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning()
	reach = _reach_of(t)[Settings.graphics_level]
	shadows = t.litter_shadows[Settings.graphics_level]
	for material: ShaderMaterial in _materials.values():
		material.set_shader_parameter(&"reach", reach)
	for cell: Node3D in _cells.values():
		for child: Node in cell.get_children():
			(child as MultiMeshInstance3D).cast_shadow = _casts(child.name)


func _reach_of(t: GraphicsTuning) -> PackedFloat32Array:
	return t.litter_reach_m


func _load() -> bool:
	_field = HeightField.shared()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(data_path))
	if _field == null or not parsed is Dictionary:
		push_error("GroundLitter: cannot read %s (run the scatter script named in it)" % data_path)
		return false
	var data: Dictionary = parsed
	for kind: Variant in JsonUtil.get_array(data, "kinds"):
		_kinds.append(str(kind))
	var scene: Node = (load(meshes_path) as PackedScene).instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[str(node.name)] = (node as MeshInstance3D).mesh
	scene.free()
	for part: String in material_paths:
		_materials[part] = load(material_paths[part]) as ShaderMaterial
	for entry: Variant in JsonUtil.get_array(data, "items"):
		var item: Array = entry
		var cell: Vector2i = Vector2i(floori(JsonUtil.to_float(item[1]) / cell_m), floori(JsonUtil.to_float(item[2]) / cell_m))
		if not _items.has(cell):
			_items[cell] = []
		_items[cell].append(item)
		placed += 1
	return true


func _process(delta: float) -> void:
	_timer += delta
	if _timer < CHECK_S:
		return
	_timer = 0.0
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		show_round(camera.global_position)


## Shows the cells within reach of `eye`. At the start and after a leap to another place it makes all of them at once, on foot one a call.
func show_round(eye: Vector3) -> void:
	var leapt: bool = _cells.is_empty() or eye.distance_to(_last_eye) > cell_m
	_last_eye = eye
	var made: int = 0
	var span: int = ceili(reach / cell_m)
	var here: Vector2i = Vector2i(floori(eye.x / cell_m), floori(eye.z / cell_m))
	for cell: Vector2i in _cells:
		_cells[cell].visible = _far_off(cell, eye) < reach
	for dz: int in range(-span, span + 1):
		for dx: int in range(-span, span + 1):
			var cell: Vector2i = here + Vector2i(dx, dz)
			if _cells.has(cell) or not _items.has(cell) or _far_off(cell, eye) >= reach:
				continue
			if not leapt and made > 0:
				return
			_cells[cell] = _make(cell)
			made += 1


## Metres from `eye` to the nearest point of the cell, on the map.
func _far_off(cell: Vector2i, eye: Vector3) -> float:
	var at: Vector2 = Vector2(eye.x, eye.z)
	var low: Vector2 = Vector2(cell) * cell_m
	return at.distance_to(at.clamp(low, low + Vector2(cell_m, cell_m)))


func _casts(kind: String) -> GeometryInstance3D.ShadowCastingSetting:
	var flat: bool = kind.get_slice("_", 0) in flat_kinds
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and not flat else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make(cell: Vector2i) -> Node3D:
	var root: Node3D = Node3D.new()
	add_child(root)
	root.position = Vector3((cell.x + 0.5) * cell_m, _field.height_at((cell.x + 0.5) * cell_m, (cell.y + 0.5) * cell_m), (cell.y + 0.5) * cell_m)
	var by_kind: Dictionary[String, Array] = {}
	var dry: Dictionary[String, PackedFloat32Array] = {}
	for entry: Variant in _items[cell]:
		var item: Array = entry
		var x: float = item[1]
		var z: float = item[2]
		if _field.is_hole_at(x, z):
			continue
		var kind: String = _kinds[JsonUtil.to_int(item[0])]
		if not by_kind.has(kind):
			by_kind[kind] = []
			dry[kind] = PackedFloat32Array()
		by_kind[kind].append(pose(_field, x, z, deg_to_rad(JsonUtil.to_float(item[3])), JsonUtil.to_float(item[4])))
		dry[kind].append(JsonUtil.to_float(item[5]))
	for kind: String in by_kind:
		var many: MultiMesh = MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = _meshes[kind]
		many.instance_count = by_kind[kind].size()
		for i: int in range(many.instance_count):
			var at: Transform3D = by_kind[kind][i]
			at.origin -= root.position
			many.set_instance_transform(i, at)
			many.set_instance_custom_data(i, Color(dry[kind][i], 0.0, 0.0))
		var show: MultiMeshInstance3D = MultiMeshInstance3D.new()
		show.name = kind
		show.multimesh = many
		show.material_override = _materials.get(kind.get_slice("_", 0), _materials[""])
		show.layers = WorldEnvironmentController.SMALL_THINGS_LAYER
		show.cast_shadow = _casts(kind)
		root.add_child(show)
	return root


## A patch at x, z on the ground, leaning with it.
static func pose(field: HeightField, x: float, z: float, yaw: float, size: float) -> Transform3D:
	var fall_x: float = field.height_at(x + LEAN_M, z) - field.height_at(x - LEAN_M, z)
	var fall_z: float = field.height_at(x, z + LEAN_M) - field.height_at(x, z - LEAN_M)
	var up: Vector3 = Vector3(-fall_x, 2.0 * LEAN_M, -fall_z).normalized()
	var side: Vector3 = up.cross(Vector3(sin(yaw), 0.0, cos(yaw))).normalized()
	return Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3.ONE * size), Vector3(x, field.height_at(x, z), z))
