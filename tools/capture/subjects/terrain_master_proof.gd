class_name TerrainMasterProof
extends Node3D
## Look-dev subject: the static slice world with every terrain chunk drawn with terrain_master.tres (the generated chunks
## still carry the placeholder material; material_override replaces it here). --terrain=placeholder keeps the placeholder.
## --wet=0..1 sets g_wetness. The scene's own sun, environment and boundary fog are removed: the capture tool lights it.

const MASTER_PATH: String = "res://scenes/world/terrain_master.tres"


func _ready() -> void:
	var wet: float = 0.0
	var use_master: bool = true
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--wet="):
			wet = raw.substr(6).to_float()
		elif raw == "--terrain=placeholder":
			use_master = false
	RenderingServer.global_shader_parameter_set(&"g_wetness", wet)
	var packed: PackedScene = load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene
	var world: Node3D = packed.instantiate() as Node3D
	for drop: String in ["Sun", "WorldEnvironment", "Boundary"]:
		var node: Node = world.get_node_or_null(drop)
		if node != null:
			world.remove_child(node)
			node.queue_free()
	add_child(world)
	if use_master:
		var material: Material = load(MASTER_PATH) as Material
		_override(world, material)


func _override(node: Node, material: Material) -> void:
	var mesh_instance: MeshInstance3D = node as MeshInstance3D
	if mesh_instance != null:
		mesh_instance.material_override = material
	for child: Node in node.get_children():
		_override(child, material)
