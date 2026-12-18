class_name ProbeSolids
extends Node
## Lists the dressing colliders within 14 m of a point (PM1-L2 debugging).
## Run: python tools/gd.py tool res://tools/world/probe_solids.tscn

func _ready() -> void:
	var packed: PackedScene = load("res://scenes/world/slice_world_static.tscn") as PackedScene
	var world: Node = packed.instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	var centre: Vector3 = Vector3(21.0, 2.0, 86.0)
	_walk(world, centre)
	get_tree().quit(0)


func _walk(node: Node, centre: Vector3) -> void:
	var cs: CollisionShape3D = node as CollisionShape3D
	if cs != null:
		var d: float = Vector2(cs.global_position.x - centre.x, cs.global_position.z - centre.z).length()
		var parent: Node = cs.get_parent()
		if d < 14.0 and parent != null:
			print("[PROBE] %s/%s %s pos=%s" % [String(parent.get_parent().name), String(parent.name), cs.shape.get_class(), str(cs.global_position)])
	for c: Node in node.get_children():
		_walk(c, centre)
