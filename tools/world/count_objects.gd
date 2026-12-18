class_name CountObjects
extends Node
## Counts the render objects of the static slice world (draw-call and instance-uniform budget, PM1-L2).
## Run: python tools/gd.py tool res://tools/world/count_objects.tscn

func _ready() -> void:
	var packed: PackedScene = load("res://scenes/world/slice_world_static.tscn") as PackedScene
	var world: Node = packed.instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	var counts: Dictionary = {}
	_count(world, counts)
	var total: int = 0
	for k: String in counts.keys():
		var n: int = counts[k]
		total += n
		print("[COUNT] %s %d" % [k, n])
	print("[COUNT] total geometry instances %d" % total)
	get_tree().quit(0)


func _count(node: Node, counts: Dictionary) -> void:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		var key: String = gi.get_class()
		var top: Node = node
		while top.get_parent() != null and top.get_parent().get_parent() != null and top.get_parent().get_parent().get_parent() != null:
			top = top.get_parent()
		var root_name: String = String(top.name)
		if root_name.begins_with("c_") or root_name.begins_with("Chunk"):
			root_name = "chunks"
		key = "%s %s" % [root_name, key]
		var prev: int = 0
		if counts.has(key):
			prev = counts[key]
		counts[key] = prev + 1
	for c: Node in node.get_children():
		_count(c, counts)
