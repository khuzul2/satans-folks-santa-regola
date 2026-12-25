extends TestCase
## The gore choices, Reduced, Normal, High and Extreme (game-design.md 12): the settings file, the pause menu and
## DismemberGuard.
## It comes with the exact cuts (ExactCuts.enabled), so these run with the switch on.
## Files go to their own path and the menu is never closed, so user://settings.cfg is not written.

const TMP: String = "user://test_reduced_gore.cfg"

var _was_setting: bool = false
var _was_gore: bool = false
var _was_enabled: bool = false
var _was_level: int = 0
var _was_guard_level: DismemberGuard.Gore = DismemberGuard.Gore.NORMAL


func before_each() -> void:
	_was_setting = Settings.reduced_gore
	_was_gore = DismemberGuard.reduced_gore
	_was_enabled = ExactCuts.enabled
	_was_level = Settings.gore_level
	_was_guard_level = DismemberGuard.gore_level
	ExactCuts.enabled = true
	Settings.reduced_gore = false
	Settings.gore_level = 0


func after_each() -> void:
	Settings.reduced_gore = _was_setting
	DismemberGuard.reduced_gore = _was_gore
	Settings.gore_level = _was_level
	DismemberGuard.gore_level = _was_guard_level
	ExactCuts.enabled = _was_enabled
	_tree().paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _fresh() -> Node:
	return (load("res://src/autoload/settings.gd") as GDScript).new()


func _gore_button(menu: PauseMenu) -> Button:
	for n: Node in menu.gameplay_page.get_children():
		var b: Button = n as Button
		if b != null and b.text.begins_with(tr(&"UI_GORE")):
			return b
	return null


func _row(key: StringName) -> String:
	return "%s:  %s" % [tr(&"UI_GORE"), tr(key)]


func _menu() -> PauseMenu:
	var menu: PauseMenu = PauseMenu.new()
	_tree().root.add_child(menu)
	menu.open()
	menu._show_settings()
	menu.gameplay_button.pressed.emit()
	return menu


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


func test_the_menu_row_applies_at_once_with_the_menu_open() -> void:
	var menu: PauseMenu = _menu()
	var b: Button = _gore_button(menu)
	assert_not_null(b)
	assert_eq(b, menu.gore_button)
	assert_eq(b.text, _row(&"UI_GORE_NORMAL"))
	var round: Array = [[&"UI_GORE_HIGH", false, DismemberGuard.Gore.HIGH], [&"UI_GORE_EXTREME", false, DismemberGuard.Gore.EXTREME],
			[&"UI_GORE_REDUCED", true, DismemberGuard.Gore.NORMAL], [&"UI_GORE_NORMAL", false, DismemberGuard.Gore.NORMAL]]
	for want: Array in round:
		b.pressed.emit()
		var key: StringName = want[0]
		var reduced: bool = want[1]
		var level: int = want[2]
		assert_true(_tree().paused, "the menu is still open")
		assert_eq(b.text, _row(key))
		assert_eq(Settings.reduced_gore, reduced, "%s" % key)
		assert_eq(Settings.gore_level, level, "%s" % key)
		assert_eq(DismemberGuard.reduced_gore, reduced, "%s" % key)
		assert_eq(int(DismemberGuard.gore_level), level, "%s" % key)
	assert_eq(b.focus_mode, Control.FOCUS_ALL)
	assert_ne(b.focus_neighbor_bottom, NodePath(), "in the focus chain")
	menu.free()


func test_each_level_saves_and_loads_and_sets_the_guard() -> void:
	for level: int in [0, 1, 2]:
		Settings.gore_level = level
		assert_true(Settings.save_settings(TMP))
		Settings.gore_level = (level + 1) % 3
		assert_true(Settings.load_settings(TMP))
		assert_eq(Settings.gore_level, level)
		assert_eq(int(DismemberGuard.gore_level), level, "loading applies it")


func test_a_rubbish_level_is_tolerated() -> void:
	for pair: Array in [["plenty", 0], [true, 0], [NAN, 0], [INF, 0], [-4, 0], [99, 2], [1.2, 1]]:
		var cfg: ConfigFile = ConfigFile.new()
		cfg.set_value("access", "gore_level", pair[0])
		cfg.save(TMP)
		Settings.gore_level = 1
		assert_true(Settings.load_settings(TMP))
		var want: int = pair[1]
		assert_eq(Settings.gore_level, want, "from %s" % [pair[0]])
		assert_eq(int(DismemberGuard.gore_level), want, "from %s" % [pair[0]])


func test_a_tool_run_stays_on_normal_whatever_the_players_file_says() -> void:
	var s: Node = _fresh()
	var tool: bool = s.get("tool_run")
	assert_true(tool)
	var had: Variant = s.get("gore_level")
	s.call("load_settings", Settings.PATH)     # read only: the player's file is never written here
	assert_eq(s.get("gore_level"), had)
	assert_eq(had, 0)
	assert_eq(int(DismemberGuard.gore_level), 0)
	s.free()


func test_a_file_with_reduced_gore_shows_reduced() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("access", "reduced_gore", true)
	cfg.save(TMP)
	assert_true(Settings.load_settings(TMP))
	var menu: PauseMenu = _menu()
	assert_eq(menu.gore_button.text, _row(&"UI_GORE_REDUCED"))
	menu.free()


func test_focus_reaches_every_row_of_the_gameplay_page() -> void:
	for exact: bool in [false, true]:
		ExactCuts.enabled = exact
		var menu: PauseMenu = _menu()
		assert_true(menu.gameplay_page.visible and not menu.settings_page.visible)
		assert_eq(menu.gore_button != null, exact, "the gore row, exact %s" % exact)
		var want: Array[Control] = [menu.sensitivity_slider]
		for n: Node in menu.gameplay_page.get_children():
			if n is Button:
				want.append(n as Control)
		assert_eq(want.size(), 5 if exact else 4, "sensitivity, invert, gore, test doors, Back")
		assert_eq(want.back(), menu.gameplay_back_button)
		var at: Control = menu.sensitivity_slider
		for i: int in range(want.size()):
			assert_eq(at, want[i], "down, exact %s" % exact)
			var next: Control = at.get_node(at.focus_neighbor_bottom) as Control
			assert_eq(next.get_node(next.focus_neighbor_top), at, "and up")
			at = next
		assert_eq(at, menu.sensitivity_slider, "round again")
		menu.free()
		_tree().paused = false


func test_back_and_escape_lead_to_the_settings_page() -> void:
	var menu: PauseMenu = _menu()
	menu.gameplay_back_button.pressed.emit()
	assert_true(menu.settings_page.visible and not menu.gameplay_page.visible)
	menu.gameplay_button.pressed.emit()
	var esc: InputEventAction = InputEventAction.new()
	esc.action = InputActions.PAUSE
	esc.pressed = true
	menu._unhandled_input(esc)
	assert_true(menu.is_open() and menu.settings_page.visible and not menu.gameplay_page.visible)
	menu.free()
