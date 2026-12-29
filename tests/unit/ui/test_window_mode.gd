extends TestCase
## The display mode row (Windowed, Windowed full screen, Full screen), and that no settings row has gone missing.
## Nothing here writes user://settings.cfg: files go to their own path and the menu is never closed.

## Every setting the player can change in the menu, by its row's label key.
const ROWS: Array[StringName] = [&"UI_WINDOW_MODE", &"UI_GRAPHICS", &"UI_MOTION_BLUR", &"UI_FOV", &"UI_VOLUME", &"UI_VOLUME_MUSIC", &"UI_VOLUME_SFX",
		&"UI_GAMMA", &"UI_CONTRAST", &"UI_FILM_GRAIN", &"UI_FILM_STRENGTH", &"UI_FILM_SIZE", &"UI_FILM_CORNERS",
		&"UI_FILM_EDGES", &"UI_SENSITIVITY", &"UI_INVERT_Y", &"UI_GORE", &"UI_TEST_DOORS"]

## A file per process: a test run is split over several, and they share user://.
static var TMP: String = "user://test_window_%d.cfg" % OS.get_process_id()

var _was: int = 0
var _exact: bool = false


func before_each() -> void:
	_was = Settings.window_mode
	_exact = ExactCuts.enabled
	Settings.window_mode = 0


func after_each() -> void:
	Settings.window_mode = _was
	ExactCuts.enabled = _exact
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _menu() -> PauseMenu:
	var menu: PauseMenu = PauseMenu.new()
	_tree().root.add_child(menu)
	return menu


func _fresh() -> Node:
	return (load("res://src/autoload/settings.gd") as GDScript).new()


func _mode_after_load(s: Node) -> int:
	var ok: bool = s.call("load_settings", TMP)
	assert_true(ok)
	var mode: int = s.get("window_mode")
	return mode


func test_the_display_mode_is_saved_and_read_back() -> void:
	var a: Node = _fresh()
	assert_eq(a.get("window_mode"), 0, "windowed for a new player")
	a.set("window_mode", 2)
	var saved: bool = a.call("save_settings", TMP)
	assert_true(saved)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(TMP)
	assert_eq(JsonUtil.to_int(cfg.get_value("video", "window_mode")), 2)
	var b: Node = _fresh()
	assert_eq(_mode_after_load(b), 2)
	a.free()
	b.free()


func test_an_old_file_and_rubbish_values() -> void:
	var s: Node = _fresh()
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("video", "fov", 80.0)
	cfg.save(TMP)
	assert_eq(_mode_after_load(s), 0, "no key")
	for pair: Array in [[9, 2], [-4, 0], [1.2, 1], ["wide", 1], [NAN, 1], [true, 1]]:
		cfg.set_value("video", "window_mode", pair[0])
		cfg.save(TMP)
		assert_eq(_mode_after_load(s), pair[1], str(pair[0]))
	s.free()


func test_the_setting_to_window_mode() -> void:
	assert_eq(PauseMenu.window_mode_of(0), Window.MODE_WINDOWED)
	assert_eq(PauseMenu.window_mode_of(1), Window.MODE_FULLSCREEN)
	assert_eq(PauseMenu.window_mode_of(2), Window.MODE_EXCLUSIVE_FULLSCREEN)
	assert_eq(PauseMenu.window_mode_of(7), Window.MODE_WINDOWED)


func test_tools_and_background_runs_keep_their_window() -> void:
	assert_true(PauseMenu.may_change_window(false, false, false))
	assert_false(PauseMenu.may_change_window(true, false, false), "headless")
	assert_false(PauseMenu.may_change_window(false, true, false), "tool run")
	assert_false(PauseMenu.may_change_window(false, false, true), "background")
	assert_true(Settings.tool_run)
	var window: Window = _tree().root
	var mode: Window.Mode = window.mode
	var size: Vector2i = window.size
	Settings.window_mode = 2
	PauseMenu.apply_window_mode(window)
	assert_eq(window.mode, mode)
	assert_eq(window.size, size)


func test_the_window_comes_back_with_its_title_bar_on_screen() -> void:
	var before: Vector2i = Vector2i(8, 31)
	var after: Vector2i = Vector2i(8, 8)
	var big: Rect2i = PauseMenu.windowed_rect(Rect2i(0, 0, 2560, 1400), Vector2i(1600, 900), before, after)
	assert_eq(big.size, Vector2i(1600, 900), "the normal size")
	var small: Rect2i = Rect2i(100, 40, 1366, 728)
	var fit: Rect2i = PauseMenu.windowed_rect(small, Vector2i(1600, 900), before, after)
	assert_true(fit.position.y - before.y >= small.position.y, "the title bar is not above the screen")
	assert_true(small.encloses(Rect2i(fit.position - before, fit.size + before + after)), "the frame fits")


func test_the_button_goes_round() -> void:
	var menu: PauseMenu = _menu()
	var texts: Array[String] = ["Windowed", "Windowed full screen", "Full screen", "Windowed"]
	assert_eq(menu.window_button.text, "Display:  Windowed")
	for i: int in range(1, texts.size()):
		menu.window_button.pressed.emit()
		assert_eq(Settings.window_mode, i % 3)
		assert_eq(menu.window_button.text, "Display:  %s" % texts[i])
	assert_eq(menu.window_button.get_parent(), menu.settings_list)
	assert_eq(menu.window_button.get_index(), 0, "at the top, above the field of view")
	menu.free()


func test_the_settings_page_is_measured_again_when_the_screen_changes() -> void:
	var menu: PauseMenu = _menu()
	menu._show_settings()
	var height: float = menu.settings_scroll.custom_minimum_size.y
	menu.settings_scroll.custom_minimum_size.y = 1.0
	menu.get_viewport().size_changed.emit()
	assert_almost(menu.settings_scroll.custom_minimum_size.y, height, 1.0)
	menu.free()


func test_every_settings_row_is_in_the_menu() -> void:
	ExactCuts.enabled = true          # the gore row comes with them
	var menu: PauseMenu = _menu()
	var texts: Array[String] = []
	for page: Control in [menu.settings_page, menu.picture_page, menu.gameplay_page]:
		for n: Node in page.find_children("*", "Control", true, false):
			if n is Button:
				texts.append((n as Button).text)
			elif n is Label:
				texts.append((n as Label).text)
	for key: StringName in ROWS:
		var row: String = tr(key)
		assert_ne(row, String(key), "%s has a text" % key)
		assert_true(texts.any(func(t: String) -> bool: return t == row or t.begins_with(row + ":")), "no row %s" % key)
	menu.free()
