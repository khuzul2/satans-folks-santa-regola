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
	CarryUi.label(box, tr(&"UI_BREW_TITLE"), TITLE).theme_type_variation = UiTheme.TITLE_VARIATION
	box.add_child(HSeparator.new())
	if recipes.is_empty():
		CarryUi.label(box, tr(&"UI_BREW_NONE"))
	var buttons: Array[Button] = []
	for def: RecipeDef in recipes:
		var lack: Dictionary[StringName, int] = BrewPantry.lacking(def)
		var b: Button = CarryUi.button(box, _choose.bind(def))
		b.text = row_text(def, lack)
		CarryUi.picture(b, def.output_id)
		var full: bool = not Craft.fits(def)
		if full:
			b.text += "\n" + tr(&"UI_BREW_FULL")
		b.disabled = not lack.is_empty() or full
		if b.disabled:
			b.focus_mode = Control.FOCUS_NONE
		else:
			buttons.append(b)
		rows[def.id] = b
	close_button = CarryUi.button(box, close, CarryUi.SMALL)
	close_button.text = tr(&"UI_CLOSE")
	CarryUi.chain(buttons, close_button)
	CarryUi.rescale(root)
	_open = true
	_previous_mouse_mode = Input.mouse_mode
	if not BackgroundMode.active():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(buttons[0] if not buttons.is_empty() else close_button).grab_focus()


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
	if CarryUi.pad(event, self):
		close()
	elif event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		close()
