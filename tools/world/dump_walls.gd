extends Node
## Writes the outsides of the village's houses as plain triangles, for tools that let something grow on them (tools/forge/build_ivy.py):
## captures/walls/<house>.bin = the length of a JSON head (u32), the head ({"parts": [{"node", "material", "count"}]}), then for every part
## its corners, nine 32-bit floats a triangle, in the frame of the house. What is only light or room (Glow, Room) is named by its node.
## Run after tools/world/bake_buildings.tscn: godot --headless --path . res://tools/world/dump_walls.tscn [-- --only=poi_church,poi_inn]

const BUILDINGS: String = "res://scenes/world/buildings/"
const POIS: String = "res://scenes/world/poi/"
const OUT: String = "res://captures/walls/"


func _ready() -> void:
	var only: PackedStringArray = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var names: PackedStringArray = []
	for file: String in DirAccess.get_files_at(BUILDINGS):
		if file.begins_with("poi_") and file.ends_with(".tscn") and not file.contains("__"):
			names.append(file.get_basename())
	names.append("poi_inn")
	for id: String in names:
		if only.is_empty() or only.has(id):
			_dump(id)
	get_tree().quit()


func _dump(id: String) -> void:
	var path: String = BUILDINGS + id + ".tscn"
	if not ResourceLoader.exists(path):
		path = POIS + id + ".tscn"
	var root: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	var head: Array[Dictionary] = []
	var body: PackedByteArray = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var drawn: MeshInstance3D = node as MeshInstance3D
		if drawn.mesh == null or not drawn.visible:
			continue
		var place: Transform3D = Transform3D.IDENTITY
		var up: Node = drawn
		while up != null and up != root:
			if up is Node3D:
				place = (up as Node3D).transform * place
			up = up.get_parent()
		for s: int in range(drawn.mesh.get_surface_count()):
			var arrays: Array = drawn.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
			var corners: PackedVector3Array = []
			corners.resize(order.size())
			for i: int in range(order.size()):
				corners[i] = place * verts[order[i]]
			var mat: Material = drawn.get_active_material(s)
			head.append({"node": String(root.get_path_to(drawn)), "material": mat.resource_path.get_file().get_basename() if mat != null else "",
					"count": order.size() / 3})
			body.append_array(corners.to_byte_array())
	root.free()
	var text: PackedByteArray = JSON.stringify({"parts": head}).to_utf8_buffer()
	var file: FileAccess = FileAccess.open(OUT + id + ".bin", FileAccess.WRITE)
	file.store_32(text.size())
	file.store_buffer(text)
	file.store_buffer(body)
	file.close()
	print("[WALLS] %s: %d parts, %d bytes" % [id, head.size(), body.size()])
