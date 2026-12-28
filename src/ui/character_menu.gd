class_name CharacterMenu
extends CanvasLayer
## The character page (`character`, or the pause menu): the village's name for the player, the blood on them, what is worn and the weapons found, as a
## woodcut panel on the UiTheme. A found weapon's row draws it or puts it away; a worn thing's row takes it off or puts it on. It pauses the tree while open; not in the yard.

signal opened
signal closed

const LAYER_PANEL: int = 115
const DIM: Color = Color(0.0, 0.0, 0.0, 0.7)
const TITLE_SIZE: int = 60
const WIDTH: float = 640.0
const DROPS: int = 3
const DROP_SIZE: float = 16.0
const DROP_GAP: float = 40.0
## Blood (0..1) from which the second and third step count. Any blood at all is the first: VillageGuilt calls it bloody.
const BLOOD_SLEEVES: float = 0.25
const BLOOD_COVERED: float = 0.6
const BLOOD_KEYS: Array[StringName] = [&"UI_BLOOD_CLEAN", &"UI_BLOOD_DROPS", &"UI_BLOOD_SLEEVES", &"UI_BLOOD_COVERED"]

var main: GameMain
var root: Control
var drops: Control
var name_label: Label
var blood_label: Label
var blood_note: Label
var count_label: Label
var rows: Dictionary[StringName, Button] = {}      # weapon id and the buckler, in Arsenal order
var worn_rows: Dictionary[StringName, Button] = {}  # item id of everything that can be worn
var close_button: Button
var _level: int = 0
var _open: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


static func blood_level(blood: float) -> int:
	if blood <= 0.0:
		return 0
	if blood < BLOOD_SLEEVES:
		return 1
	return 2 if blood < BLOOD_COVERED else 3


func _ready() -> void:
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
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	box.custom_minimum_size = Vector2(WIDTH, 0.0)
	panel.add_child(box)
	var title: Label = _label(box, tr(&"UI_CHARACTER"))
	title.theme_type_variation = UiTheme.TITLE_VARIATION
	title.add_theme_font_size_override(&"font_size", TITLE_SIZE)
	name_label = _label(box, "")
	drops = Control.new()
	drops.custom_minimum_size = Vector2(0.0, DROP_SIZE * 2.4)
	drops.draw.connect(_draw_drops)
	box.add_child(drops)
	blood_label = _label(box, "")
	blood_note = _label(box, tr(&"UI_BLOOD_NOTE"))
	blood_note.modulate = WoodcutDraw.BONE_DIM
	blood_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(HSeparator.new())
	for res: Resource in Content.all_of(ItemDef):
		var item: ItemDef = res as ItemDef
		if item.worn_slot != &"":
			worn_rows[item.id] = _button(box, _toggle_worn.bind(item.id))
	count_label = _label(box, "")
	for id: StringName in Arsenal.ORDER:
		rows[id] = _button(box, _press.bind(id))
	rows[Arsenal.BUCKLER] = _button(box, _press.bind(Arsenal.BUCKLER))
	close_button = _button(box, close)
	close_button.text = tr(&"UI_CLOSE")


func _label(parent: Control, text: String) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _button(parent: Control, action: Callable) -> Button:
	var b: Button = Button.new()
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func is_open() -> bool:
	return _open


func can_open() -> bool:
	var menu: PauseMenu = main.pause_menu
	return not _open and main.is_ready_to_play and main.player != null and not main.in_yard and not main.visit.is_active() and not menu.is_open() \
			and not menu.blocked and not menu.run_over and not get_tree().paused


func open() -> void:
	if not can_open():
		return
	_open = true
	root.visible = true
	refresh()
	get_tree().paused = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()
	_focus_first()


func close() -> void:
	if not _open:
		return
	_open = false
	root.visible = false
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse_mode
	closed.emit()


func refresh() -> void:
	var named: RumourDef = Rumours.def_of(Game.state.run.known_as)
	name_label.visible = named != null
	name_label.text = "" if named == null else tr(&"UI_VILLAGE_CALLS") % tr(named.name_key)
	_level = blood_level(Game.state.player.blood)
	drops.queue_redraw()
	blood_label.text = tr(BLOOD_KEYS[_level])
	blood_note.visible = _level > 0
	_refresh_worn()
	var found: int = 0
	for id: StringName in rows:
		var row: Button = rows[id]
		var owned: bool = Arsenal.is_owned(id)
		found += 1 if owned else 0
		row.disabled = not owned or (id == Arsenal.BUCKLER and main.player.off_hand.is_two_handed_weapon())
		row.focus_mode = Control.FOCUS_NONE if row.disabled else Control.FOCUS_ALL
		row.text = _row_text(id) if owned else tr(&"UI_NOT_FOUND")
	count_label.text = tr(&"UI_WEAPONS_COUNT") % [found, rows.size()]


func _row_text(id: StringName) -> String:
	var def: WeaponDef = Content.weapon(id)
	var p: Player = main.player
	if id == Arsenal.BUCKLER:
		if p.off_hand.is_two_handed_weapon():
			return tr(def.name_key) + "  -  " + tr(&"UI_NEEDS_HAND")
		return tr(def.name_key) + ("  -  " + tr(&"UI_ON_ARM") if p.off_hand.kind == OffHand.Kind.SHIELD else "")
	var text: String = "%d   %s" % [Arsenal.key_of(id), tr(def.name_key)]
	if def.ammo_item != &"":
		var items: Dictionary[StringName, int] = Game.state.player.items
		text += "  (%d)" % (items[def.ammo_item] if items.has(def.ammo_item) else 0)
	if p.combat.weapon != null and p.combat.weapon.id == id:
		text += "  -  " + tr(&"UI_IN_HAND")
	return text


func _press(id: StringName) -> void:
	var p: Player = main.player
	if id != Arsenal.BUCKLER:
		p.combat.toggle(id)
	elif p.off_hand.kind != OffHand.Kind.SHIELD:
		p.off_hand.select(OffHand.Kind.SHIELD)
	elif not p.off_hand.select(OffHand.Kind.LANTERN):
		p.off_hand.select(OffHand.Kind.NONE)
	refresh()


## Only what the player has, or wears.
func _refresh_worn() -> void:
	for id: StringName in worn_rows:
		var row: Button = worn_rows[id]
		var item: ItemDef = Content.item(id)
		var worn: bool = Game.state.player.equipped.get(item.worn_slot, &"") == id
		row.visible = worn or Game.has_item(id)
		row.text = tr(item.name_key) + "  -  " + tr(&"UI_WORN" if worn else &"UI_TAKEN_OFF")


## Taken off it stays among the player's things.
func _toggle_worn(id: StringName) -> void:
	var slot: StringName = Content.item(id).worn_slot
	var equipped: Dictionary[StringName, StringName] = Game.state.player.equipped
	if equipped.get(slot, &"") == id:
		equipped.erase(slot)
		if not Game.has_item(id):
			Game.add_item(id, 1)
	elif Game.has_item(id):
		equipped[slot] = id
	refresh()


func _focus_first() -> void:
	for id: StringName in rows:
		if not rows[id].disabled:
			rows[id].grab_focus()
			return
	close_button.grab_focus()


func _draw_drops() -> void:
	var left: float = drops.size.x * 0.5 - DROP_GAP * float(DROPS - 1) * 0.5
	for i: int in range(DROPS):
		var tip: Vector2 = Vector2(left + DROP_GAP * float(i), 0.0)
		WoodcutDraw.drop(drops, tip, DROP_SIZE, WoodcutDraw.BONE if i < _level else Color(WoodcutDraw.BONE_DIM, 0.25))


## Read in _input while open, so that Esc closes this page and never reaches the pause menu.
func _input(event: InputEvent) -> void:
	if _open and (event.is_action_pressed(InputActions.PAUSE) or event.is_action_pressed(InputActions.CHARACTER)):
		get_viewport().set_input_as_handled()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.CHARACTER) and can_open():
		get_viewport().set_input_as_handled()
		open()
