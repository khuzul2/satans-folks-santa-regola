extends TestCase
## The Windows build leaves out tests/ and tools/ (export_presets.cfg). A script in src/ that names a class from there runs in the
## editor and in every test, and breaks the build: nothing that depends on it compiles (first thirteenth build, 2026-12-27).

const LEFT_OUT: Array[String] = ["res://tests", "res://tools"]


func test_src_names_no_class_that_the_build_leaves_out() -> void:
	var left_out: Dictionary[String, String] = {}
	for folder: String in LEFT_OUT:
		for path: String in _scripts(folder):
			for line: String in FileAccess.get_file_as_string(path).split("\n"):
				if line.begins_with("class_name "):
					left_out[line.trim_prefix("class_name ").strip_edges().get_slice(" ", 0)] = path
	assert_true(left_out.has("TestCase"), "the search finds the classes of tests/ and tools/")
	var shipped: Array[String] = _scripts("res://src")
	assert_true(shipped.size() > 100, "the search finds the game's scripts")
	var word: RegEx = RegEx.create_from_string("\\b[A-Z][A-Za-z0-9_]*\\b")
	var texts: RegEx = RegEx.create_from_string("\"[^\"]*\"")
	for path: String in shipped:
		var number: int = 0
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			number += 1
			for found: RegExMatch in word.search_all(texts.sub(line, "\"\"", true).get_slice("#", 0)):
				var id: String = found.get_string()
				assert_false(left_out.has(id), "%s:%d uses %s from %s, which the build leaves out" % [path, number, id, left_out.get(id, "")])


func _scripts(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			found.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		found.append_array(_scripts(folder.path_join(sub)))
	return found
