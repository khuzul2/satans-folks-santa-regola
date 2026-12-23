class_name PauseMenu
extends CanvasLayer
## Esc / `pause`: Resume, Settings, Quit. Pausing the tree stops the Clock (Clock is pausable).
## Settings go through the Settings autoload and are saved when the page is left.

signal opened
signal closed
signal yard_requested
signal valley_requested
signal fights_requested

const LAYER_MENU: int = 120
const SENS_MIN: float = 0.25
const SENS_MAX: float = 3.0
const FOV_MIN: float = 60.0
const FOV_MAX: float = 100.0
const FILM_KEYS: Array[StringName] = [&"UI_OFF", &"UI_FILM_FINE", &"UI_FILM_STRONG"]

var root: Control
var main_page: VBoxContainer
var settings_page: VBoxContainer
var resume_button: Button
var back_button: Button
var yard_button: Button
var valley_button: Button
var fights_button: Button
var film_button: Button
## True while the game swaps between the valley and the yard: the menu stays shut.
var blocked: bool = false
var _open: bool = false
var previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = LAYER_MENU
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 18)
	panel.add_child(box)
	var title: Label = Label.new()
	title.text = tr(&"UI_PAUSED")
	title.theme_type_variation = UiTheme.TITLE_VARIATION
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	main_page = VBoxContainer.new()
	main_page.add_theme_constant_override(&"separation", 12)
	box.add_child(main_page)
	resume_button = _button(main_page, &"UI_RESUME", close)
	fights_button = _button(main_page, &"UI_CHOOSE_FIGHT", _request.bind(fights_requested))
	yard_button = _button(main_page, &"UI_YARD", _request.bind(yard_requested))
	valley_button = _button(main_page, &"UI_YARD_BACK", _request.bind(valley_requested))
	set_in_yard(false)
	_button(main_page, &"UI_SETTINGS", _show_settings)
	_button(main_page, &"UI_QUIT", _quit)
	settings_page = VBoxContainer.new()
	settings_page.add_theme_constant_override(&"separation", 12)
	settings_page.visible = false
	box.add_child(settings_page)
	_slider(&"UI_SENSITIVITY", SENS_MIN, SENS_MAX, 0.05, Settings.mouse_sensitivity, _on_sensitivity)
	_toggle(&"UI_INVERT_Y", Settings.invert_y, _on_invert)
	_slider(&"UI_FOV", FOV_MIN, FOV_MAX, 1.0, Settings.fov, _on_fov)
	_slider(&"UI_VOLUME", 0.0, 1.0, 0.05, Settings.master_volume, _on_volume)
	film_button = _button(settings_page, &"UI_FILM_GRAIN", _on_film_grain)
	film_button.text = _film_text()
	back_button = _button(settings_page, &"UI_BACK", _show_main)


func is_open() -> bool:
	return _open


## The valley shows "The combat yard"; the yard shows "Choose a fight" and "Back to the valley".
func set_in_yard(in_yard: bool) -> void:
	yard_button.visible = not in_yard
	fights_button.visible = in_yard
	valley_button.visible = in_yard


## Closes the menu, then tells the game what was asked for.
func _request(sig: Signal) -> void:
	close()
	sig.emit()


func open() -> void:
	if _open or blocked:
		return
	_open = true
	root.visible = true
	_show_main()
	get_tree().paused = true
	previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	root.visible = false
	Settings.save_settings()
	get_tree().paused = false
	Input.mouse_mode = previous_mouse_mode
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(InputActions.PAUSE):
		return
	get_viewport().set_input_as_handled()
	if not _open:
		open()
	elif settings_page.visible:
		_show_main()
	else:
		close()


func _show_main() -> void:
	if settings_page.visible:
		Settings.save_settings()
	settings_page.visible = false
	main_page.visible = true
	resume_button.grab_focus()


func _show_settings() -> void:
	main_page.visible = false
	settings_page.visible = true
	back_button.grab_focus()


func _quit() -> void:
	Settings.save_settings()
	get_tree().quit()


func _button(parent: Control, key: StringName, action: Callable) -> Button:
	var b: Button = Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(420.0, 0.0)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _slider(key: StringName, lo: float, hi: float, step: float, value: float, on_change: Callable) -> void:
	var row: VBoxContainer = VBoxContainer.new()
	var label: Label = Label.new()
	label.text = tr(key)
	row.add_child(label)
	var s: HSlider = HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(420.0, 28.0)
	s.value_changed.connect(on_change)
	row.add_child(s)
	settings_page.add_child(row)


func _toggle(key: StringName, value: bool, on_change: Callable) -> void:
	var c: Button = Button.new()
	c.toggle_mode = true
	c.button_pressed = value
	c.text = _toggle_text(key, value)
	c.toggled.connect(func(on: bool) -> void:
		c.text = _toggle_text(key, on)
		on_change.call(on))
	settings_page.add_child(c)


func _toggle_text(key: StringName, on: bool) -> String:
	return "%s:  %s" % [tr(key), tr(&"UI_ON") if on else tr(&"UI_OFF")]


func _on_sensitivity(v: float) -> void:
	Settings.mouse_sensitivity = v


func _on_invert(v: bool) -> void:
	Settings.invert_y = v


func _on_fov(v: float) -> void:
	Settings.fov = v
	apply_fov(get_tree())


func _on_volume(v: float) -> void:
	Settings.master_volume = v
	apply_volume()


## Off, Fine, Strong, round again (MOOD-4).
func _on_film_grain() -> void:
	Settings.film_grain = (Settings.film_grain + 1) % FILM_KEYS.size()
	film_button.text = _film_text()


func _film_text() -> String:
	return "%s:  %s" % [tr(&"UI_FILM_GRAIN"), tr(FILM_KEYS[clampi(Settings.film_grain, 0, FILM_KEYS.size() - 1)])]


## Settings to the running game (also called once at start).
static func apply_fov(tree: SceneTree) -> void:
	var p: Player = tree.get_first_node_in_group(GroupNames.PLAYER) as Player
	if p != null and p.camera != null:
		p.camera.fov = Settings.fov


static func apply_volume() -> void:
	var idx: int = AudioServer.get_bus_index(&"Master")
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(Settings.master_volume, 0.0001)))
