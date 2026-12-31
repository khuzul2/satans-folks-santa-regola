extends Node
## Builds the journal: content_src/journal.json -> content/journal/journal.tres and content_src/text/journal.csv.
## Run headless as `res://tools/validate/build_journal.tscn`. Prints `[JOURNAL] done errors=N`; writes nothing when anything
## is refused.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var build: JournalBuild = JournalBuild.new()
	if build.build_committed():
		DirAccess.make_dir_recursive_absolute(JournalBuild.JOURNAL_OUT.get_base_dir())
		_write(JournalBuild.JOURNAL_OUT, build.tres)
		_write(JournalBuild.JOURNAL_CSV_PATH, build.journal_csv)
	for e: String in build.errors:
		print("[JOURNAL] fail " + e)
	print("[JOURNAL] done errors=%d" % build.errors.size())
	get_tree().quit(0 if build.errors.is_empty() else 1)


func _write(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("[JOURNAL] fail cannot write %s" % path)
		return
	f.store_string(text)
