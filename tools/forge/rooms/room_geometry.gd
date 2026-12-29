extends Node
## Writes a building's triangles and lamps for bake_room.py: `-- --scene=res://….tscn --out=<folder>` gives geo.bin
## (triangles, 9 floats each, in the frame of the building's root) and geo.json (per surface: node, material, colour; lamps).
## Runs headless: `godot --headless --path . res://tools/forge/rooms/room_geometry.tscn -- --scene=… --out=…`

const COLOURS: Array[StringName] = [&"albedo_tex", &"tint", &"saturation"]


func _ready() -> void:
	var scene: String = ""
	var out: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			scene = arg.trim_prefix("--scene=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var packed: PackedScene = load(scene) as PackedScene
	if packed == null or out.is_empty():
		printerr("[ROOM] --scene=<res path of a building> --out=<folder> are needed")
		get_tree().quit(1)
		return
	var house: Node3D = packed.instantiate() as Node3D
	house.process_mode = Node.PROCESS_MODE_DISABLED
	var energies: Dictionary[Node, float] = {}        # as built: once in the tree the hour of the day changes them
	for node: Node in house.find_children("*", "OmniLight3D", true, false):
		energies[node] = (node as OmniLight3D).light_energy
	add_child(house)
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(out)
	var bin: FileAccess = FileAccess.open(out.path_join("geo.bin"), FileAccess.WRITE)
	var surfaces: Array[Dictionary] = []
	for node: Node in house.find_children("*", "MeshInstance3D", true, false):
		_mesh(house, node as MeshInstance3D, bin, surfaces)
	var lamps: Array[Dictionary] = []
	for node: Node in energies:
		var lamp: OmniLight3D = node as OmniLight3D
		var at: Vector3 = house.to_local(lamp.global_position)
		var home: HouseRoom = lamp as HouseRoom
		if home != null:                              # it stands in the middle by day; the bounce is that of its flame
			at = home.flame_at + home.above()
		lamps.append({"node": str(house.get_path_to(lamp)), "at": [at.x, at.y, at.z], "energy": energies[node]})
	bin.close()
	var text: FileAccess = FileAccess.open(out.path_join("geo.json"), FileAccess.WRITE)
	text.store_string(JSON.stringify({"scene": scene, "surfaces": surfaces, "lamps": lamps}, " "))
	text.close()
	print("[ROOM] %s: %d surfaces, %d lamps" % [scene, surfaces.size(), lamps.size()])
	get_tree().quit()


func _mesh(house: Node3D, node: MeshInstance3D, bin: FileAccess, surfaces: Array[Dictionary]) -> void:
	if node.mesh == null or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return
	var to_house: Transform3D = house.global_transform.affine_inverse() * node.global_transform
	for s: int in node.mesh.get_surface_count():
		var arrays: Array = node.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_INDEX] != null:
			var corners: PackedVector3Array = PackedVector3Array()
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in order:
				corners.append(points[i])
			points = corners
		var bytes: PackedByteArray = (to_house * points).to_byte_array()
		var entry: Dictionary = {"node": str(house.get_path_to(node)), "at": bin.get_position(), "bytes": bytes.size()}
		bin.store_buffer(bytes)
		var material: Material = node.get_active_material(s)
		if material != null:
			entry["mat"] = material.resource_name if not material.resource_name.is_empty() else material.resource_path.get_file().get_basename()
		var shader: ShaderMaterial = material as ShaderMaterial
		if shader != null:
			for key: StringName in COLOURS:
				entry[key] = _plain(shader.get_shader_parameter(key))
		surfaces.append(entry)


func _plain(value: Variant) -> Variant:
	if value is Resource:
		var resource: Resource = value
		return resource.resource_path
	if value is Color:
		var c: Color = value
		return [c.r, c.g, c.b]
	return value
