extends Node
## Loads every .gd under src/ tools/ tests/ scenes/ and reports scripts that do not compile.
## Run via `python tools/gd.py check`. Prints `[PARSE] fail <path>` per bad script and `[PARSE] done`.

const ROOTS: Array[String] = ["res://src", "res://tools", "res://tests", "res://scenes"]


func _ready() -> void:
	_run.call_deferred()


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for f: String in dir.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), out)


func _run() -> void:
	var files: Array[String] = []
	for r: String in ROOTS:
		_collect(r, files)
	files.sort()
	var bad: int = 0
	for path: String in files:
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			bad += 1
			print("[PARSE] fail %s" % path)
	print("[PARSE] done total=%d failed=%d" % [files.size(), bad])
	get_tree().quit(1 if bad > 0 else 0)
