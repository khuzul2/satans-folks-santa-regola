extends Node
## Builds the conversations: content_src/dialogue/*.json -> content/dialogue/dlg_*.tres and content_src/text/dialogue.csv,
## content_src/small_talk.json -> content/dialogue/small_talk.tres and content_src/text/small_talk.csv,
## content_src/voice.json -> content/dialogue/voice.tres and content_src/text/voice.csv,
## content_src/rumours.json -> content/dialogue/rumours.tres and content_src/text/rumours.csv,
## and content_src/regola.json -> content/dialogue/regola.tres and content_src/text/regola.csv.
## Run headless as `res://tools/validate/build_dialogue.tscn`. Prints `[DIALOGUE] done files=N errors=N`; writes nothing when
## anything is refused.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var build: DialogueBuild = DialogueBuild.new()
	if build.build_dir(DialogueBuild.SOURCE_DIR):
		DirAccess.make_dir_recursive_absolute(DialogueBuild.OUT_DIR)
		for f: String in DirAccess.get_files_at(DialogueBuild.OUT_DIR):
			if f.ends_with(".tres") and not build.files.has(f):
				DirAccess.remove_absolute(DialogueBuild.OUT_DIR.path_join(f))
		for f: String in build.files:
			_write(DialogueBuild.OUT_DIR.path_join(f), build.files[f])
		_write(DialogueBuild.CSV_PATH, build.csv)
		_write(DialogueBuild.SMALL_CSV_PATH, build.small_csv)
		_write(DialogueBuild.VOICE_CSV_PATH, build.voice_csv)
		_write(DialogueBuild.RUMOURS_CSV_PATH, build.rumours_csv)
		_write(DialogueBuild.REGOLA_CSV_PATH, build.regola_csv)
	for e: String in build.errors:
		print("[DIALOGUE] fail " + e)
	print("[DIALOGUE] done files=%d errors=%d" % [build.files.size(), build.errors.size()])
	get_tree().quit(0 if build.errors.is_empty() else 1)


func _write(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("[DIALOGUE] fail cannot write %s" % path)
		return
	f.store_string(text)
