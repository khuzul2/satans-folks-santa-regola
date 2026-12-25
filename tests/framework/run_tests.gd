extends Node
## Test runner. Run via `python tools/gd.py test <unit|integration|sim|all> [--filter X]`.
## User args: --suite=unit|integration|sim|all  --filter=substring (matches file path or method name).
## Worker args (set by gd.py when it splits a suite over several Godot processes):
##   --files=res://a.gd,res://b.gd::test_x  run exactly these files (or one method, `file::method`) instead of discovering them
##   --files=@<path>                the same, with the list read from a text file (commas or line ends between entries);
##                                  gd.py uses this, because a long list does not fit on a Windows command line
##   --lint                         with --files: also walk the suite tree, report the naming failures and, after the
##                                  tests, list every test method found (`[TEST] have`), which gd.py checks all ran

const SUITES: Dictionary = {
	"unit": ["res://tests/unit"],
	"integration": ["res://tests/integration"],
	"sim": ["res://tests/sim"],
	"all": ["res://tests/unit", "res://tests/integration"],
}

var _total: int = 0
var _failed: int = 0


func _ready() -> void:
	_run.call_deferred()


func _arg(key: String, default_value: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return default_value


func _discover(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	var subdirs: Array[String] = []
	for sub: String in dir.get_directories():
		if sub == "helpers" or sub == "fixtures":
			continue                                  # support code, never test files
		subdirs.append(sub)
	subdirs.sort()
	var files: Array[String] = []
	for f: String in dir.get_files():
		if f.ends_with(".gd"):
			if f.begins_with("test_"):
				files.append(f)
			else:
				_record_fail("[TEST] fail %s::<name> .gd file in a test tree without the test_ prefix (it would never run); rename it or move it to helpers/ or fixtures/" % dir_path.path_join(f))
	files.sort()
	for f: String in files:
		out.append(dir_path.path_join(f))
	for sub: String in subdirs:
		_discover(dir_path.path_join(sub), out)


func _run() -> void:
	var suite: String = _arg("suite", "all")
	var filter: String = _arg("filter", "")
	var files: Array[String] = []
	var roots: Array = SUITES.get(suite, [])
	var explicit: String = _arg("files", "")
	var lint_only: bool = explicit != "" and "--lint" in OS.get_cmdline_user_args()
	if roots.is_empty():
		_record_fail("[TEST] fail runner::suite unknown suite '%s'" % suite)
	if explicit == "" or lint_only:
		for root: String in roots:
			_discover(root, files)
	var tree: Array[String] = files.duplicate()
	if explicit != "":
		files.clear()
		for f: String in _listed(explicit):
			files.append(f)
	for entry: String in files:
		var cut: int = entry.find("::")
		if cut >= 0:
			await _run_file(entry.substr(0, cut), filter, entry.substr(cut + 2))
		else:
			await _run_file(entry, filter, "")
	if lint_only:
		_list_tests(tree)
	print("[TEST] done total=%d failed=%d" % [_total, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## The entries of a `--files` value: the list itself, or `@<path>` of a file that holds it.
func _listed(value: String) -> PackedStringArray:
	if value.begins_with("@"):
		var path: String = value.substr(1)
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			_record_fail("[TEST] fail runner::files cannot read the list of tests '%s'" % path)
			return PackedStringArray()
		value = file.get_as_text().replace("\r", "").replace("\n", ",")
	return value.split(",", false)


func _list_tests(files: Array[String]) -> void:
	for path: String in files:
		var script: GDScript = load(path) as GDScript
		if script == null:
			continue                                  # the worker that runs it reports the load failure
		for info: Dictionary in script.get_script_method_list():
			var n: String = info["name"]
			if n.begins_with("test_"):
				print("[TEST] have %s::%s" % [path, n])


func _record_fail(line: String) -> void:
	_total += 1
	_failed += 1
	print(line)


func _run_file(path: String, filter: String, only_method: String) -> void:
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		_record_fail("[TEST] fail %s::<load> script failed to load or compile" % path)
		return
	var names: Array[String] = []
	var any_tests: bool = false
	for info: Dictionary in script.get_script_method_list():
		var n: String = info["name"]
		if n.begins_with("test_"):
			any_tests = true
			if only_method != "" and n != only_method:
				continue
			if filter == "" or path.contains(filter) or n.contains(filter):
				names.append(n)
	if not any_tests:
		_record_fail("[TEST] fail %s::<empty> test file has no test_ methods" % path)
		return
	names.sort()
	for method: String in names:
		var obj: Object = script.new()
		var tc: TestCase = obj as TestCase
		if tc == null:
			_record_fail("[TEST] fail %s::%s does not extend TestCase" % [path, method])
			continue
		var t0: int = Time.get_ticks_msec()
		await tc.before_each()
		await tc.call(method)
		await tc.after_each()
		await get_tree().process_frame   # let queue_free'd nodes leave the tree so the next test (any file, any worker) starts clean
		var ms: int = Time.get_ticks_msec() - t0
		_total += 1
		if tc.failures.is_empty():
			print("[TEST] pass %s::%s %d" % [path, method, ms])
		else:
			_failed += 1
			print("[TEST] fail %s::%s %d" % [path, method, ms])
			for m: String in tc.failures:
				print("    " + m)
