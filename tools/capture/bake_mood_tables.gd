extends Node
## Bakes content/light/mood_tables.res from content/light/mood_tuning.tres:
##   python tools/gd.py tool tools/capture/bake_mood_tables.tscn


func _ready() -> void:
	var t: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	var started: int = Time.get_ticks_msec()
	var baked: MoodTables = MoodTables.bake(t)
	var err: Error = ResourceSaver.save(baked, MoodTables.PATH)
	var fine_bytes: int = 0
	for step: PackedByteArray in baked.fine_packed:
		fine_bytes += step.size()
	print("[BAKE] tables=%d size=%d packed_bytes=%d fine_size=%d fine_packed_bytes=%d ms=%d err=%d" % [baked.count, baked.size,
			baked.packed.size() + baked.inside_packed.size(), baked.fine_size, fine_bytes, Time.get_ticks_msec() - started, err])
	get_tree().quit(0 if err == OK else 1)
