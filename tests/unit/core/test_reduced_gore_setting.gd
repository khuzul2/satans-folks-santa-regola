extends TestCase
## The "Reduced gore" option (game-design.md 12): the settings file, the pause menu and DismemberGuard.
## It comes with the exact cuts (ExactCuts.enabled), so these run with the switch on.
## Files go to their own path and the menu is never closed, so user://settings.cfg is not written.

const TMP: String = "user://test_reduced_gore.cfg"

var _was_setting: bool = false
var _was_gore: bool = false
var _was_enabled: bool = false


func before_each() -> void:
	_was_setting = Settings.reduced_gore
	_was_gore = DismemberGuard.reduced_gore
	_was_enabled = ExactCuts.enabled
	ExactCuts.enabled = true
	Settings.reduced_gore = false


func after_each() -> void:
	Settings.reduced_gore = _was_setting
	DismemberGuard.reduced_gore = _was_gore
	ExactCuts.enabled = _was_enabled
	_tree().paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _fresh() -> Node:
	return (load("res://src/autoload/settings.gd") as GDScript).new()


func _gore_button(menu: PauseMenu) -> Button:
	for n: Node in menu.settings_list.get_children():
		var b: Button = n as Button
		if b != null and b.text.begins_with(tr(&"UI_REDUCED_GORE")):
			return b
	return null


func test_it_is_off_for_a_new_player() -> void:
	var s: Node = _fresh()
	var on: bool = s.get("reduced_gore")
	assert_false(on)
	s.free()


func test_it_saves_and_loads_and_sets_the_guard() -> void:
	Settings.reduced_gore = true
	assert_true(Settings.save_settings(TMP))
	Settings.reduced_gore = false
	assert_false(DismemberGuard.reduced_gore)
	assert_true(Settings.load_settings(TMP))
	assert_true(Settings.reduced_gore)
	assert_true(DismemberGuard.reduced_gore, "loading applies it")


func test_a_tool_run_does_not_take_the_players_choice() -> void:
	assert_true(Settings.tool_run, "tests are a tool run")
	assert_false(Settings.takes_gore_from(Settings.PATH), "the player's own file")
	assert_true(Settings.takes_gore_from(TMP), "a file given by path")


func test_an_old_file_without_the_key_loads_as_off() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("access", "head_bob", Settings.head_bob)
	cfg.save(TMP)
	Settings.reduced_gore = true
	assert_true(Settings.load_settings(TMP))
	assert_false(Settings.reduced_gore)
	assert_false(DismemberGuard.reduced_gore)


func test_the_menu_toggle_applies_at_once_with_the_menu_open() -> void:
	var menu: PauseMenu = PauseMenu.new()
	_tree().root.add_child(menu)
	menu.open()
	menu._show_settings()
	var b: Button = _gore_button(menu)
	assert_not_null(b)
	assert_eq(b.text, "%s:  %s" % [tr(&"UI_REDUCED_GORE"), tr(&"UI_OFF")])
	b.button_pressed = true
	assert_true(_tree().paused, "the menu is still open")
	assert_true(DismemberGuard.reduced_gore)
	assert_eq(b.text, "%s:  %s" % [tr(&"UI_REDUCED_GORE"), tr(&"UI_ON")])
	b.button_pressed = false
	assert_false(DismemberGuard.reduced_gore)
	assert_eq(b.focus_mode, Control.FOCUS_ALL)
	assert_ne(b.focus_neighbor_bottom, NodePath(), "in the focus chain")
	menu.free()
