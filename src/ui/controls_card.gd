class_name ControlsCard
extends CanvasLayer
## The yard's controls card (M2-P): a quiet ink plate on the left listing the combat keys, read from the InputMap so a rebound
## key shows its new name. Toggled with C (action `yard_controls`); it never pauses and never takes the mouse.

const LAYER_CARD: int = 9
const RULE_COLOR: Color = Color(0.42, 0.37, 0.29, 1.0)
const KEY_COLOR: Color = Color(0.93, 0.89, 0.78, 1.0)
const TEXT_COLOR: Color = Color(0.7, 0.65, 0.55, 1.0)
const ROW_FONT_SIZE: int = 26   # AD §12: body text at least 24 px at 1080p, with margin
const TITLE_FONT_SIZE: int = 44
const MARGIN_PX: float = 36.0
## Rows: the text key, the actions whose keys are shown (all of them, joined), and extra literal keys that have no action.
const ROWS: Array[Dictionary] = [
	{"label": &"CTRL_STRIKE", "actions": [InputActions.ATTACK], "tail": ""},
	{"label": &"CTRL_HEAVY", "actions": [InputActions.ATTACK], "tail": ""},
	{"label": &"CTRL_BLOCK", "actions": [InputActions.BLOCK], "tail": ""},
	{"label": &"CTRL_SHOVE", "actions": [InputActions.SHOVE], "tail": ""},
	{"label": &"CTRL_DODGE", "actions": [InputActions.DODGE], "tail": ""},
	{"label": &"CTRL_WEAPONS", "actions": [InputActions.QUICK_1, InputActions.QUICK_2, InputActions.QUICK_3, InputActions.QUICK_4], "tail": "5 6 7 8"},
	{"label": &"CTRL_WHEEL", "actions": [InputActions.QUICK_NEXT, InputActions.QUICK_PREV], "tail": ""},
	{"label": &"CTRL_OFFHAND", "actions": [OffHand.ACTION_CYCLE], "tail": ""},
	{"label": &"CTRL_DROP_LIGHT", "actions": [InputActions.DROP_LIGHT], "tail": ""},
	{"label": &"CTRL_BANDAGE", "actions": [InputActions.BANDAGE], "tail": ""},
	{"label": &"CTRL_CEDE", "actions": [InputActions.CEDE], "tail": ""},
	{"label": &"CTRL_EXECUTE", "actions": [PlayerExecution.ACTION], "tail": ""},
	{"label": &"CTRL_JOURNAL", "actions": [InputActions.JOURNAL], "tail": ""},
	{"label": &"CTRL_MAP", "actions": [InputActions.MAP], "tail": ""},
	{"label": &"CTRL_FIGHTS", "actions": [FightPanel.ACTION_FIGHTS], "tail": ""},
	{"label": &"CTRL_TOGGLE", "actions": [FightPanel.ACTION_CONTROLS], "tail": ""},
]

var root: Control
var rows: Array[Label] = []
var _shown: bool = false


func _ready() -> void:
	FightPanel.ensure_actions()
	layer = LAYER_CARD
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	UiTheme.fill(root)
	root.visible = false
	add_child(root)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override(&"margin_left", int(MARGIN_PX))
	margin.add_theme_constant_override(&"margin_top", int(MARGIN_PX))
	root.add_child(margin)
	var plate: PanelContainer = PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	plate.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin.add_child(plate)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 4)
	plate.add_child(box)
	var head: Label = Label.new()
	head.text = tr(&"UI_CONTROLS")
	head.theme_type_variation = UiTheme.TITLE_VARIATION
	head.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	box.add_child(head)
	var rule: ColorRect = ColorRect.new()
	rule.color = RULE_COLOR
	rule.custom_minimum_size = Vector2(0.0, 2.0)
	box.add_child(rule)
	for row: Dictionary in ROWS:
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override(&"separation", 24)
		var keys: Label = Label.new()
		keys.text = row_keys(row)
		keys.custom_minimum_size = Vector2(190.0, 0.0)
		keys.add_theme_font_size_override(&"font_size", ROW_FONT_SIZE)
		keys.add_theme_color_override(&"font_color", KEY_COLOR)
		line.add_child(keys)
		var what: Label = Label.new()
		var label_key: StringName = row["label"]
		what.text = tr(label_key)
		what.add_theme_font_size_override(&"font_size", ROW_FONT_SIZE)
		what.add_theme_color_override(&"font_color", TEXT_COLOR)
		line.add_child(what)
		box.add_child(line)
		rows.append(keys)


func is_shown() -> bool:
	return _shown


func set_shown(on: bool) -> void:
	_shown = on
	root.visible = on


func toggle() -> void:
	set_shown(not _shown)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(FightPanel.ACTION_CONTROLS) and not event.is_echo():
		get_viewport().set_input_as_handled()
		toggle()


## The keys of a row as the player reads them: "1 2 3 4 5 6 7 8", "Left click", "Wheel down / Wheel up".
static func row_keys(row: Dictionary) -> String:
	var actions: Array = row["actions"]
	var parts: Array[String] = []
	for a: StringName in actions:
		var k: String = key_text(a)
		if not k.is_empty() and not parts.has(k):
			parts.append(k)
	var tail: String = row["tail"]
	if not tail.is_empty():
		parts.append(tail)
	var joiner: String = " " if tail != "" else " / "
	return joiner.join(parts)


## What the first device event of `action` is called: a keycap, a mouse button, or "" when the action has none.
static func key_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return ""
	for ev: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = ev as InputEventKey
		if key != null:
			var code: Key = key.physical_keycode
			if DisplayServer.get_name() != "headless":
				code = DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
			return OS.get_keycode_string(code)
		var mouse: InputEventMouseButton = ev as InputEventMouseButton
		if mouse != null:
			return _mouse_name(mouse.button_index)
	return ""


static func _mouse_name(button: MouseButton) -> String:
	match button:
		MOUSE_BUTTON_LEFT:
			return TranslationServer.translate(&"KEY_MOUSE_LEFT")
		MOUSE_BUTTON_RIGHT:
			return TranslationServer.translate(&"KEY_MOUSE_RIGHT")
		MOUSE_BUTTON_MIDDLE:
			return TranslationServer.translate(&"KEY_MOUSE_MIDDLE")
		MOUSE_BUTTON_WHEEL_UP:
			return TranslationServer.translate(&"KEY_WHEEL")
		MOUSE_BUTTON_WHEEL_DOWN:
			return TranslationServer.translate(&"KEY_WHEEL")
	return "Mouse %d" % int(button)
