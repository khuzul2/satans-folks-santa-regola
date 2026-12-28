class_name HouseDoors
extends Node
## Writes the village doors' leaves (scenes/world/props/village_door_*.tscn, church_door.tscn) from their forged shells.
## Run: godot --headless --path . res://tools/world/house_doors.tscn

const LEAVES: Dictionary[String, String] = {
	"door_church": "res://scenes/world/props/church_door_leaf.res",
	"door_flat": "res://scenes/world/props/village_door_flat_leaf.res",
	"door_round": "res://scenes/world/props/village_door_round_leaf.res",
}


func _ready() -> void:
	var ok: bool = true
	for id: String in LEAVES:
		var shell: HouseShell = HouseShell.of(id)
		var done: bool = shell != null and ResourceSaver.save(shell.mesh(), LEAVES[id], ResourceSaver.FLAG_COMPRESS) == OK
		print("[BUILD] %s ok=%s" % [id, done])
		ok = ok and done
	get_tree().quit(0 if ok else 1)
