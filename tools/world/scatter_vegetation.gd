class_name ScatterVegetation
extends Node
## Editor-time vegetation scatter (M1-11). Reads content_src/world/vegetation.json (+ roads, pois, height field)
## and writes content_src/world/out/vegetation.json: instances per 16 m cell. Deterministic from the seed.
## Run: python tools/gd.py tool res://tools/world/scatter_vegetation.tscn

func _ready() -> void:
	var started: int = Time.get_ticks_msec()
	var field: HeightField = HeightField.load_default()
	var scatter: VegetationScatter = VegetationScatter.create(field) if field != null else null
	if scatter == null:
		print("[SCATTER] FAIL cannot set up")
		get_tree().quit(1)
		return
	var count: int = scatter.scatter()
	var data: Dictionary = scatter.to_dictionary()
	var text: String = JSON.stringify(data)
	var file: FileAccess = FileAccess.open(VegetationScatter.OUT_PATH, FileAccess.WRITE)
	if file == null:
		print("[SCATTER] FAIL cannot write %s" % VegetationScatter.OUT_PATH)
		get_tree().quit(1)
		return
	file.store_string(text)
	file.close()
	var per_species: Dictionary = {}
	for s: int in scatter.out_species:
		var name: String = scatter.species_names[s]
		var prev: int = JsonUtil.get_int(per_species, name)
		per_species[name] = prev + 1
	var cells: Array = data["cells"]
	print("[SCATTER] instances=%d cells=%d bytes=%d time_ms=%d" % [count, cells.size(), text.length(), Time.get_ticks_msec() - started])
	print("[SCATTER] by species ", per_species)
	get_tree().quit(0)
