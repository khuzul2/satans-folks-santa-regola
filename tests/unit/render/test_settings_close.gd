extends TestCase
## VIS-37: closing the window writes the settings changed since the last save. Each settings object here reads and
## writes a file of its own under user://; the player's file is never written.

const TMP: String = "user://test_vis37.cfg"
const OTHER: String = "user://test_vis37_other.cfg"


func before_each() -> void:
	_remove(TMP)
	_remove(OTHER)


func after_each() -> void:
	_remove(TMP)
	_remove(OTHER)


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A settings object of its own, started as the game starts it, with TMP as its settings file.
func _fresh() -> Node:
	var s: Node = (load("res://src/autoload/settings.gd") as GDScript).new()
	s.set("file_path", TMP)
	s.call("load_settings", TMP)
	return s


func _close(s: Node) -> void:
	s.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)


func _number(v: Variant) -> float:
	return JsonUtil.to_float(v)


func _saved_value(section: String, key: String) -> Variant:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(TMP), OK, "the file reads")
	return cfg.get_value(section, key)


func test_a_changed_value_is_written_on_close_and_read_back() -> void:
	var a: Node = _fresh()
	a.set("fov", 88.0)
	a.set("invert_y", true)
	_close(a)
	assert_true(FileAccess.file_exists(TMP), "written")
	var b: Node = _fresh()
	assert_almost(_number(b.get("fov")), 88.0)
	assert_eq(b.get("invert_y"), true)
	a.free()
	b.free()


func test_a_film_slider_is_written_on_close_and_read_back() -> void:
	var a: Node = _fresh()
	a.call("film_customise", load(MoodTuning.PATH) as MoodTuning)
	a.set("film_edges", 0.25)
	_close(a)
	var b: Node = _fresh()
	assert_eq(b.get("film_grain"), Settings.FILM_CUSTOM)
	assert_almost(_number(b.get("film_edges")), 0.25)
	b.set("film_edges", 0.5)                     # only a slider moves, in a file that is already Custom
	_close(b)
	assert_almost(_number(_saved_value("video", "film_edges")), 0.5)
	a.free()
	b.free()


func test_nothing_changed_writes_nothing() -> void:
	var s: Node = _fresh()
	_close(s)
	assert_false(FileAccess.file_exists(TMP), "a new player who changed nothing")
	var was: float = _number(s.get("fov"))
	s.set("fov", 88.0)
	s.set("fov", was)
	_close(s)
	assert_false(FileAccess.file_exists(TMP), "changed and changed back")
	s.free()


func test_after_a_save_or_a_load_close_writes_nothing() -> void:
	var a: Node = _fresh()
	a.set("fov", 88.0)
	var ok: bool = a.call("save_settings", TMP)
	assert_true(ok)
	var b: Node = _fresh()
	_remove(TMP)
	_close(a)
	assert_false(FileAccess.file_exists(TMP), "already saved")
	_close(b)
	assert_false(FileAccess.file_exists(TMP), "as loaded")
	a.free()
	b.free()


func test_a_save_elsewhere_does_not_count_as_saved() -> void:
	var s: Node = _fresh()
	s.set("fov", 88.0)
	s.call("save_settings", OTHER)
	_close(s)
	assert_true(FileAccess.file_exists(TMP), "its own file still needs the change")
	s.free()


func test_every_value_in_the_file_is_saved_on_close_when_changed() -> void:
	var s: Node = _fresh()
	s.call("film_customise", load(MoodTuning.PATH) as MoodTuning)
	var ok: bool = s.call("save_settings", TMP)
	assert_true(ok)
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(TMP), OK, "the file reads")
	var count: int = 0
	for section: String in cfg.get_sections():
		for key: String in cfg.get_section_keys(section):
			count += 1
			var was: Variant = s.get(key)
			if was is bool:
				s.set(key, was == false)
			elif was is int:
				var step: int = -1 if JsonUtil.to_int(was) > 0 else 1      # (0 is the least of all of them)
				s.set(key, JsonUtil.to_int(was) + step)
			else:
				s.set(key, _number(was) + 0.25)
			_remove(TMP)
			_close(s)
			assert_true(FileAccess.file_exists(TMP), "%s/%s" % [section, key])
			s.set(key, was)
			s.call("save_settings", TMP)
	assert_eq(count, 18, "the keys of settings.cfg")
	s.free()


func test_a_throwaway_scene_under_captures_is_a_tool_run() -> void:
	var script: GDScript = load("res://src/autoload/settings.gd") as GDScript
	var got: bool = script.call("started_by_tools", PackedStringArray(["--path", ".", "res://captures/_rv/close.tscn"]),
			PackedStringArray())
	assert_true(got)


## Guarded: without the guard in place the close request would write the player's file, so it is not sent then.
func test_closing_in_a_test_run_leaves_the_players_file_alone() -> void:
	var guarded: bool = Settings.get("tool_run") == true
	assert_true(guarded, "the test runner is a tool run")
	if not guarded:
		return
	assert_eq(Settings.file_path, Settings.PATH, "the game's own object writes the player's file")
	var existed: bool = FileAccess.file_exists(Settings.PATH)
	var before: String = FileAccess.get_file_as_string(Settings.PATH) if existed else ""
	var s: Node = (load("res://src/autoload/settings.gd") as GDScript).new()
	s.set("fov", 61.0)
	_close(s)
	assert_eq(FileAccess.file_exists(Settings.PATH), existed, "not created")
	if existed:
		assert_eq(FileAccess.get_file_as_string(Settings.PATH), before, "nor changed")
	s.free()
