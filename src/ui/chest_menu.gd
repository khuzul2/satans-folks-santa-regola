class_name ChestMenu
extends CanvasLayer
## The player's own chest (game-design.md 14): "In the chest" and "What you carry". A row moves one, its "All" moves the lot;
## the rules are ChestRules. It pauses the tree. Made by the CharacterMenu; a LootContainer opens it through GROUP.

const GROUP: StringName = &"chest_menu"
const ALL: int = 0x7FFFFFFF
const IN: int = 0        # the side of the chest
const OUT: int = 1       # the side of what one carries

var menu: CharacterMenu
var chest: StringName = &""
var root: Control
var box: VBoxContainer
var rows: Array[Dictionary] = [{}, {}]        # side -> {id: the button that moves one}
var alls: Array[Dictionary] = [{}, {}]        # side -> {id: the button that moves all}
var empty_notes: Array[Label] = []
var close_button: Button
var _open: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	add_to_group(GROUP)
	layer = CharacterMenu.LAYER_PANEL
	process_mode = Node.PROCESS_MODE_ALWAYS
	box = CarryUi.page(self)
	root = get_child(0) as Control
	var title: Label = CarryUi.label(box, tr(&"UI_CHEST"), CharacterMenu.TITLE_SIZE)
	title.theme_type_variation = UiTheme.TITLE_VARIATION
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 40)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(columns)
	for side: int in [IN, OUT]:
		var half: VBoxContainer = VBoxContainer.new()
		half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(half)
		CarryUi.label(half, tr(&"UI_IN_CHEST" if side == IN else &"UI_CARRY"), 36)
		half.add_child(HSeparator.new())
		var list: VBoxContainer = CarryUi.column(half)
		empty_notes.append(CarryUi.label(list, tr(&"UI_CHEST_EMPTY")))
		for id: StringName in ChestRules.kinds():
			var line: HBoxContainer = HBoxContainer.new()
			list.add_child(line)
			var one: Button = CarryUi.button(line, _move.bind(side, id, 1))
			CarryUi.picture(one, id)
			var all: Button = CarryUi.button(line, _move.bind(side, id, ALL), CarryUi.SMALL)
			all.text = tr(&"UI_ALL")
			all.size_flags_horizontal = Control.SIZE_FILL
			all.autowrap_mode = TextServer.AUTOWRAP_OFF
			rows[side][id] = one
			alls[side][id] = all
	CarryUi.label(box, tr(&"UI_CHEST_HINT"), CarryUi.SMALL).modulate = WoodcutDraw.BONE_DIM
	close_button = CarryUi.button(box, close)
	close_button.text = tr(&"UI_CLOSE")


func is_open() -> bool:
	return _open


## Called through the group by a chest of the player's own.
func open(chest_id: StringName) -> void:
	if _open or not menu.can_open():
		return
	chest = chest_id
	_open = true
	root.visible = true
	CarryUi.fit(box)
	CarryUi.rescale(root)
	refresh()
	get_tree().paused = true
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud(false)
	_focus(OUT if _shown(IN).is_empty() else IN, 0)


func close() -> void:
	if not _open:
		return
	_open = false
	root.visible = false
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse_mode
	_hud(true)


func refresh() -> void:
	for side: int in [IN, OUT]:
		var any: bool = false
		for id: StringName in rows[side]:
			var n: int = ChestRules.stored(chest, id) if side == IN else ChestRules.held(id)
			var one: Button = rows[side][id]
			(one.get_parent() as Control).visible = n > 0
			any = any or n > 0
			if n > 0:
				one.text = _text(side, id, n)
		empty_notes[side].visible = not any
	_chain_rows()


func _text(side: int, id: StringName, n: int) -> String:
	var text: String = tr(&"UI_COUNT") % [tr(CarryUi.name_key(id)), n]
	if side == IN and ChestRules.room(id) == 0:
		return text + "  -  " + tr(&"UI_CARRY_FULL")
	if side == OUT and ChestRules.is_worn(id):
		return text + "  -  " + tr(&"UI_WORN")
	var p: Player = menu.main.player
	if side == OUT and Arsenal.is_gear(id) and p.combat.weapon != null and p.combat.weapon.id == id:
		return text + "  -  " + tr(&"UI_IN_HAND")
	return text


func _move(side: int, id: StringName, count: int) -> void:
	var at: int = _shown(side).find(id)
	var moved: int = ChestRules.take(chest, id, count) if side == IN else ChestRules.put(chest, id, count)
	if moved > 0 and side == OUT and id == Arsenal.BUCKLER and not Arsenal.is_owned(id):
		_lay_down_shield()
	refresh()
	if not _shown(side).has(id):                          # the row is gone: the next one takes the focus
		_focus(side, at)


## The off hand only ever gains what it owns; a buckler put by is taken from it here.
func _lay_down_shield() -> void:
	var hand: OffHand = menu.main.player.off_hand
	if hand.kind == OffHand.Kind.SHIELD and not hand.select(OffHand.Kind.LANTERN):
		hand.select(OffHand.Kind.NONE)
	hand.owned.erase(OffHand.Kind.SHIELD)


## The ids with a row showing on `side`, in order.
func _shown(side: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in rows[side]:
		if (_one(side, id).get_parent() as Control).visible:
			out.append(id)
	return out


func _focus(side: int, at: int) -> void:
	for s: int in [side, 1 - side]:
		var shown: Array[StringName] = _shown(s)
		if not shown.is_empty():
			_one(s, shown[clampi(at, 0, shown.size() - 1)]).grab_focus()
			return
	close_button.grab_focus()


## Up and down a column (and the close button below both); left and right along a row and across to the other column.
func _chain_rows() -> void:
	for side: int in [IN, OUT]:
		var shown: Array[StringName] = _shown(side)
		var other: Array[StringName] = _shown(1 - side)
		var ones: Array[Button] = []
		var lots: Array[Button] = []
		for i: int in range(shown.size()):
			var one: Button = _one(side, shown[i])
			var all: Button = _all(side, shown[i])
			ones.append(one)
			lots.append(all)
			var across: Button = null if other.is_empty() else _one(1 - side, other[mini(i, other.size() - 1)])
			var across_all: Button = null if other.is_empty() else _all(1 - side, other[mini(i, other.size() - 1)])
			CarryUi.side(one, all, true)
			CarryUi.side(all, one, false)
			if side == IN:
				CarryUi.side(all, across, true)
				CarryUi.side(one, one, false)
			else:
				CarryUi.side(one, across_all, false)
				CarryUi.side(all, all, true)
		CarryUi.chain(ones, close_button)
		CarryUi.chain(lots, close_button)
	var first: Array[StringName] = _shown(IN) if not _shown(IN).is_empty() else _shown(OUT)
	var home: int = IN if not _shown(IN).is_empty() else OUT
	if not first.is_empty():
		close_button.focus_neighbor_top = close_button.get_path_to(_one(home, first[-1]))
		close_button.focus_neighbor_bottom = close_button.get_path_to(_one(home, first[0]))


func _one(side: int, id: StringName) -> Button:
	var b: Button = rows[side][id]
	return b


func _all(side: int, id: StringName) -> Button:
	var b: Button = alls[side][id]
	return b


func _hud(shown: bool) -> void:
	var hud: CanvasLayer = menu.main.get_node_or_null(^"Hud") as CanvasLayer
	if hud != null:
		hud.visible = shown


## Read in _input while open, so that Esc never reaches the pause menu.
func _input(event: InputEvent) -> void:
	if not _open:
		return
	if CarryUi.pad(event, self):
		close()
	elif event.is_action_pressed(InputActions.PAUSE) or event.is_action_pressed(InputActions.INTERACT):
		get_viewport().set_input_as_handled()
		close()
