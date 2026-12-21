class_name PatchWeaponGrips
extends Node
## P3-U: rewrites WeaponDef.grip of every weapon from BuildCombatContent.GRIPS, in the .tres files as they are (the moves and the ranged content are not rebuilt).
## Run: python tools/gd.py tool res://tools/player/patch_weapon_grips.tscn

func _ready() -> void:
	for key: String in BuildCombatContent.GRIPS:
		var path: String = BuildCombatContent.WEAPONS_DIR + "wpn_%s.tres" % key
		var w: WeaponDef = load(path) as WeaponDef
		w.grip = PackedFloat32Array(BuildCombatContent.GRIPS[key] as Array)
		var err: Error = ResourceSaver.save(w, path)
		print("[PATCH] grip %s -> %s %s" % [key, error_string(err), str(w.grip)])
	get_tree().quit(0)
