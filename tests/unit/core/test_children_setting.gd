extends TestCase
## "Children can be harmed" (game-design.md 12.3): off for a new player, saved with the gameplay settings, in the pause
## menu, and lockable by a store version. Files go to their own path: user://settings.cfg is not written.

const TMP: String = "user://test_children.cfg"

var _was: bool = false


func before_each() -> void:
	_was = Settings.children_can_be_harmed
	Settings.children_can_be_harmed = false


func after_each() -> void:
	Settings.children_can_be_harmed = _was
	ProjectSettings.set_setting(Settings.CHILDREN_LOCK, false)
	(Engine.get_main_loop() as SceneTree).paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _menu() -> PauseMenu:
	var menu: PauseMenu = PauseMenu.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(menu)
	menu.open()
	menu._show_settings()
	menu.gameplay_button.pressed.emit()
	return menu


func _row(menu: PauseMenu) -> Button:
	for n: Node in menu.gameplay_page.get_children():
		var b: Button = n as Button
		if b != null and b.text.begins_with(tr(&"UI_CHILDREN_HARM")):
			return b
	return null


func _kid() -> ActorDef:
	var d: ActorDef = ActorDef.new()
	d.age_group = Enums.AgeGroup.CHILD
	return d


func test_a_new_player_and_an_old_file_have_it_off() -> void:
	var s: Node = (load("res://src/autoload/settings.gd") as GDScript).new()
	assert_eq(s.get("children_can_be_harmed"), false)
	s.free()
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("gameplay", "difficulty", 1)
	cfg.save(TMP)
	Settings.children_can_be_harmed = true
	assert_true(Settings.load_settings(TMP))
	assert_false(Settings.children_can_be_harmed)


func test_it_is_saved_and_loaded() -> void:
	for on: bool in [true, false]:
		Settings.children_can_be_harmed = on
		assert_true(Settings.save_settings(TMP))
		Settings.children_can_be_harmed = not on
		assert_true(Settings.load_settings(TMP))
		assert_eq(Settings.children_can_be_harmed, on)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(TMP)
	assert_true(cfg.has_section_key("gameplay", "children_can_be_harmed"))


func test_the_menu_row_switches_at_once() -> void:
	var menu: PauseMenu = _menu()
	var b: Button = _row(menu)
	assert_not_null(b)
	assert_ne(b.text, "UI_CHILDREN_HARM:  UI_OFF", "the text is in the table")
	assert_true(b.text.ends_with(tr(&"UI_OFF")))
	assert_true(Settings.protects(_kid()))
	b.button_pressed = true
	assert_true(Settings.children_can_be_harmed)
	assert_false(Settings.protects(_kid()))
	b.button_pressed = false
	assert_true(Settings.protects(_kid()))
	menu.free()


func test_a_locked_version_has_no_row_and_protects_whatever_the_file_says() -> void:
	ProjectSettings.set_setting(Settings.CHILDREN_LOCK, true)
	Settings.children_can_be_harmed = true
	assert_true(Settings.protects(_kid()))
	var menu: PauseMenu = _menu()
	assert_null(_row(menu))
	menu.free()
