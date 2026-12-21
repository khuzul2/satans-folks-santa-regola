class_name FightPanel
extends CanvasLayer
## The yard's fight chooser (M2-P): a woodcut panel on the UiTheme, opened with Tab (or the pause menu's "Choose a fight").
## Page one lists the seven fights, "Night ambushes", "Clear the yard" and "Arm yourself"; the ambush page lists the eight night ambushes
## (P3-F: one page of their own, so that the list stays short at 720 p); the arm page lists every weapon and off-hand item and "Rest".
## The panel only reports the choice (signals); YardController does the work. It pauses the tree while it is open.

signal fight_chosen(fight_id: StringName)
signal clear_chosen
signal weapon_chosen(index: int)
signal off_hand_chosen(kind: int)
signal rest_chosen
signal opened
signal closed

enum Page { FIGHTS, AMBUSHES, ARM }

const ACTION_FIGHTS: StringName = &"yard_fights"
const ACTION_CONTROLS: StringName = &"yard_controls"
const LAYER_PANEL: int = 115
const RULE_COLOR: Color = Color(0.42, 0.37, 0.29, 1.0)
const DIM: Color = Color(0.0, 0.0, 0.0, 0.7)
const TITLE_SIZE: int = 60
const BUTTON_WIDTH: float = 400.0
const MARGIN_PX: int = 90

var root: Control
var title: Label
var status: Label
var fights_page: GridContainer
var ambush_page: GridContainer
var ambushes_button: Button                  # opens the ambush page
var ambush_back_button: Button
var ambush_clear_button: Button
var arm_page: HBoxContainer
var fight_buttons: Dictionary[StringName, Button] = {}
var ambush_button: Button                    # the night ambushes (M2-18, P2-D) are listed after the fights: the Struck first
var ambush_buttons: Dictionary[StringName, Button] = {}   # fight id -> button, all four kinds
var clear_button: Button
var arm_button: Button
var close_button: Button
var weapon_buttons: Array[Button] = []
var off_hand_buttons: Array[Button] = []
var rest_button: Button
var back_button: Button
var page: Page = Page.FIGHTS
var _open: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


## Tab and C, added to the InputMap when project.godot does not bind them.
static func ensure_actions() -> void:
	_ensure(ACTION_FIGHTS, KEY_TAB)
	_ensure(ACTION_CONTROLS, KEY_C)


static func _ensure(action: StringName, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _ready() -> void:
	ensure_actions()
	layer = LAYER_PANEL
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)
	var dim: ColorRect = ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var margin: MarginContainer = MarginContainer.new()     # P2-I: the panel keeps clear of the screen edges
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, MARGIN_PX)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(margin)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	panel.add_child(box)
	title = Label.new()
	title.theme_type_variation = UiTheme.TITLE_VARIATION
	title.add_theme_font_size_override(&"font_size", TITLE_SIZE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var rule: ColorRect = ColorRect.new()
	rule.color = RULE_COLOR
	rule.custom_minimum_size = Vector2(0.0, 2.0)
	box.add_child(rule)
	_build_fights(box)
	_build_ambushes(box)
	_build_arm(box)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.modulate = Color(0.62, 0.58, 0.5, 1.0)
	box.add_child(status)
	show_page(Page.FIGHTS)


func _build_fights(box: VBoxContainer) -> void:
	fights_page = GridContainer.new()      # P2-I: two columns: fourteen buttons in one column filled the whole 1080 px
	fights_page.columns = 2
	fights_page.add_theme_constant_override(&"h_separation", 12)
	fights_page.add_theme_constant_override(&"v_separation", 8)
	box.add_child(fights_page)
	for id: StringName in YardFights.FIGHTS:
		fight_buttons[id] = _button(fights_page, YardFights.NAME_KEYS[id], _on_fight.bind(id))
	ambushes_button = _button(fights_page, &"UI_PAGE_AMBUSHES", func() -> void: show_page(Page.AMBUSHES))
	clear_button = _button(fights_page, &"FIGHT_CLEAR", func() -> void: clear_chosen.emit())
	arm_button = _button(fights_page, &"UI_ARM", func() -> void: show_page(Page.ARM))
	close_button = _button(fights_page, &"UI_CLOSE", close)


func _build_ambushes(box: VBoxContainer) -> void:
	ambush_page = GridContainer.new()
	ambush_page.columns = 2
	ambush_page.add_theme_constant_override(&"h_separation", 12)
	ambush_page.add_theme_constant_override(&"v_separation", 8)
	box.add_child(ambush_page)
	for fight_id: StringName in YardFights.AMBUSH_FIGHTS:
		ambush_buttons[fight_id] = _button(ambush_page, YardFights.NAME_KEYS[fight_id], _on_fight.bind(fight_id))
	ambush_button = ambush_buttons[YardFights.FIGHT_AMBUSH]
	ambush_clear_button = _button(ambush_page, &"FIGHT_CLEAR", func() -> void: clear_chosen.emit())
	ambush_back_button = _button(ambush_page, &"UI_BACK", func() -> void: show_page(Page.FIGHTS))


func _build_arm(box: VBoxContainer) -> void:
	arm_page = HBoxContainer.new()
	arm_page.add_theme_constant_override(&"separation", 40)
	box.add_child(arm_page)
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override(&"separation", 8)
	arm_page.add_child(left)
	left.add_child(_heading(&"UI_ARM_WEAPONS"))
	var ids: Array[StringName] = YardFights.weapon_ids()
	for i: int in range(ids.size()):
		var def: WeaponDef = Content.weapon(ids[i])
		var key: StringName = def.name_key if def != null else ids[i]
		weapon_buttons.append(_button(left, key, func() -> void: weapon_chosen.emit(i)))
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override(&"separation", 8)
	arm_page.add_child(right)
	right.add_child(_heading(&"UI_ARM_OFFHAND"))
	for entry: Dictionary in YardFights.OFF_HAND_ENTRIES:
		var kind: int = entry["kind"]
		var entry_key: StringName = entry["key"]
		off_hand_buttons.append(_button(right, entry_key, func() -> void: off_hand_chosen.emit(kind)))
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0.0, 24.0)
	right.add_child(gap)
	rest_button = _button(right, &"UI_REST", func() -> void: rest_chosen.emit())
	back_button = _button(right, &"UI_BACK", func() -> void: show_page(Page.FIGHTS))


func _heading(key: StringName) -> Label:
	var l: Label = Label.new()
	l.text = tr(key)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.modulate = Color(0.72, 0.64, 0.5, 1.0)
	return l


func _button(parent: Control, key: StringName, action: Callable) -> Button:
	var b: Button = Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(BUTTON_WIDTH, 0.0)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	root.visible = true
	show_page(Page.FIGHTS)
	get_tree().paused = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	root.visible = false
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse_mode
	closed.emit()


func show_page(p: Page) -> void:
	page = p
	fights_page.visible = p == Page.FIGHTS
	ambush_page.visible = p == Page.AMBUSHES
	arm_page.visible = p == Page.ARM
	match p:
		Page.FIGHTS:
			title.text = tr(&"UI_YARD_TITLE")
		Page.AMBUSHES:
			title.text = tr(&"UI_PAGE_AMBUSHES")
		Page.ARM:
			title.text = tr(&"UI_ARM")
	set_status("")
	if _open:
		_focus_first()


func _focus_first() -> void:
	if page == Page.FIGHTS:
		fight_buttons[YardFights.FIGHTS[0]].grab_focus()
	elif page == Page.AMBUSHES:
		ambush_button.grab_focus()
	else:
		weapon_buttons[0].grab_focus()


func set_status(text: String) -> void:
	if status != null:
		status.text = text


func _on_fight(id: StringName) -> void:
	fight_chosen.emit(id)
	close()


## Esc steps back (arm page to fights page, then closed); Tab closes. Read in _input so the pause menu never sees the key.
func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		if page != Page.FIGHTS:
			show_page(Page.FIGHTS)
		else:
			close()
	elif event.is_action_pressed(ACTION_FIGHTS):
		get_viewport().set_input_as_handled()
		close()
