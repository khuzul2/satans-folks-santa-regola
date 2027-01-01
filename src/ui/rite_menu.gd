class_name RiteMenu
extends CanvasLayer
## "Whose house shall sleep?" (studio/craft/plan.md 1, point 4): the homes the player has been by, as the chest's page shows
## its things, but the world goes on behind it. Made by RiteCircle.

signal chosen(home: StringName)
signal closed

const TITLE_SIZE: int = 40

var root: Control
var box: VBoxContainer
var rows: Dictionary[StringName, Button] = {}
var none_note: Label
var close_button: Button
var _list: VBoxContainer
var _open: bool = false
var _player: Player


func _ready() -> void:
	layer = CharacterMenu.LAYER_PANEL
	box = CarryUi.page(self)
	root = get_child(0) as Control
	CarryUi.label(box, tr(&"RITE_WHOSE_HOUSE"), TITLE_SIZE).theme_type_variation = UiTheme.TITLE_VARIATION
	_list = CarryUi.column(box)
	none_note = CarryUi.label(_list, tr(&"RITE_NO_HOUSE"))
	close_button = CarryUi.button(box, close)
	close_button.text = tr(&"RITE_NOT_NOW")


func is_open() -> bool:
	return _open


func open(homes: Array[StringName], player: Player) -> void:
	_player = player
	for b: Button in rows.values():
		b.get_parent().remove_child(b)
		b.queue_free()
	rows.clear()
	var buttons: Array[Button] = []
	for id: StringName in homes:
		var b: Button = CarryUi.button(_list, _pick.bind(id))
		b.text = tr(Rites.home_name_key(id))
		rows[id] = b
		buttons.append(b)
	none_note.visible = homes.is_empty()
	_open = true
	root.visible = true
	CarryUi.fit(box)
	CarryUi.rescale(root)
	CarryUi.chain(buttons, close_button)
	if player != null:
		player.input.capture_mouse(false)
	var first: Button = buttons[0] if not buttons.is_empty() else close_button
	var scroll: ScrollContainer = _list.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0
	first.grab_focus()
	_show_first.call_deferred(scroll, first)


## The rows have their places only after the page is laid out: then the focused one is brought into view.
func _show_first(scroll: ScrollContainer, first: Button) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if _open and is_instance_valid(first) and scroll.is_ancestor_of(first):
		scroll.scroll_vertical = 0
		scroll.ensure_control_visible(first)


func close() -> void:
	if not _open:
		return
	_open = false
	root.visible = false
	if _player != null and is_instance_valid(_player):
		_player.input.capture_mouse(true)
	closed.emit()


func _pick(home: StringName) -> void:
	chosen.emit(home)
	close()


## Read in _input while open, so that Esc never reaches the pause menu.
func _input(event: InputEvent) -> void:
	if not _open:
		return
	if CarryUi.pad(event, self):
		close()
	elif event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		close()
