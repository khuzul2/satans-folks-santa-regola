extends Node
## Writes the village's outsides for bake_share.py: `-- --out=<folder>` gives geometry.bin (triangles, 9 floats each, in the
## world) and ground.bin (the ground's height every ground_step_m over the box of village.json, x fastest, then z).
## Runs headless: `godot --headless --path . res://tools/forge/sky/village_geometry.tscn -- --out=<folder>`

const SETTINGS: String = "res://tools/forge/sky/village.json"
const NO_PLACES: Array[String] = ["poi_vegetation", "poi_far_forest", "poi_named_stones"]
const BUILDS_IN_TREE: String = "poi_dressing"           # fills its multimeshes only once it stands in the tree
const BUILD_FRAMES: int = 5
const NOT_IN_THE_WAY: Array[String] = ["glow", "flame", "room", "nave", "ivy", "litter", "shaft", "mirror", "smoke"]
const SMALLEST_M: float = 0.35                          # a mesh no longer than this hides no sky worth counting

var _bin: FileAccess
var _triangles: int = 0


func _ready() -> void:
	var out: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if out.is_empty():
		_fail("--out=<folder> is needed")
		return
	var settings: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
	var pois: Variant = JSON.parse_string(FileAccess.get_file_as_string(PlaceLoader.POIS_PATH))
	var field: HeightField = HeightField.shared()
	if not settings is Dictionary or not pois is Dictionary or field == null:
		_fail("cannot read %s, %s or the height field" % [SETTINGS, PlaceLoader.POIS_PATH])
		return
	var numbers: Dictionary = settings
	var places: Dictionary = pois
	var edges: Array = JsonUtil.get_array(numbers, "box")
	var left: float = edges[0]
	var back: float = edges[1]
	var width: float = edges[2]
	var depth: float = edges[3]
	var box: Rect2 = Rect2(left, back, width, depth)
	DirAccess.make_dir_recursive_absolute(out)
	_bin = FileAccess.open(out.path_join("geometry.bin"), FileAccess.WRITE)
	if _bin == null:
		_fail("cannot write into %s" % out)
		return
	for entry: Variant in JsonUtil.get_array(places, "pois"):
		var poi: Dictionary = entry
		await _place(poi, box, field)
	_bin.close()
	if _triangles == 0:
		_fail("no triangles: are the village's scenes there?")
		return
	if not _write_ground(out.path_join("ground.bin"), box, JsonUtil.get_float(numbers, "ground_step_m"), field):
		_fail("cannot write ground.bin into %s" % out)
		return
	print("[SKY] %d triangles" % _triangles)
	get_tree().quit()


func _fail(why: String) -> void:
	printerr("[SKY] %s" % why)
	get_tree().quit(1)


## Writes the triangles of one place of pois.json, if it has a scene and its centre lies within the box.
func _place(poi: Dictionary, box: Rect2, field: HeightField) -> void:
	var id: String = JsonUtil.get_string(poi, "id")
	var at: Vector2 = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
	var path: String = PlaceLoader.POI_SCENE_DIR + id + ".tscn"
	if id in NO_PLACES or not box.has_point(at) or not ResourceLoader.exists(path):
		return
	var node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	var turn: Basis = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw")))
	var base: Transform3D = Transform3D(turn, Vector3(at.x, field.height_at(at.x, at.y), at.y))
	var before: int = _triangles
	if id == BUILDS_IN_TREE:
		add_child(node)
		for i: int in BUILD_FRAMES:
			await get_tree().process_frame
	_walk(node, base, true)
	print("[SKY] %s %d" % [id, _triangles - before])
	node.queue_free()


## Writes what `node` and its children show; `at` is the parent's transform, or the place's own for its root.
func _walk(node: Node, at: Transform3D, is_root: bool) -> void:
	var here: Transform3D = at
	var spatial: Node3D = node as Node3D
	if spatial != null:
		if not spatial.visible:
			return
		if not is_root:
			here = at * spatial.transform
	var single: MeshInstance3D = node as MeshInstance3D
	if single != null and single.mesh != null and _wanted(single, single.mesh):
		_put(single.mesh, here)
	var many: MultiMeshInstance3D = node as MultiMeshInstance3D
	if many != null and many.multimesh != null and many.multimesh.mesh != null and _wanted(many, many.multimesh.mesh):
		for i: int in many.multimesh.instance_count:
			_put(many.multimesh.mesh, here * many.multimesh.get_instance_transform(i))
	for child: Node in node.get_children():
		_walk(child, here, false)


## Whether a mesh stands between the ground and the sky: not a shadow stand-in, a light effect, an inside or a small thing.
func _wanted(instance: GeometryInstance3D, mesh: Mesh) -> bool:
	if instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return false
	var names: String = (String(instance.name) + mesh.resource_path).to_lower()
	for part: String in NOT_IN_THE_WAY:
		if part in names:
			return false
	return mesh.get_aabb().get_longest_axis_size() > SMALLEST_M


func _put(mesh: Mesh, at: Transform3D) -> void:
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_INDEX] != null:
			var corners: PackedVector3Array = PackedVector3Array()
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in order:
				corners.append(points[i])
			points = corners
		if points.size() % 3 != 0:
			continue
		_bin.store_buffer((at * points).to_byte_array())
		_triangles += points.size() / 3


func _write_ground(path: String, box: Rect2, step: float, field: HeightField) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null or step <= 0.0:
		return false
	var heights: PackedFloat32Array = PackedFloat32Array()
	for iz: int in roundi(box.size.y / step) + 1:
		for ix: int in roundi(box.size.x / step) + 1:
			heights.append(field.height_at(box.position.x + ix * step, box.position.y + iz * step))
	file.store_buffer(heights.to_byte_array())
	file.close()
	return true
