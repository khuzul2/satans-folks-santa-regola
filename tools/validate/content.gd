extends Node
## Content validator scene (architecture.md 10). `python tools/gd.py check` runs it on the real tree.
## Prints `[CONTENT] fail <rule> <detail>` per problem and `[CONTENT] done errors=N`; quits with 1 on errors.
## User arg `--fixtures`: runs every case in tests/fixtures/validate/content/ and requires the rule named
## by the folder (`<rule>` or `<rule>__<variant>`) to fire; the folder `ok` must be clean.

const CONTENT_DIR: String = "res://content"
const TEXT_DIR: String = "res://content_src/text"
const DEEDS_FILE: String = "res://tools/validate/required_deeds.json"
const WAIVERS_FILE: String = "res://tools/validate/content_waivers.json"
const FIXTURES: String = "res://tests/fixtures/validate/content"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var code: int = 0
	if "--fixtures" in OS.get_cmdline_user_args():
		code = _run_fixtures()
	else:
		code = _run_real()
	get_tree().quit(code)


func _run_real() -> int:
	var check: ContentCheck = ContentCheck.new()
	check.run(CONTENT_DIR, TEXT_DIR, DEEDS_FILE, WAIVERS_FILE)
	for f: String in check.failures:
		print("[CONTENT] " + f)
	if check.waived_used > 0:
		print("[CONTENT] waived uses=%d (tools/validate/content_waivers.json; each needs its text task)" % check.waived_used)
	print("[CONTENT] done errors=%d defs=%d" % [check.failures.size(), check.defs.size()])
	return 1 if not check.failures.is_empty() else 0


func _run_fixtures() -> int:
	var dir: DirAccess = DirAccess.open(FIXTURES)
	if dir == null:
		print("[CONTENT] fixtures fail no folder %s" % FIXTURES)
		return 1
	var cases: Array[String] = []
	cases.assign(dir.get_directories())
	cases.sort()
	var wrong: int = 0
	for case_name: String in cases:
		var base: String = FIXTURES.path_join(case_name)
		var check: ContentCheck = ContentCheck.new()
		check.run(base.path_join("content"), base.path_join("text"), base.path_join("deeds.json"), base.path_join("waivers.json"))
		var fired: Dictionary[String, bool] = {}
		for f: String in check.failures:
			fired[f.get_slice(" ", 1)] = true
		var want: String = case_name.get_slice("__", 0)
		var good: bool = check.failures.is_empty() if case_name == "ok" else fired.has(want)
		var verdict: String = "clean" if (good and case_name == "ok") else ("caught" if good else "WRONG")
		print("[CONTENT] fixture %s %s rules=%s" % [case_name, verdict, str(fired.keys())])
		for f: String in check.failures:
			print("    [CONTENT] " + f)
		if not good:
			wrong += 1
	print("[CONTENT] fixtures done cases=%d wrong=%d" % [cases.size(), wrong])
	return 1 if wrong > 0 else 0
