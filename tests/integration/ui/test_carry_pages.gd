extends TestCase
## M3-17: the character page with its bag and the player's chest, on a stand-in for the game (the interact yard's player, no
## valley): every thing and none, focus order by gamepad, the largest text size, the chest's moves, hold the pause button.

const YARD: String = "res://scenes/arenas/interact_yard.tscn"
const PLAYER: String = "res://scenes/player/player.tscn"
const CONTAINER: String = "res://scenes/world/props/container.tscn"
const CHEST: StringName = &"container_inn_chest"
const SCREEN: Vector2i = Vector2i(1920, 1080)

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _menu: CharacterMenu
var _p: Player
var _box: LootContainer


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	Game.state.player.pennies = 12
	UiTheme.user_scale = 1.0
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.size = SCREEN
	_tree.root.add_child(_port)
	var yard: Node3D = (load(YARD) as PackedScene).instantiate() as Node3D
	_port.add_child(yard)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_port.add_child(_p)
	_p.global_position = Vector3(0.0, 0.02, 8.0)
	_main = GameMain.new()                              # not in the tree: only what the pages ask of it
	_main.player = _p
	_main.is_ready_to_play = true
	_main.visit = DreamVisit.new()
	_main.pause_menu = PauseMenu.new()
	_port.add_child(_main.pause_menu)
	_menu = CharacterMenu.new()
	_menu.main = _main
	_port.add_child(_menu)
	_box = (load(CONTAINER) as PackedScene).instantiate() as LootContainer
	_box.container_id = CHEST
	_port.add_child(_box)
	Bus.item_changed.connect(_arm)                      # WeaponSpots does this in the valley
	await _frames(5)


func after_each() -> void:
	Bus.item_changed.disconnect(_arm)
	_tree.paused = false
	UiTheme.user_scale = 1.0
	_tree.root.remove_child(_port)
	_port.free()
	_main.visit.free()
	_main.free()
	Game.new_game(1)
	await _frames(3)


func _arm(id: StringName, _count: int) -> void:
	if Arsenal.is_gear(id):
		Arsenal.arm(_p)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.process_frame


func _pad(button: JoyButton, down: bool = true) -> void:
	var ev: InputEventJoypadButton = InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = down
	_port.push_input(ev)


func _focused() -> Control:
	return _port.gui_get_focus_owner()


func _row(chest: ChestMenu, side: int, id: StringName) -> Button:
	var b: Button = chest.rows[side][id]
	return b


func _fill() -> void:
	for id: StringName in ChestRules.kinds():
		if id != ChestRules.PENNIES:
			Game.add_item(id, 1 if Arsenal.is_gear(id) else Content.item(id).stack)
	Game.set_blood(0.7)


## The panel is on the screen and no button or label sticks out of its sides.
func _assert_fits(layer: CanvasLayer, what: String) -> void:
	var panel: PanelContainer = layer.find_children("*", "PanelContainer", true, false)[0] as PanelContainer
	var around: Rect2 = panel.get_global_rect()
	assert_true(Rect2(Vector2.ZERO, Vector2(SCREEN)).encloses(around), "%s: panel %s" % [what, around])
	for n: Node in panel.find_children("*", "Control", true, false):
		var c: Control = n as Control
		if not c.is_visible_in_tree() or not (c is Button or c is Label):
			continue
		var r: Rect2 = c.get_global_rect()
		assert_true(r.position.x >= around.position.x - 1.0 and r.end.x <= around.end.x + 1.0, "%s: %s %s out of %s" % [what, c, r, around])
	for n: Node in panel.find_children("*", "ScrollContainer", true, false):
		var s: ScrollContainer = n as ScrollContainer
		assert_true(s.size.y >= 200.0 and around.encloses(s.get_global_rect()), "%s: a column %s in %s" % [what, s.get_global_rect(), around])


func test_the_page_with_nothing_and_with_everything() -> void:
	_menu.open()
	await _frames(3)
	assert_true(_menu.is_open() and _tree.paused)
	assert_true(_menu.empty_label.visible)
	assert_false(_menu.detail.visible or _menu.action_button.visible)
	assert_eq(_menu.purse.text, "Purse: 12 pennies")
	assert_eq(_focused(), _menu.close_button, "nothing to choose but the way out")
	_menu.close()
	_fill()
	_menu.open()
	await _frames(3)
	assert_false(_menu.empty_label.visible)
	for res: Resource in Content.all_of(ItemDef):
		var item: ItemDef = res as ItemDef
		var row: Button = _menu.item_rows[item.id]
		assert_true(row.visible, str(item.id))
		assert_not_null(row.icon, "a drawing of %s" % item.id)
		assert_ne(_menu.item_lines[item.id].text, String(item.desc_key), "a line for %s" % item.id)
		assert_true(_menu.item_lines[item.id].text.length() > 10, str(item.id))
		row.grab_focus()
		assert_eq(_menu.selected, item.id)
		assert_eq(_menu.detail_line.text, tr(item.desc_key))
		assert_eq(_menu.action_button.visible, item.worn_slot != &"" or item.use_kind != &"",
				"only worn and usable things have a button: %s" % item.id)
	_assert_fits(_menu, "everything")
	for id: StringName in ChestRules.kinds():
		assert_not_null(CarryUi.icon(id), "a drawing of %s" % id)


func test_a_worn_thing_from_the_bag() -> void:
	Game.add_item(&"itm_hood", 1)
	_menu.open()
	await _frames(3)
	_menu.item_rows[&"itm_hood"].pressed.emit()
	assert_eq(_focused(), _menu.action_button)
	_pad(JOY_BUTTON_A)
	assert_eq(Game.state.player.equipped.get(&"head", &""), &"itm_hood")
	assert_true(_menu.item_rows[&"itm_hood"].text.ends_with(tr(&"UI_WORN")))
	_pad(JOY_BUTTON_A)
	assert_false(Game.state.player.equipped.has(&"head"))
	_pad(JOY_BUTTON_B)
	assert_false(_menu.is_open() or _tree.paused)


func test_focus_order_by_gamepad() -> void:
	Game.add_item(&"wpn_knife", 1)
	Game.add_item(&"wpn_sword", 1)
	Game.add_item(&"itm_garlic", 1)
	Game.add_item(&"itm_hood", 1)
	_menu.open()
	await _frames(3)
	var columns: Array[Array] = _menu.focus_columns()
	var left: Array[Button] = columns[0]
	assert_eq(left, [_menu.worn_rows[&"itm_hood"], _menu.rows[&"wpn_knife"], _menu.rows[&"wpn_sword"]] as Array[Button])
	assert_eq(_focused(), _menu.rows[&"wpn_knife"])
	_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focused(), _menu.rows[&"wpn_sword"])
	_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focused(), _menu.close_button)
	_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focused(), _menu.worn_rows[&"itm_hood"], "round")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_focused(), _menu.item_rows[&"itm_garlic"], "across, to the thing shown large")
	_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focused(), _menu.item_rows[&"itm_hood"])
	_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_focused(), _menu.action_button)
	_pad(JOY_BUTTON_DPAD_UP)
	assert_eq(_focused(), _menu.item_rows[&"itm_hood"])
	_pad(JOY_BUTTON_DPAD_LEFT)
	assert_eq(_focused(), _menu.worn_rows[&"itm_hood"])


func test_the_largest_text_size_keeps_to_the_screen() -> void:
	UiTheme.user_scale = 2.0
	_fill()
	for id: StringName in ChestRules.kinds():
		ChestRules.put(CHEST, id, 1)
	_menu.open()
	await _frames(4)
	_assert_fits(_menu, "page at 2.0")
	_menu.close()
	_box.interactable.trigger(_p)
	await _frames(4)
	assert_true(_menu.chest_menu.is_open())
	_assert_fits(_menu.chest_menu, "chest at 2.0")


func test_the_chest_opens_and_moves_one_and_all() -> void:
	var chest: ChestMenu = _menu.chest_menu
	assert_true(_box.interactable.enabled, "an empty chest of one's own can be opened")
	assert_eq(_box.interactable.prompt_key, &"PROMPT_OPEN_CHEST")
	Game.add_item(&"itm_arrow", 3)
	_box.interactable.trigger(_p)
	await _frames(3)
	assert_true(chest.is_open() and _tree.paused)
	assert_true(chest.empty_notes[ChestMenu.IN].visible)
	var mine: Button = chest.rows[ChestMenu.OUT][&"itm_arrow"]
	var theirs: Button = chest.rows[ChestMenu.IN][&"itm_arrow"]
	assert_false(theirs.is_visible_in_tree())
	mine.grab_focus()
	_pad(JOY_BUTTON_A)
	assert_eq(ChestRules.stored(CHEST, &"itm_arrow"), 1)
	assert_eq(mine.text, "Arrow  x 2")
	assert_eq(theirs.text, "Arrow  x 1")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_focused(), chest.alls[ChestMenu.OUT][&"itm_arrow"])
	_pad(JOY_BUTTON_A)
	assert_eq(ChestRules.stored(CHEST, &"itm_arrow"), 3)
	assert_false(mine.is_visible_in_tree())
	assert_eq(_focused(), chest.rows[ChestMenu.OUT][ChestRules.PENNIES], "the focus stays on the screen")
	_pad(JOY_BUTTON_DPAD_LEFT)
	assert_eq(_focused(), chest.alls[ChestMenu.IN][&"itm_arrow"], "across to the chest")
	_pad(JOY_BUTTON_A)
	assert_eq(ChestRules.held(&"itm_arrow"), 3)
	_pad(JOY_BUTTON_B)
	assert_false(chest.is_open() or _tree.paused)
	_menu.open()
	assert_true(_menu.is_open(), "the page again after the chest")
	_menu.close()


func test_what_is_in_the_hand_and_on_the_arm_leaves_it() -> void:
	Game.add_item(&"wpn_knife", 1)
	Game.add_item(Arsenal.BUCKLER, 1)
	Arsenal.arm(_p)
	_p.combat.toggle(&"wpn_knife")
	_p.off_hand.select(OffHand.Kind.SHIELD)
	await _frames(3)
	_box.interactable.trigger(_p)
	var chest: ChestMenu = _menu.chest_menu
	assert_true(_row(chest, ChestMenu.OUT, &"wpn_knife").text.ends_with(tr(&"UI_IN_HAND")))
	_row(chest, ChestMenu.OUT, &"wpn_knife").pressed.emit()
	_row(chest, ChestMenu.OUT, Arsenal.BUCKLER).pressed.emit()
	assert_null(_p.combat.weapon)
	assert_true(_p.combat.weapons.is_empty())
	assert_false(_p.off_hand.owned.has(OffHand.Kind.SHIELD))
	assert_ne(_p.off_hand.kind, OffHand.Kind.SHIELD)
	_row(chest, ChestMenu.IN, Arsenal.BUCKLER).pressed.emit()
	assert_true(_p.off_hand.owned.has(OffHand.Kind.SHIELD), "back on the list")
	chest.close()


func test_the_pause_button_tapped_pauses_and_held_opens_the_page() -> void:
	_pad(JOY_BUTTON_START)
	assert_false(_menu.is_open() or _main.pause_menu.is_open(), "waits for the release")
	_pad(JOY_BUTTON_START, false)
	assert_true(_main.pause_menu.is_open() and not _menu.is_open(), "a tap pauses")
	_pad(JOY_BUTTON_START)
	assert_false(_main.pause_menu.is_open(), "and resumes as before")
	_pad(JOY_BUTTON_START, false)
	assert_false(_main.pause_menu.is_open())
	_pad(JOY_BUTTON_START)
	await _tree.create_timer(CharacterMenu.HOLD_S + 0.2, true).timeout
	assert_true(_menu.is_open() and not _main.pause_menu.is_open(), "held: the character page")
	_pad(JOY_BUTTON_START, false)
	assert_true(_menu.is_open(), "letting go keeps it")
	_pad(JOY_BUTTON_START)
	assert_false(_menu.is_open() or _main.pause_menu.is_open())
