extends Node
## Makes the meshes of the ivy: captures/ivy/<plant>.bin (tools/forge/build_ivy.py) -> assets/forged/nature/ivy/<plant>.res, one surface with
## four levels of detail and mat_ivy. Each level has corners of its own: from afar sprigs stand for the leaves.
## Run: godot --headless --path . res://tools/world/bake_ivy.tscn [-- --only=ivy_inn,ivy_tower]

const PLANTS: String = "res://content_src/world/ivy.json"
const SOURCE: String = "res://captures/ivy/%s.bin"
const OUT: String = "res://assets/forged/nature/ivy/"
const MATERIAL: String = "res://assets/forged/materials/mat_ivy.tres"


func _ready() -> void:
	var only: PackedStringArray = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var failed: int = 0
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLANTS))
	for entry: Variant in JsonUtil.get_array(parsed, "plants"):
		var plant: Dictionary = entry
		var id: String = JsonUtil.get_string(plant, "id")
		if only.is_empty() or only.has(id):
			failed += _bake(id)
	get_tree().quit(1 if failed > 0 else 0)


func _bake(id: String) -> int:
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(SOURCE % id)
	if raw.size() < 8:
		push_error("bake_ivy: cannot read %s" % (SOURCE % id))
		return 1
	var at: int = 4 + raw.decode_u32(0)
	var head: Dictionary = JSON.parse_string(raw.slice(4, at).get_string_from_utf8())
	var count: int = JsonUtil.to_int(head["vertices"])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = raw.slice(at, at + count * 12).to_vector3_array()
	at += count * 12
	arrays[Mesh.ARRAY_NORMAL] = raw.slice(at, at + count * 12).to_vector3_array()
	at += count * 12
	var along: PackedVector3Array = raw.slice(at, at + count * 12).to_vector3_array()
	at += count * 12
	var tangents: PackedFloat32Array = []
	tangents.resize(count * 4)
	for i: int in range(count):
		tangents[i * 4] = along[i].x
		tangents[i * 4 + 1] = along[i].y
		tangents[i * 4 + 2] = along[i].z
		tangents[i * 4 + 3] = 1.0 if raw[at + count * 8 + i * 4 + 3] > 0 else -1.0      # the alpha of the colours, which follow the UV
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = raw.slice(at, at + count * 8).to_vector2_array()
	at += count * 8
	var colors: PackedColorArray = []
	colors.resize(count)
	for i: int in range(count):
		colors[i] = Color8(raw[at + i * 4], raw[at + i * 4 + 1], raw[at + i * 4 + 2])
	arrays[Mesh.ARRAY_COLOR] = colors
	at += count * 4
	var lods: Dictionary = {}
	var tris: Array = head["tris"]
	var edges: Array = head["lod_edge"]
	for level: int in range(tris.size()):
		var size: int = JsonUtil.to_int(tris[level]) * 12
		var order: PackedInt32Array = raw.slice(at, at + size).to_int32_array()
		at += size
		if level == 0:
			arrays[Mesh.ARRAY_INDEX] = order
		elif not order.is_empty():
			lods[JsonUtil.to_float(edges[level - 1])] = order
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	mesh.surface_set_material(0, load(MATERIAL) as Material)
	mesh.resource_name = id
	var failed: Error = ResourceSaver.save(mesh, OUT + id + ".res", ResourceSaver.FLAG_COMPRESS)
	print("[IVY] %s: %d corners, triangles %s, %s" % [id, count, tris, error_string(failed)])
	return 0 if failed == OK else 1
