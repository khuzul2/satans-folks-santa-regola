class_name PauseMenu
extends CanvasLayer
## Esc / `pause`: Resume, Settings, Quit. Pausing the tree stops the Clock (Clock is pausable).
## Settings go through the Settings autoload and are saved when the page is left (and by it when the window is closed).

signal opened
signal closed
signal yard_requested
signal valley_requested
signal fights_requested
signal new_valley_requested
signal character_requested

const LAYER_MENU: int = 120
const SENS_MIN: float = 0.25
const SENS_MAX: float = 3.0
const FOV_MIN: float = 60.0
const FOV_MAX: float = 100.0
const GORE_KEYS: Array[StringName] = [&"UI_GORE_NORMAL", &"UI_GORE_HIGH", &"UI_GORE_EXTREME"]
const DIFFICULTY_KEYS: Array[StringName] = [&"UI_DIFFICULTY_EASY", &"UI_DIFFICULTY_MEDIUM", &"UI_DIFFICULTY_HARD"]
const DIFFICULTY_NOTE_KEYS: Array[StringName] = [&"UI_DIFFICULTY_EASY_NOTE", &"UI_DIFFICULTY_MEDIUM_NOTE", &"UI_DIFFICULTY_HARD_NOTE"]
const DIFFICULTY_NOTE_SIZE: int = 16
const GRAPHICS_KEYS: Array[StringName] = [&"UI_GRAPHICS_LOW", &"UI_GRAPHICS_HIGH", &"UI_GRAPHICS_CINEMATIC"]
const GRAPHICS_NOTE_KEYS: Array[StringName] = [&"UI_GRAPHICS_LOW_NOTE", &"UI_GRAPHICS_HIGH_NOTE", &"UI_GRAPHICS_CINEMATIC_NOTE"]
const FILM_KEYS: Array[StringName] = [&"UI_OFF", &"UI_FILM_FINE", &"UI_FILM_STRONG", &"UI_FILM_CUSTOM"]
const WINDOW_KEYS: Array[StringName] = [&"UI_WINDOW_WINDOWED", &"UI_WINDOW_BORDERLESS", &"UI_WINDOW_FULL"]
const PERCENT_STEP: float = 5.0
const SIZE_STEP: float = 0.1
const FILM_NAME_WIDTH: float = 230.0
const FILM_SLIDER_WIDTH: float = 260.0
const FILM_VALUE_WIDTH: float = 100.0
const DIM_MAIN: float = 0.62                 # how dark the game is behind the menu
const DIM_SETTINGS: float = 0.05             # nearly clear: the settings show their effect on it
const SCREEN_MARGIN: float = 24.0            # kept free above and below the panel, design pixels
const PICTURE_STEP: float = 0.05
const VOLUME_STEP: float = 0.05
const SFX_PREVIEW_CUE: StringName = &"cue_block"    # heard once when the effects volume is set
const PREVIEW_SIZE: Vector2 = Vector2(640.0, 360.0)
const PREVIEW_NIGHT: String = "res://assets/ui/preview/night.png"
const PREVIEW_DAY: String = "res://assets/ui/preview/day.png"
const GREY_BANDS: int = 8
const BAND_HEIGHT: float = 90.0

var root: Control
var main_page: VBoxContainer
var settings_page: VBoxContainer
var resume_button: Button
var back_button: Button
var yard_button: Button
var character_button: Button
var valley_button: Button
var fights_button: Button
var new_valley_button: Button
var new_valley_page: VBoxContainer
var new_valley_yes: Button
var new_valley_no: Button
var _new_valley_offered: bool = false      # only a game that saves can keep the valley it leaves
var film_button: Button
var window_button: Button
var graphics_button: Button
var graphics_note: Label
var panel: PanelContainer
var dim: ColorRect
var settings_scroll: ScrollContainer
var settings_list: VBoxContainer
var strength_slider: HSlider
var size_slider: HSlider
var corners_slider: HSlider
var edges_slider: HSlider
var volume_slider: HSlider
var music_slider: HSlider
var sfx_slider: HSlider
var voice_slider: HSlider
var player_voice_button: Button
## Plays the effects preview: a child of the menu, so it sounds while the tree is paused.
var sfx_preview: AudioStreamPlayer
var sfx_previews: int = 0            # times the preview was asked for (tests)
var _sfx_dragging: bool = false
var film_tuning: MoodTuning
var display: DisplayAdjust
var picture_page: VBoxContainer
var picture_button: Button
var picture_back_button: Button
var picture_reset_button: Button
var gameplay_page: VBoxContainer
var gameplay_button: Button
var gameplay_back_button: Button
var difficulty_button: Button
var difficulty_note: Label
var sensitivity_slider: HSlider
var gore_button: Button              # null without the exact cuts
var gamma_slider: HSlider
var contrast_slider: HSlider
var preview_material: ShaderMaterial
var night_preview: TextureRect
var day_preview: TextureRect
var grey_bands: HBoxContainer
## True while the game swaps between the valley and the yard: the menu stays shut.
var blocked: bool = false
## The run has ended: the screen that follows has the only buttons there are.
var run_over: bool = false
var _open: bool = false
var previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = LAYER_MENU
	process_mode = Node.PROCESS_MODE_ALWAYS
	display = DisplayAdjust.new()
	add_child(display)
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
	character_button = _button(main_page, &"UI_CHARACTER", _request.bind(character_requested))
	fights_button = _button(main_page, &"UI_CHOOSE_FIGHT", _request.bind(fights_requested))
	yard_button = _button(main_page, &"UI_YARD", _request.bind(yard_requested))
	valley_button = _button(main_page, &"UI_YARD_BACK", _request.bind(valley_requested))
	new_valley_button = _button(main_page, &"UI_NEW_VALLEY", _ask_new_valley)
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
	window_button = _button(settings_list, &"UI_WINDOW_MODE", _on_window_mode)
	window_button.text = _window_text()
	get_viewport().size_changed.connect(_on_screen_resized)
	graphics_button = _button(settings_list, &"UI_GRAPHICS", _on_graphics)
	graphics_note = Label.new()
	graphics_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	graphics_note.add_theme_font_size_override(&"font_size", DIFFICULTY_NOTE_SIZE)
	settings_list.add_child(graphics_note)
	_refresh_graphics()
	_toggle(settings_list, &"UI_MOTION_BLUR", Settings.motion_blur, _on_motion_blur)
	_slider(settings_list, &"UI_FOV", FOV_MIN, FOV_MAX, 1.0, Settings.fov, _on_fov)
	volume_slider = _slider(settings_list, &"UI_VOLUME", 0.0, 1.0, VOLUME_STEP, Settings.master_volume, _on_volume)
	music_slider = _slider(settings_list, &"UI_VOLUME_MUSIC", 0.0, 1.0, VOLUME_STEP, Settings.music_volume, _on_music_volume)
	sfx_slider = _slider(settings_list, &"UI_VOLUME_SFX", 0.0, 1.0, VOLUME_STEP, Settings.sfx_volume, _on_sfx_volume)
	sfx_slider.drag_started.connect(_on_sfx_drag_started)
	sfx_slider.drag_ended.connect(_on_sfx_drag_ended)
	voice_slider = _slider(settings_list, &"UI_VOLUME_VOICE", 0.0, 1.0, VOLUME_STEP, Settings.voice_volume, _on_voice_volume)
	player_voice_button = _button(settings_list, &"UI_PLAYER_VOICE", _on_player_voice)
	player_voice_button.text = _player_voice_text()
	sfx_preview = AudioStreamPlayer.new()
	add_child(sfx_preview)
	gameplay_button = _button(settings_list, &"UI_GAMEPLAY", _show_gameplay)
	picture_button = _button(settings_list, &"UI_PICTURE", _show_picture)
	_film_group()
	back_button = _button(settings_page, &"UI_BACK", _show_main)
	_chain_focus(settings_page)
	_picture_page(box)
	_new_valley_page(box)
	_gameplay_page(box)


func is_open() -> bool:
	return _open


## The valley shows "The combat yard"; the yard shows "Choose a fight" and "Back to the valley".
func set_in_yard(in_yard: bool) -> void:
	yard_button.visible = not in_yard
	character_button.visible = not in_yard
	fights_button.visible = in_yard
	valley_button.visible = in_yard
	new_valley_button.visible = _new_valley_offered and not in_yard


## Closes the menu, then tells the game what was asked for.
func _request(sig: Signal) -> void:
	close()
	sig.emit()


func open() -> void:
	if _open or blocked or run_over:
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
	picture_page.visible = false
	new_valley_page.visible = false
	gameplay_page.visible = false
	get_tree().paused = false
	Input.mouse_mode = previous_mouse_mode
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(InputActions.PAUSE):
		return
	get_viewport().set_input_as_handled()
	if not _open:
		open()
	elif new_valley_page.visible:
		_show_main()
	elif picture_page.visible:
		_leave_picture()
	elif gameplay_page.visible:
		_leave_gameplay()
	elif settings_page.visible:
		_show_main()
	else:
		close()


func _show_main() -> void:
	if settings_page.visible or picture_page.visible or gameplay_page.visible:
		Settings.save_settings()
	picture_page.visible = false
	gameplay_page.visible = false
	settings_page.visible = false
	new_valley_page.visible = false
	main_page.visible = true
	dim.color.a = DIM_MAIN
	resume_button.grab_focus()


func _show_settings() -> void:
	_sfx_dragging = false
	main_page.visible = false
	settings_page.visible = true
	dim.color.a = DIM_SETTINGS
	_refresh_graphics()
	_refresh_film()
	_fit_settings()
	settings_scroll.scroll_vertical = 0
	back_button.grab_focus()


## Gamma and contrast have a page of their own, so both sliders and everything they show are on screen at once.
func _show_picture() -> void:
	settings_page.visible = false
	picture_page.visible = true
	_refresh_picture()
	gamma_slider.grab_focus()


func _leave_picture() -> void:
	Settings.save_settings()
	picture_page.visible = false
	settings_page.visible = true
	_fit_settings()
	picture_button.grab_focus()


func _show_gameplay() -> void:
	settings_page.visible = false
	gameplay_page.visible = true
	sensitivity_slider.grab_focus()


func _leave_gameplay() -> void:
	Settings.save_settings()
	gameplay_page.visible = false
	settings_page.visible = true
	_fit_settings()
	gameplay_button.grab_focus()


## The list is as tall as its rows, or as the screen lets it be: then it scrolls, and Back stays in view.
func _fit_settings() -> void:
	settings_scroll.custom_minimum_size.y = 0.0
	var room: float = get_viewport().get_visible_rect().size.y - panel.get_combined_minimum_size().y - 2.0 * SCREEN_MARGIN
	settings_scroll.custom_minimum_size.y = clampf(settings_list.get_combined_minimum_size().y, 0.0, maxf(room, 0.0))


## The panel's container keeps the taller size of the larger screen until it is laid out again: Back would be off the screen.
func _on_screen_resized() -> void:
	if settings_page.visible:
		_fit_settings()
		(panel.get_parent() as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Up and down walk the page in its order, also to rows scrolled out of view.
func _chain_focus(page: Control) -> void:
	var order: Array[Control] = []
	for n: Node in page.find_children("*", "Control", true, false):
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


## A night scene, a day scene and black to white in eight steps, all drawn with the curve the game's picture gets.
func _picture_page(parent: Control) -> void:
	picture_page = VBoxContainer.new()
	picture_page.add_theme_constant_override(&"separation", 12)
	picture_page.visible = false
	parent.add_child(picture_page)
	var heading: Label = Label.new()
	heading.text = tr(&"UI_PICTURE")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	picture_page.add_child(heading)
	preview_material = DisplayAdjust.new_material(DisplayAdjust.PREVIEW_SHADER)
	var scenes: HBoxContainer = HBoxContainer.new()
	scenes.add_theme_constant_override(&"separation", 16)
	picture_page.add_child(scenes)
	night_preview = _preview(scenes, &"UI_PICTURE_NIGHT", PREVIEW_NIGHT)
	day_preview = _preview(scenes, &"UI_PICTURE_DAY", PREVIEW_DAY)
	grey_bands = HBoxContainer.new()
	grey_bands.add_theme_constant_override(&"separation", 0)
	picture_page.add_child(grey_bands)
	for i: int in range(GREY_BANDS):
		var band: ColorRect = ColorRect.new()
		var v: float = float(i) / float(GREY_BANDS - 1)
		band.color = Color(v, v, v)
		band.material = preview_material
		band.custom_minimum_size = Vector2(0.0, BAND_HEIGHT)
		band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grey_bands.add_child(band)
	gamma_slider = _value_slider(picture_page, &"UI_GAMMA", Settings.GAMMA_MIN, Settings.GAMMA_MAX, PICTURE_STEP, _on_gamma)
	contrast_slider = _value_slider(picture_page, &"UI_CONTRAST", Settings.CONTRAST_MIN * 100.0,
			Settings.CONTRAST_MAX * 100.0, PICTURE_STEP * 100.0, _on_contrast)
	picture_reset_button = _button(picture_page, &"UI_PICTURE_RESET", _on_picture_reset)
	picture_back_button = _button(picture_page, &"UI_BACK", _leave_picture)
	_refresh_picture()
	_chain_focus(picture_page)


## Mouse, gore and the test switch.
func _gameplay_page(parent: Control) -> void:
	gameplay_page = VBoxContainer.new()
	gameplay_page.add_theme_constant_override(&"separation", 12)
	gameplay_page.visible = false
	parent.add_child(gameplay_page)
	var heading: Label = Label.new()
	heading.text = tr(&"UI_GAMEPLAY")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameplay_page.add_child(heading)
	sensitivity_slider = _slider(gameplay_page, &"UI_SENSITIVITY", SENS_MIN, SENS_MAX, 0.05, Settings.mouse_sensitivity,
			_on_sensitivity)
	_toggle(gameplay_page, &"UI_INVERT_Y", Settings.invert_y, _on_invert)
	difficulty_button = _button(gameplay_page, &"UI_DIFFICULTY", _on_difficulty)
	difficulty_note = Label.new()
	difficulty_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_note.add_theme_font_size_override(&"font_size", DIFFICULTY_NOTE_SIZE)
	gameplay_page.add_child(difficulty_note)
	_refresh_difficulty()
	if ExactCuts.enabled:     # the gore choices come with the exact cuts for now
		gore_button = _button(gameplay_page, &"UI_GORE", _on_gore)
		gore_button.text = _gore_text()
	if not Settings.children_locked():
		_toggle(gameplay_page, &"UI_CHILDREN_HARM", Settings.children_can_be_harmed, _on_children_harm)
	_toggle(gameplay_page, &"UI_SINGLE_PRESS", Settings.temptation_single_press, _on_single_press)
	_toggle(gameplay_page, &"UI_HOLD_TOGGLE", Settings.hold_toggle, _on_hold_toggle)
	_toggle(gameplay_page, &"UI_TEST_DOORS", Settings.test_doors_unlocked, _on_test_doors)
	gameplay_back_button = _button(gameplay_page, &"UI_BACK", _leave_gameplay)
	_chain_focus(gameplay_page)


func _preview(parent: Control, key: StringName, path: String) -> TextureRect:
	var column: VBoxContainer = VBoxContainer.new()
	var label: Label = Label.new()
	label.text = tr(key)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	var picture: TextureRect = TextureRect.new()
	picture.texture = load(path) as Texture2D
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size = PREVIEW_SIZE
	picture.material = preview_material
	column.add_child(picture)
	parent.add_child(column)
	return picture


func _refresh_picture() -> void:
	_show_value(gamma_slider, Settings.gamma, "%.2f" % Settings.gamma)
	_show_value(contrast_slider, Settings.contrast * 100.0, "%d%%" % roundi(Settings.contrast * 100.0))
	DisplayAdjust.write(preview_material)
	display.apply()


func _on_gamma(v: float) -> void:
	Settings.gamma = v
	_refresh_picture()


func _on_contrast(v: float) -> void:
	Settings.contrast = v / 100.0
	_refresh_picture()


func _on_picture_reset() -> void:
	Settings.gamma = 1.0
	Settings.contrast = 1.0
	_refresh_picture()


func _film_group() -> void:
	film_tuning = load(MoodTuning.PATH) as MoodTuning
	var heading: Label = Label.new()
	heading.text = tr(&"UI_FILM_HEADING")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_list.add_child(heading)
	film_button = _button(settings_list, &"UI_FILM_GRAIN", _on_film_grain)
	strength_slider = _value_slider(settings_list, &"UI_FILM_STRENGTH", 0.0, Settings.FILM_STRENGTH_MAX * 100.0, PERCENT_STEP, _on_strength)
	size_slider = _value_slider(settings_list, &"UI_FILM_SIZE", Settings.FILM_SIZE_MIN, Settings.FILM_SIZE_MAX, SIZE_STEP, _on_size)
	corners_slider = _value_slider(settings_list, &"UI_FILM_CORNERS", 0.0, 100.0, PERCENT_STEP, _on_corners)
	edges_slider = _value_slider(settings_list, &"UI_FILM_EDGES", 0.0, 100.0, PERCENT_STEP, _on_edges)
	_refresh_film()


## One slider on one row: its name, the bar, and the number it stands at.
func _value_slider(parent: Control, key: StringName, lo: float, hi: float, step: float, on_change: Callable) -> HSlider:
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
	parent.add_child(row)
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


## GameMain says whether this game saves its valley.
func offer_new_valley(offered: bool) -> void:
	_new_valley_offered = offered
	new_valley_button.visible = offered and not fights_button.visible


## Asked first; the answer that changes nothing has the focus.
func _new_valley_page(parent: Control) -> void:
	new_valley_page = VBoxContainer.new()
	new_valley_page.add_theme_constant_override(&"separation", 12)
	new_valley_page.visible = false
	parent.add_child(new_valley_page)
	var question: Label = Label.new()
	question.text = tr(&"UI_NEW_VALLEY_ASK")
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	new_valley_page.add_child(question)
	new_valley_no = _button(new_valley_page, &"UI_NEW_VALLEY_NO", _show_main)
	new_valley_yes = _button(new_valley_page, &"UI_NEW_VALLEY_YES", _request.bind(new_valley_requested))
	_chain_focus(new_valley_page)


func _ask_new_valley() -> void:
	main_page.visible = false
	new_valley_page.visible = true
	new_valley_no.grab_focus()


func _quit() -> void:
	Settings.save_settings()
	Saves.save_leaving()
	get_tree().quit()


func _button(parent: Control, key: StringName, action: Callable) -> Button:
	var b: Button = Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(420.0, 0.0)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _slider(parent: Control, key: StringName, lo: float, hi: float, step: float, value: float, on_change: Callable) -> HSlider:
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
	parent.add_child(row)
	return s


func _toggle(parent: Control, key: StringName, value: bool, on_change: Callable) -> void:
	var c: Button = Button.new()
	c.toggle_mode = true
	c.button_pressed = value
	c.text = _toggle_text(key, value)
	c.toggled.connect(func(on: bool) -> void:
		c.text = _toggle_text(key, on)
		on_change.call(on))
	parent.add_child(c)


func _toggle_text(key: StringName, on: bool) -> String:
	return "%s:  %s" % [tr(key), tr(&"UI_ON") if on else tr(&"UI_OFF")]


func _on_sensitivity(v: float) -> void:
	Settings.mouse_sensitivity = v


func _on_invert(v: bool) -> void:
	Settings.invert_y = v


func _on_children_harm(v: bool) -> void:
	Settings.children_can_be_harmed = v


func _on_single_press(v: bool) -> void:
	Settings.temptation_single_press = v


func _on_hold_toggle(v: bool) -> void:
	Settings.hold_toggle = v


func _on_test_doors(v: bool) -> void:
	Settings.test_doors_unlocked = v


func _on_fov(v: float) -> void:
	Settings.fov = v
	apply_fov(get_tree())


func _on_volume(v: float) -> void:
	Settings.master_volume = v
	apply_volume()


func _on_music_volume(v: float) -> void:
	Settings.music_volume = v
	apply_volume()


## A key press (or the wheel) is heard at once; a drag only when it is let go.
func _on_sfx_volume(v: float) -> void:
	Settings.sfx_volume = v
	apply_volume()
	if not _sfx_dragging:
		_preview_sfx()


func _on_voice_volume(v: float) -> void:
	Settings.voice_volume = v
	apply_volume()


func _on_player_voice() -> void:
	Settings.player_voice = (Settings.player_voice + 1) % TalkVoice.PLAYER.size()
	player_voice_button.text = _player_voice_text()


func _player_voice_text() -> String:
	return "%s:  %s" % [tr(&"UI_PLAYER_VOICE"), tr(&"UI_PLAYER_VOICE_WOMAN" if Settings.player_voice == 1 else &"UI_PLAYER_VOICE_MAN")]


func _on_sfx_drag_started() -> void:
	_sfx_dragging = true


func _on_sfx_drag_ended(value_changed: bool) -> void:
	_sfx_dragging = false
	if value_changed:
		_preview_sfx()


## One short combat sound, flat, on its own effect bus. The first variant: the preview draws no random numbers.
func _preview_sfx() -> void:
	var cue: AudioCue = Content.get_def(SFX_PREVIEW_CUE) as AudioCue
	if cue == null or cue.streams.is_empty():
		return
	sfx_previews += 1
	sfx_preview.stream = cue.streams[0]
	sfx_preview.bus = cue.bus
	sfx_preview.volume_db = cue.volume_db
	sfx_preview.play()


## Easy, Medium, Hard, round again (game-design.md 8.9).
func _on_difficulty() -> void:
	Settings.difficulty = (Settings.difficulty + 1) % DIFFICULTY_KEYS.size()
	_refresh_difficulty()


func _refresh_difficulty() -> void:
	difficulty_button.text = "%s:  %s" % [tr(&"UI_DIFFICULTY"), tr(DIFFICULTY_KEYS[Settings.difficulty])]
	difficulty_note.text = tr(DIFFICULTY_NOTE_KEYS[Settings.difficulty])


## Normal, High, Extreme, round again.
func _on_gore() -> void:
	Settings.gore_level = (Settings.gore_level + 1) % GORE_KEYS.size()
	gore_button.text = _gore_text()


func _gore_text() -> String:
	return "%s:  %s" % [tr(&"UI_GORE"), tr(GORE_KEYS[Settings.gore_level])]


## Windowed, Windowed full screen, Full screen, round again.
func _on_window_mode() -> void:
	Settings.window_mode = (Settings.window_mode + 1) % WINDOW_KEYS.size()
	apply_window_mode(get_window())
	window_button.text = _window_text()


func _window_text() -> String:
	return "%s:  %s" % [tr(&"UI_WINDOW_MODE"), tr(WINDOW_KEYS[clampi(Settings.window_mode, 0, WINDOW_KEYS.size() - 1)])]


## Low, High, Cinematic, round again. GraphicsQuality hears the setting change and applies it.
func _on_graphics() -> void:
	Settings.graphics_level = (Settings.graphics_level + 1) % GRAPHICS_KEYS.size()
	_refresh_graphics()


func _refresh_graphics() -> void:
	graphics_button.text = "%s:  %s" % [tr(&"UI_GRAPHICS"), tr(GRAPHICS_KEYS[Settings.graphics_level])]
	graphics_note.text = tr(GRAPHICS_NOTE_KEYS[Settings.graphics_level])


func _on_motion_blur(v: bool) -> void:
	Settings.motion_blur = v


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
		p.camera.fov = p.base_fov()


static func window_mode_of(setting: int) -> Window.Mode:
	match setting:
		1:
			return Window.MODE_FULLSCREEN
		2:
			return Window.MODE_EXCLUSIVE_FULLSCREEN
	return Window.MODE_WINDOWED


## Captures, tests and background bots keep the window they were given.
static func may_change_window(headless: bool, tool_run: bool, background: bool) -> bool:
	return not (headless or tool_run or background)


## The project's window, made to fit the screen with its frame and centred there, so the title bar can be reached.
## `before` and `after` are the frame's widths left/top and right/bottom.
static func windowed_rect(usable: Rect2i, wanted: Vector2i, before: Vector2i, after: Vector2i) -> Rect2i:
	var frame: Vector2i = before + after
	var size: Vector2i = wanted.min(usable.size - frame)
	return Rect2i(usable.position + (usable.size - size - frame) / 2 + before, size)


## Settings.window_mode to the window. A mode it already has is left alone (so is a maximized window when Windowed).
static func apply_window_mode(window: Window) -> void:
	if not may_change_window(DisplayServer.get_name() == "headless", Settings.tool_run, BackgroundMode.active()):
		return
	var mode: Window.Mode = window_mode_of(Settings.window_mode)
	if window.mode == mode or (mode == Window.MODE_WINDOWED and window.mode == Window.MODE_MAXIMIZED):
		return
	window.mode = mode
	if mode != Window.MODE_WINDOWED:
		return
	var wanted: Vector2i = Vector2i(JsonUtil.to_int(ProjectSettings.get_setting("display/window/size/window_width_override")),
			JsonUtil.to_int(ProjectSettings.get_setting("display/window/size/window_height_override")))
	var before: Vector2i = window.position - window.get_position_with_decorations()
	var after: Vector2i = window.get_size_with_decorations() - window.size - before
	var rect: Rect2i = windowed_rect(DisplayServer.screen_get_usable_rect(window.current_screen), wanted,
			before.max(Vector2i.ZERO), after.max(Vector2i.ZERO))
	window.size = rect.size
	window.position = rect.position


## Master, then the three buses every other one sends to (default_bus_layout.tres). CombatAudio ducks the buses under
## them, so its offsets and these never write over each other.
static func apply_volume() -> void:
	_set_bus_volume(&"Master", Settings.master_volume)
	_set_bus_volume(&"Music", Settings.music_volume)
	_set_bus_volume(&"Sfx", Settings.sfx_volume)
	_set_bus_volume(&"Voice", Settings.voice_volume)


## At 0 Music, Sfx and Voice are muted as well. Master is never muted or unmuted here: the capture tools mute it themselves.
static func _set_bus_volume(bus_name: StringName, volume: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.0001)))
	if bus_name != &"Master":
		AudioServer.set_bus_mute(idx, volume <= 0.0)
