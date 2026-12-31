class_name CharacterMenu
extends CanvasLayer
## The character page (`character`, or the pause menu; on a gamepad, hold the pause button): on the left the village's name for
## the player, the blood on them, what is worn and the weapons found; on the right "What you carry", the purse and every thing
## with its drawing, its count and what it is for. A found weapon's row draws it or puts it away; a worn thing's row takes it
## off or puts it on; a potion's button uses it (the page closes and the hands are busy in the world). It pauses the tree while open; not in the yard. Also makes the page of the player's chest (ChestMenu).

signal opened
signal closed

const LAYER_PANEL: int = 115
const TITLE_SIZE: int = 56
const LINE_LARGE: int = 32
const TITLE_SCALE_MAX: float = 1.25
const DROPS: int = 3
const DROP_SIZE: float = 16.0
const DROP_GAP: float = 40.0
## Blood (0..1) from which the second and third step count. Any blood at all is the first: VillageGuilt calls it bloody.
const BLOOD_SLEEVES: float = 0.25
const BLOOD_COVERED: float = 0.6
const BLOOD_KEYS: Array[StringName] = [&"UI_BLOOD_CLEAN", &"UI_BLOOD_DROPS", &"UI_BLOOD_SLEEVES", &"UI_BLOOD_COVERED"]
## How long a gamepad button that also pauses is held for this page.
const HOLD_S: float = 0.45

var main: GameMain
var chest_menu: ChestMenu
var root: Control
var box: VBoxContainer
var title_label: Label
var drops: Control
var name_label: Label
var blood_label: Label
var blood_note: Label
var count_label: Label
var purse: Button
var empty_label: Label
var detail: Control
var detail_icon: TextureRect
var detail_name: Label
var detail_line: Label
var action_button: Button
var selected: StringName = &""                    # the carried thing shown large
var rows: Dictionary[StringName, Button] = {}      # weapon id and the buckler, in Arsenal order
var worn_rows: Dictionary[StringName, Button] = {}  # item id of everything that can be worn
var item_rows: Dictionary[StringName, Button] = {}  # item id of everything that can be carried
var item_lines: Dictionary[StringName, Label] = {}
var close_button: Button
var refusal_label: Label                           # why the thing shown large cannot be used
var _level: int = 0
var _reveal: int = 0                               # frames until the chosen row is scrolled into view
var _open: bool = false
var _held_s: float = -1.0                          # >= 0 while the shared gamepad button is down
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
	box = CarryUi.page(self)
	root = get_child(0) as Control
	title_label = CarryUi.label(box, tr(&"UI_CHARACTER"), TITLE_SIZE)
	title_label.theme_type_variation = UiTheme.TITLE_VARIATION
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 48)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(columns)
	_build_body(CarryUi.column(columns))
	columns.add_child(VSeparator.new())
	_build_bag(columns)
	close_button = CarryUi.button(box, close)
	close_button.text = tr(&"UI_CLOSE")
	chest_menu = ChestMenu.new()
	chest_menu.name = "ChestMenu"
	chest_menu.menu = self
	add_child(chest_menu)


func _build_body(left: VBoxContainer) -> void:
	name_label = CarryUi.label(left, "")
	drops = Control.new()
	drops.custom_minimum_size = Vector2(0.0, DROP_SIZE * 2.4)
	drops.draw.connect(_draw_drops)
	left.add_child(drops)
	blood_label = CarryUi.label(left, "")
	blood_note = CarryUi.label(left, tr(&"UI_BLOOD_NOTE"), CarryUi.SMALL)
	blood_note.modulate = WoodcutDraw.BONE_DIM
	left.add_child(HSeparator.new())
	for res: Resource in Content.all_of(ItemDef):
		var item: ItemDef = res as ItemDef
		if item.worn_slot != &"":
			worn_rows[item.id] = CarryUi.button(left, _toggle_worn.bind(item.id))
	count_label = CarryUi.label(left, "")
	for id: StringName in Arsenal.ORDER:
		rows[id] = CarryUi.button(left, _press.bind(id))
	rows[Arsenal.BUCKLER] = CarryUi.button(left, _press.bind(Arsenal.BUCKLER))


func _build_bag(columns: HBoxContainer) -> void:
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	CarryUi.label(right, tr(&"UI_CARRY"), 36)
	var purse_line: HBoxContainer = HBoxContainer.new()
	purse_line.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(purse_line)
	purse = CarryUi.button(purse_line, func() -> void: pass)    # a line with a drawing, not a choice
	CarryUi.picture(purse, ChestRules.PENNIES)
	purse.flat = true
	purse.disabled = true
	purse.focus_mode = Control.FOCUS_NONE
	purse.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	purse.autowrap_mode = TextServer.AUTOWRAP_OFF
	purse.add_theme_color_override(&"font_disabled_color", WoodcutDraw.BONE)
	purse.add_theme_color_override(&"icon_disabled_color", Color.WHITE)
	right.add_child(HSeparator.new())
	var list: VBoxContainer = CarryUi.column(right)
	empty_label = CarryUi.label(list, tr(&"UI_CARRY_NOTHING"))
	for res: Resource in Content.all_of(ItemDef):
		var item: ItemDef = res as ItemDef
		var row: Button = CarryUi.button(list, _use.bind(item.id))
		CarryUi.picture(row, item.id)
		row.focus_entered.connect(_select.bind(item.id))
		item_rows[item.id] = row
		var line: Label = CarryUi.label(list, tr(item.desc_key), CarryUi.SMALL, false)
		line.modulate = WoodcutDraw.BONE_DIM
		var indent: StyleBoxEmpty = StyleBoxEmpty.new()
		indent.content_margin_left = 24.0
		line.add_theme_stylebox_override(&"normal", indent)
		item_lines[item.id] = line
	detail = VBoxContainer.new()
	right.add_child(detail)
	detail.add_child(HSeparator.new())
	var large: HBoxContainer = HBoxContainer.new()
	large.add_theme_constant_override(&"separation", 20)
	detail.add_child(large)
	detail_icon = TextureRect.new()
	detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	detail_icon.custom_minimum_size = Vector2(128.0, 128.0)
	detail_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	large.add_child(detail_icon)
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	large.add_child(words)
	detail_name = CarryUi.label(words, "", 34, false)
	detail_line = CarryUi.label(words, "", LINE_LARGE, false)
	action_button = CarryUi.button(words, _act)
	refusal_label = CarryUi.label(words, "", CarryUi.SMALL, false)
	refusal_label.modulate = WoodcutDraw.BONE_DIM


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
	CarryUi.fit(box)
	CarryUi.rescale(root)
	title_label.add_theme_font_size_override(&"font_size", roundi(TITLE_SIZE * minf(UiTheme.user_scale, TITLE_SCALE_MAX)))
	selected = &""
	refresh()
	get_tree().paused = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()
	_focus_first()


## Closes this page, or the chest's: the end of a run shuts both.
func close() -> void:
	chest_menu.close()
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
	_refresh_bag()
	_chain_focus()


func _refresh_bag() -> void:
	var pennies: int = Game.state.player.pennies
	purse.text = tr(&"UI_PURSE_ONE") if pennies == 1 else tr(&"UI_PURSE") % pennies
	var first: StringName = &""
	for id: StringName in item_rows:
		var n: int = ChestRules.held(id)
		item_rows[id].visible = n > 0
		item_lines[id].visible = n > 0 and not CarryUi.is_large()
		if n > 0:
			first = id if first == &"" else first
			var text: String = tr(&"UI_COUNT") % [tr(Content.item(id).name_key), n]
			if Craft.weak_count(id) > 0:
				text += "  (%s)" % (tr(&"UI_COUNT_WEAK") % Craft.weak_count(id))
			item_rows[id].text = text + ("  -  " + tr(&"UI_WORN") if ChestRules.is_worn(id) else "")
	empty_label.visible = first == &""
	if selected == &"" or ChestRules.held(selected) <= 0:
		selected = first
	_show_selected()


func _select(id: StringName) -> void:
	selected = id
	_reveal = 3                                       # after the large view below has taken its height
	_show_selected()
	_chain_focus()


## The chosen thing, large; a button only for what can be done with it today (wearing, using).
func _show_selected() -> void:
	refusal_label.visible = false
	detail.visible = selected != &""
	detail_icon.visible = not CarryUi.is_large()      # the row chosen shows both already
	detail_name.visible = not CarryUi.is_large()
	if selected == &"":
		action_button.visible = false
		return
	var item: ItemDef = Content.item(selected)
	detail_icon.texture = CarryUi.icon(selected)
	detail_name.text = tr(item.name_key)
	detail_line.text = tr(item.desc_key)
	action_button.visible = item.worn_slot != &"" or item.use_kind != &""
	if item.use_kind != &"":
		action_button.text = tr(&"UI_USE")
	else:
		action_button.text = tr(&"UI_TAKE_OFF" if ChestRules.is_worn(selected) else &"UI_PUT_ON")


## A row of the bag pressed: on to what can be done with it.
func _use(id: StringName) -> void:
	_select(id)
	if action_button.visible:
		action_button.grab_focus()


func _act() -> void:
	if Content.item(selected).use_kind != &"":
		_use_selected()
		return
	_toggle_worn(selected)
	action_button.grab_focus()


## Refused: the line says why. Else the page closes and the player's hands take it up.
func _use_selected() -> void:
	var id: StringName = selected
	var why: StringName = Craft.can_use(id)
	if why == &"" and main.player.state_id != PlayerFsm.Id.FREE:
		why = &"USE_BUSY"
	if why != &"":
		refusal_label.text = tr(why)
		refusal_label.visible = true
		action_button.grab_focus()
		return
	close()
	main.player.begin_use(id)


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
	if Craft.coating_left(id) > 0:
		var silver: bool = (Craft.coating_tags(id) & Enums.TAG_SILVER) != 0
		text += "  -  " + tr(&"UI_COATED_SILVER" if silver else &"UI_COATED_HEMLOCK") % Craft.coating_left(id)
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


## The buttons of the left and of the right side that can take the focus, top to bottom.
func focus_columns() -> Array[Array]:
	var left: Array[Button] = []
	for row: Button in worn_rows.values() + rows.values():
		if row.visible and not row.disabled:
			left.append(row)
	var right: Array[Button] = []
	for row: Button in item_rows.values():
		if row.visible:
			right.append(row)
	if action_button.visible:
		right.append(action_button)
	return [left, right]


func _chain_focus() -> void:
	var columns: Array[Array] = focus_columns()
	var left: Array[Button] = columns[0]
	var right: Array[Button] = columns[1]
	var across: Button = null
	if item_rows.has(selected):
		across = item_rows[selected]
	for list: Array[Button] in [left, right]:
		CarryUi.chain(list, close_button)
	var home: Array[Button] = right if left.is_empty() else left     # the way out leads back to one side only
	if not home.is_empty():
		close_button.focus_neighbor_top = close_button.get_path_to(home[-1])
		close_button.focus_neighbor_bottom = close_button.get_path_to(home[0])
	for row: Button in left:
		CarryUi.side(row, across, true)
		CarryUi.side(row, row, false)
	for row: Button in right:
		CarryUi.side(row, null if left.is_empty() else left[0], false)
		CarryUi.side(row, row, true)


func _focus_first() -> void:
	for id: StringName in rows:
		if not rows[id].disabled:
			rows[id].grab_focus()
			return
	var columns: Array[Array] = focus_columns()
	var any: Array = columns[0] + columns[1]
	if any.is_empty():
		close_button.grab_focus()
	else:
		var first: Button = any[0]
		first.grab_focus()


func _draw_drops() -> void:
	var left: float = drops.size.x * 0.5 - DROP_GAP * float(DROPS - 1) * 0.5
	for i: int in range(DROPS):
		var tip: Vector2 = Vector2(left + DROP_GAP * float(i), 0.0)
		WoodcutDraw.drop(drops, tip, DROP_SIZE, WoodcutDraw.BONE if i < _level else Color(WoodcutDraw.BONE_DIM, 0.25))


## Read in _input while open, so that Esc closes this page and never reaches the pause menu.
func _input(event: InputEvent) -> void:
	if not _open:
		return
	if CarryUi.pad(event, self):
		close()
	elif event.is_action_pressed(InputActions.PAUSE) or event.is_action_pressed(InputActions.CHARACTER):
		get_viewport().set_input_as_handled()
		close()


## A gamepad button bound to both `character` and `pause`: a tap pauses (on release), held it opens this page. Bound to a
## button of its own, `character` opens it at once like the key.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action(InputActions.PAUSE) and event.is_action(InputActions.CHARACTER):
		if event.is_pressed() and can_open():
			get_viewport().set_input_as_handled()
			_held_s = 0.0
		elif not event.is_pressed() and _held_s >= 0.0:
			get_viewport().set_input_as_handled()
			_held_s = -1.0
			main.pause_menu.open()
		return
	if event.is_action_pressed(InputActions.CHARACTER) and can_open():
		get_viewport().set_input_as_handled()
		open()


func _process(delta: float) -> void:
	if _reveal > 0 and _open:
		_reveal -= 1
		if _reveal == 0 and item_rows.has(selected):
			var row: Button = item_rows[selected]
			(row.get_parent().get_parent() as ScrollContainer).ensure_control_visible(row)
	if _held_s < 0.0:
		return
	_held_s += delta
	if _held_s >= HOLD_S:
		_held_s = -1.0
		open()
