class_name BrewList
extends CanvasLayer
## The formulas known, at the bench (studio/craft/plan.md): a small page at the right side in the chest's woodcut style, what
## goes into each and what is lacking. The world goes on. A row that lacks nothing starts the brew; the use key (StateBrew),
## the pause key, the pad's B and a blow close it.

signal chosen(recipe: RecipeDef)
signal closed()

const WIDTH: float = 520.0
const MARGIN: float = 40.0
const TITLE: int = 40

var rows: Dictionary[StringName, Button] = {}
var close_button: Button
var pad: bool = false                  # the last thing pressed here was on a pad
var scroll: ScrollContainer
var _panel: PanelContainer
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _open: bool = false


func _ready() -> void:
	layer = CharacterMenu.LAYER_PANEL


func is_open() -> bool:
	return _open


func open(recipes: Array[RecipeDef]) -> void:
	var root: Control = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -MARGIN
	panel.offset_right = -MARGIN
	panel.custom_minimum_size = Vector2(minf(WIDTH * clampf(UiTheme.user_scale, 1.0, 1.5), root.get_viewport_rect().size.x * 0.45), 0.0)
	root.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	panel.add_child(box)
	_panel = panel
	CarryUi.label(box, tr(&"UI_BREW_TITLE"), TITLE).theme_type_variation = UiTheme.TITLE_VARIATION
	box.add_child(HSeparator.new())
	# the rows scroll where they do not all fit; the title and Close are always in view
	var column: VBoxContainer = CarryUi.column(box)
	column.add_theme_constant_override(&"separation", 8)
	scroll = column.get_parent() as ScrollContainer
	if recipes.is_empty():
		CarryUi.label(column, tr(&"UI_BREW_NONE"))
	var buttons: Array[Button] = []
	for def: RecipeDef in recipes:
		var lack: Dictionary[StringName, int] = BrewPantry.lacking(def)
		var b: Button = CarryUi.button(column, _choose.bind(def))
		b.text = row_text(def, lack)
		CarryUi.picture(b, def.output_id)
		var full: bool = not Craft.fits(def)
		if full:
			b.text += "\n" + tr(&"UI_BREW_FULL")
		b.disabled = not lack.is_empty() or full
		buttons.append(b)                   # what cannot be chosen is still stepped over, so that the page follows to it
		rows[def.id] = b
	close_button = CarryUi.button(box, close, CarryUi.SMALL)
	close_button.text = tr(&"UI_CLOSE")
	CarryUi.chain(buttons, close_button)
	CarryUi.rescale(root)
	_open = true
	_previous_mouse_mode = Input.mouse_mode
	if not BackgroundMode.active():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var first: Button = close_button
	for b: Button in buttons:
		if not b.disabled:
			first = b
			break
	first.grab_focus()
	_size_rows()
	_show_focus.call_deferred(first)


## The rows take the height they ask for, and no more than the screen leaves them beside the title and Close.
func _size_rows() -> void:
	if not _open or not is_instance_valid(scroll):
		return
	var column: Control = scroll.get_child(0) as Control
	var chrome: float = _panel.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	var room: float = (_panel.get_parent() as Control).size.y - MARGIN * 2.0 - chrome
	var want: float = floorf(clampf(column.get_combined_minimum_size().y, 0.0, maxf(room, 0.0)))
	if not is_equal_approx(scroll.custom_minimum_size.y, want):
		scroll.custom_minimum_size.y = want


func _show_focus(b: Button) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if _open and is_instance_valid(b) and scroll.is_ancestor_of(b):
		scroll.ensure_control_visible(b)


func _process(_delta: float) -> void:
	_size_rows()


## The name, what goes in, and what of it is not carried.
static func row_text(def: RecipeDef, lack: Dictionary[StringName, int]) -> String:
	var parts: PackedStringArray = []
	for id: StringName in def.inputs:
		parts.append("%s %d" % [BrewPantry.thing_name(id), def.inputs[id]])
	var text: String = "%s\n%s" % [TranslationServer.translate(def.name_key), ", ".join(parts)]
	if lack.is_empty():
		return text
	var short: PackedStringArray = []
	for id: StringName in lack:
		short.append("%s %d" % [BrewPantry.thing_name(id), lack[id]])
	return text + "\n" + String(TranslationServer.translate(&"UI_BREW_LACKING")) % ", ".join(short)


func _choose(def: RecipeDef) -> void:
	if _open and BrewPantry.lacking(def).is_empty() and Craft.fits(def):
		_shut()
		chosen.emit(def)


func close() -> void:
	if _open:
		_shut()
		closed.emit()


## Away without a word (a blow, the state left).
func drop() -> void:
	if _open:
		_shut()


func _shut() -> void:
	_open = false
	visible = false
	if not BackgroundMode.active():
		Input.mouse_mode = _previous_mouse_mode


## Read in _input while open, so that Esc never reaches the pause menu.
func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if CarryUi.pad(event, self):
		close()
	elif event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		close()
