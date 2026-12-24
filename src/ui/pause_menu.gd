class_name PauseMenu
extends CanvasLayer
## Esc / `pause`: Resume, Settings, Quit. Pausing the tree stops the Clock (Clock is pausable).
## Settings go through the Settings autoload and are saved when the page is left (and by it when the window is closed).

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
const FILM_KEYS: Array[StringName] = [&"UI_OFF", &"UI_FILM_FINE", &"UI_FILM_STRONG", &"UI_FILM_CUSTOM"]
const PERCENT_STEP: float = 5.0
const SIZE_STEP: float = 0.1
const FILM_NAME_WIDTH: float = 230.0
const FILM_SLIDER_WIDTH: float = 260.0
const FILM_VALUE_WIDTH: float = 100.0
const DIM_MAIN: float = 0.62                 # how dark the game is behind the menu
const DIM_SETTINGS: float = 0.05             # nearly clear: the settings show their effect on it
const SCREEN_MARGIN: float = 24.0            # kept free above and below the panel, design pixels

var root: Control
var main_page: VBoxContainer
var settings_page: VBoxContainer
var resume_button: Button
var back_button: Button
var yard_button: Button
var valley_button: Button
var fights_button: Button
var film_button: Button
var panel: PanelContainer
var dim: ColorRect
var settings_scroll: ScrollContainer
var settings_list: VBoxContainer
var strength_slider: HSlider
var size_slider: HSlider
var corners_slider: HSlider
var edges_slider: HSlider
var film_tuning: MoodTuning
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
	dim = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, DIM_MAIN)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	panel = PanelContainer.new()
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
	settings_scroll = ScrollContainer.new()
	settings_scroll.follow_focus = true
	settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	settings_page.add_child(settings_scroll)
	settings_list = VBoxContainer.new()
	settings_list.add_theme_constant_override(&"separation", 12)
	settings_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_scroll.add_child(settings_list)
	_slider(&"UI_SENSITIVITY", SENS_MIN, SENS_MAX, 0.05, Settings.mouse_sensitivity, _on_sensitivity)
	_toggle(&"UI_INVERT_Y", Settings.invert_y, _on_invert)
	_slider(&"UI_FOV", FOV_MIN, FOV_MAX, 1.0, Settings.fov, _on_fov)
	_slider(&"UI_VOLUME", 0.0, 1.0, 0.05, Settings.master_volume, _on_volume)
	_toggle(&"UI_REDUCED_GORE", Settings.reduced_gore, _on_reduced_gore)
	_film_group()
	back_button = _button(settings_page, &"UI_BACK", _show_main)
	_chain_focus()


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
	dim.color.a = DIM_MAIN
	resume_button.grab_focus()


func _show_settings() -> void:
	main_page.visible = false
	settings_page.visible = true
	dim.color.a = DIM_SETTINGS
	_refresh_film()
	_fit_settings()
	settings_scroll.scroll_vertical = 0
	back_button.grab_focus()


## The list is as tall as its rows, or as the screen lets it be: then it scrolls, and Back stays in view.
func _fit_settings() -> void:
	settings_scroll.custom_minimum_size.y = 0.0
	var room: float = get_viewport().get_visible_rect().size.y - panel.get_combined_minimum_size().y - 2.0 * SCREEN_MARGIN
	settings_scroll.custom_minimum_size.y = clampf(settings_list.get_combined_minimum_size().y, 0.0, maxf(room, 0.0))


## Up and down walk the page in its order, also to rows scrolled out of view.
func _chain_focus() -> void:
	var order: Array[Control] = []
	for n: Node in settings_page.find_children("*", "Control", true, false):
		if (n is Button or n is HSlider) and (n as Control).focus_mode == Control.FOCUS_ALL:
			order.append(n as Control)
	for i: int in range(order.size()):
		var here: Control = order[i]
		var up: NodePath = here.get_path_to(order[posmod(i - 1, order.size())])
		var down: NodePath = here.get_path_to(order[(i + 1) % order.size()])
		here.focus_neighbor_top = up
		here.focus_previous = up
		here.focus_neighbor_bottom = down
		here.focus_next = down


func _film_group() -> void:
	film_tuning = load(MoodTuning.PATH) as MoodTuning
	var heading: Label = Label.new()
	heading.text = tr(&"UI_FILM_HEADING")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_list.add_child(heading)
	film_button = _button(settings_list, &"UI_FILM_GRAIN", _on_film_grain)
	strength_slider = _film_slider(&"UI_FILM_STRENGTH", 0.0, Settings.FILM_STRENGTH_MAX * 100.0, PERCENT_STEP, _on_strength)
	size_slider = _film_slider(&"UI_FILM_SIZE", Settings.FILM_SIZE_MIN, Settings.FILM_SIZE_MAX, SIZE_STEP, _on_size)
	corners_slider = _film_slider(&"UI_FILM_CORNERS", 0.0, 100.0, PERCENT_STEP, _on_corners)
	edges_slider = _film_slider(&"UI_FILM_EDGES", 0.0, 100.0, PERCENT_STEP, _on_edges)
	_refresh_film()


## One film slider on one row: its name, the bar, and the number it stands at.
func _film_slider(key: StringName, lo: float, hi: float, step: float, on_change: Callable) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	var label: Label = Label.new()
	label.text = tr(key)
	label.custom_minimum_size = Vector2(FILM_NAME_WIDTH, 0.0)
	row.add_child(label)
	var s: HSlider = HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(FILM_SLIDER_WIDTH, 28.0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(on_change)
	row.add_child(s)
	var number: Label = Label.new()
	number.custom_minimum_size = Vector2(FILM_VALUE_WIDTH, 0.0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	settings_list.add_child(row)
	return s


## The preset button and the four sliders show what is drawn now. The sliders are moved without their signals: showing
## a preset must not turn it into Custom.
func _refresh_film() -> void:
	film_button.text = _film_text()
	var v: FilmValues = Settings.film_values(film_tuning)
	var strong: FilmValues = film_tuning.film_preset(Settings.FILM_STRONG)
	var strength: float = v.grain_amp / strong.grain_amp * 100.0
	var corners: float = v.corner / strong.corner * 100.0
	var edges: float = v.soft_px / strong.soft_px * 100.0
	_show_value(strength_slider, strength, "%d%%" % roundi(strength))
	_show_value(size_slider, v.grain_px, "%.1f px" % v.grain_px)
	_show_value(corners_slider, corners, "%d%%" % roundi(corners))
	_show_value(edges_slider, edges, "%d%%" % roundi(edges))


## The bar stands at the nearest step; the number beside it is the exact one.
func _show_value(s: HSlider, value: float, text: String) -> void:
	s.set_value_no_signal(value)
	var number: Label = s.get_parent().get_child(s.get_index() + 1) as Label
	number.text = text


func _on_strength(v: float) -> void:
	Settings.film_customise(film_tuning)
	Settings.film_strength = v / 100.0
	_refresh_film()


func _on_size(v: float) -> void:
	Settings.film_customise(film_tuning)
	Settings.film_size_px = v
	_refresh_film()


func _on_corners(v: float) -> void:
	Settings.film_customise(film_tuning)
	Settings.film_corners = v / 100.0
	_refresh_film()


func _on_edges(v: float) -> void:
	Settings.film_customise(film_tuning)
	Settings.film_edges = v / 100.0
	_refresh_film()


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
	settings_list.add_child(row)


func _toggle(key: StringName, value: bool, on_change: Callable) -> void:
	var c: Button = Button.new()
	c.toggle_mode = true
	c.button_pressed = value
	c.text = _toggle_text(key, value)
	c.toggled.connect(func(on: bool) -> void:
		c.text = _toggle_text(key, on)
		on_change.call(on))
	settings_list.add_child(c)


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


func _on_reduced_gore(v: bool) -> void:
	Settings.reduced_gore = v


## Off, Fine, Strong, round again (MOOD-4). From Custom the round starts again at Off.
func _on_film_grain() -> void:
	var at: int = Settings.film_grain
	Settings.film_grain = 0 if at == Settings.FILM_CUSTOM else (at + 1) % Settings.FILM_CUSTOM
	_refresh_film()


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
