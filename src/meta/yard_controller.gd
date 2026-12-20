class_name YardController
extends Node
## Lives inside the combat yard while the player is there (M2-P): the fight chooser (Tab), the controls card (C), a quiet hint
## line, the fights themselves and the clean-up when the yard is left. GameMain adds one under the arena; tests add one by hand.
## When the player dies in the yard the yard is rebuilt after a pause (`restart_requested`).

signal restart_requested
signal fight_started(fight_id: StringName, actors: Array[CombatActor])

const DEATH_PAUSE_S: float = 3.0
const HINT_LAYER: int = 8
const HINT_MARGIN_PX: float = 28.0
const HINT_FONT_SIZE: int = 26
const HINT_COLOR: Color = Color(0.78, 0.73, 0.63, 0.9)

var arena: CombatArena
var pause_menu: PauseMenu
var panel: FightPanel
var card: ControlsCard
var hint_layer: CanvasLayer
var hint: Label
var fight: Array[CombatActor] = []
var last_fight: StringName = &""
var _restart_left_s: float = -1.0


## True from the player's fall until the yard has been rebuilt.
func is_dying() -> bool:
	return _restart_left_s >= 0.0


func setup(p_arena: CombatArena, p_pause_menu: PauseMenu = null) -> void:
	arena = p_arena
	pause_menu = p_pause_menu
	YardFights.give_bandages()


func _ready() -> void:
	FightPanel.ensure_actions()
	panel = FightPanel.new()
	panel.name = "FightPanel"
	add_child(panel)
	panel.fight_chosen.connect(start_fight)
	panel.clear_chosen.connect(clear)
	panel.weapon_chosen.connect(_on_weapon)
	panel.off_hand_chosen.connect(_on_off_hand)
	panel.rest_chosen.connect(rest)
	card = ControlsCard.new()
	card.name = "ControlsCard"
	add_child(card)
	_build_hint()
	Bus.run_ended.connect(_on_run_ended)
	if pause_menu != null:
		pause_menu.opened.connect(_refresh_hint)
		pause_menu.closed.connect(_refresh_hint)
	panel.opened.connect(_refresh_hint)
	panel.closed.connect(_refresh_hint)


func _exit_tree() -> void:
	if Bus.run_ended.is_connected(_on_run_ended):
		Bus.run_ended.disconnect(_on_run_ended)
	if panel != null and panel.is_open():
		panel.close()


func _build_hint() -> void:
	hint_layer = CanvasLayer.new()
	hint_layer.layer = HINT_LAYER
	add_child(hint_layer)
	var root: Control = Control.new()
	UiTheme.fill(root)
	hint_layer.add_child(root)
	hint = Label.new()
	hint.text = tr(&"UI_YARD_HINT") % [_key(FightPanel.ACTION_FIGHTS), _key(FightPanel.ACTION_CONTROLS)]
	hint.add_theme_font_size_override(&"font_size", HINT_FONT_SIZE)
	hint.add_theme_color_override(&"font_color", HINT_COLOR)
	hint.set_anchors_preset(Control.PRESET_TOP_LEFT)             # P2-G: the wound indicator holds the bottom-left corner
	hint.offset_left = HINT_MARGIN_PX
	hint.offset_top = HINT_MARGIN_PX
	root.add_child(hint)


func _key(action: StringName) -> String:
	return ControlsCard.key_text(action)


func _refresh_hint() -> void:
	var menu_open: bool = pause_menu != null and pause_menu.is_open()
	hint_layer.visible = not menu_open and not panel.is_open() and not (card != null and card.is_shown())


func player() -> Player:
	if arena == null or not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player


func _process(delta: float) -> void:
	if hint_layer != null:                       # P2-I: the controls card covers the hint: it waits until the card is put away
		_refresh_hint()
	if _restart_left_s >= 0.0:
		_restart_left_s -= delta
		if _restart_left_s < 0.0:
			restart_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(FightPanel.ACTION_FIGHTS) and not event.is_echo():
		if pause_menu != null and pause_menu.is_open():
			return
		get_viewport().set_input_as_handled()
		open_panel()


func open_panel() -> void:
	if panel.is_open() or (pause_menu != null and pause_menu.is_open()):
		return
	panel.open()


# --- the choices ------------------------------------------------------------------------------------------------------

func start_fight(fight_id: StringName) -> Array[CombatActor]:
	fight = YardFights.start(arena, player(), fight_id)
	last_fight = fight_id
	fight_started.emit(fight_id, fight)
	return fight


func clear() -> void:
	YardFights.clear(arena)
	fight.clear()
	last_fight = &""
	panel.close()


func rest() -> void:
	YardFights.rest(player())
	panel.set_status(tr(&"YARD_RESTED"))


func _winding() -> bool:
	var p: Player = player()
	return p != null and p.ranged != null and p.ranged.locks_switch()


func _on_weapon(index: int) -> void:
	var ok: bool = YardFights.arm_weapon(player(), index)
	panel.set_status(tr(&"YARD_ARMED") if ok else (tr(&"YARD_WINDING") if _winding() else ""))


func _on_off_hand(kind: int) -> void:
	var ok: bool = YardFights.arm_off_hand(player(), kind as OffHand.Kind)
	panel.set_status(tr(&"YARD_ARMED") if ok else (tr(&"YARD_WINDING") if _winding() else tr(&"YARD_TWO_HANDS")))


## Live enemies of the current fight.
func enemies_alive() -> int:
	var n: int = 0
	for a: CombatActor in fight:
		if is_instance_valid(a) and a.body != CombatActor.Body.DEAD:
			n += 1
	return n


func _on_run_ended(cause: Enums.RunEnd) -> void:
	if cause == Enums.RunEnd.DEATH:
		_restart_left_s = DEATH_PAUSE_S
