extends Node
## P3-V: the peak and arc rules of motion_lint for the drawn tracks of ONE swings file, so the artist can check a file before it goes in:
##   python tools/gd.py tool res://tools/validate/track_lint.tscn -- --file=<path to a swings .json>   (no --file: the project's own)
## Prints one `fail <rule> <detail>` line per finding and a count; exit code 1 when anything fails.


func _ready() -> void:
	var path: String = SwingTrack.PATH
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--file="):
			path = arg.trim_prefix("--file=")
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not read is Dictionary:
		print("fail track_file %s does not read as a JSON object" % path.get_file())
		get_tree().quit(1)
		return
	var tracks: Dictionary[String, SwingTrack] = SwingTrack.from_data(read)
	var lint: MotionLint = MotionLint.new(load("res://content/moves/motion_rules.tres") as MotionRules, load(FpRig.FEEL_PATH) as CombatFeel)
	var failed: int = 0
	var bad: Dictionary[String, bool] = {}
	for file: String in DirAccess.get_files_at("res://content/weapons"):
		if not file.ends_with(".tres"):
			continue
		var w: WeaponDef = load("res://content/weapons/" + file) as WeaponDef
		if w == null:
			continue
		for id: StringName in w.move_ids:
			for f: Dictionary in lint.check_tracks(load("res://content/moves/%s.tres" % id) as MoveDef, w, tracks):
				print("fail %s %s" % [f["rule"], f["detail"]])
				failed += 1
				bad[str(f["id"])] = true
	print("track lint: %d tracks, %d with findings, %d findings" % [tracks.size(), bad.size(), failed])
	get_tree().quit(1 if failed > 0 else 0)
