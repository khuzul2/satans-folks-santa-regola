extends CaptureRunner
## M2-P proof: the pause menu in the valley and in the yard, the fight chooser, Arm yourself, the controls card and each fight just
## after it spawns, at night, from the player's eyes.
## python tools/gd.py capture yard_ui_capture --out C:\dev\sfsr-review\m2p --size=1920x1080

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const PAUSE_MENU: String = "res://scenes/ui/pause_menu.tscn"
const FIGHT_NAMES: Dictionary[StringName, String] = {
	YardFights.FIGHT_DUMMY: "10_dummy", YardFights.FIGHT_VILLAGER: "11_villager", YardFights.FIGHT_VILLAGERS_3: "12_villagers_3",
	YardFights.FIGHT_WATCHMAN: "13_watchman", YardFights.FIGHT_WATCHMEN_2: "14_watchmen_2", YardFights.FIGHT_WOLVES: "15_wolves",
	YardFights.FIGHT_BRAWL: "16_brawl",
}

var _arena: CombatArena
var _yard: YardController
var _menu: PauseMenu
var _player: Player


func _ready() -> void:
	hour = 23.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	_player = _arena.player
	_player.set_look(0.0, 0.0)
	_player.set_lantern_lit(true)
	_player.camera.make_current()
	BloodFx.ensure(world_root)
	_menu = (load(PAUSE_MENU) as PackedScene).instantiate() as PauseMenu
	viewport.add_child(_menu)
	_yard = YardController.new()
	_yard.setup(_arena, _menu)
	_arena.add_child(_yard)
	await _frames(10)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _run_shots() -> void:
	_menu.set_in_yard(false)
	_menu.open()
	await save_shot("01_pause_valley")
	_menu.set_in_yard(true)
	_menu.open()
	_menu.close()
	_menu.open()
	await save_shot("02_pause_yard")
	_menu.close()
	_yard.panel.open()
	await save_shot("03_chooser")
	_yard.panel.arm_button.pressed.emit()
	await save_shot("04_arm_yourself")
	_yard.panel.close()
	await _frames(3)
	_yard.card.set_shown(true)
	await save_shot("05_controls_card")
	_yard.card.set_shown(false)
	for fight: StringName in YardFights.FIGHTS:
		_yard.panel.open()
		_yard.panel.fight_buttons[fight].pressed.emit()
		await _frames(2)
		_face_the_fight()
		await _frames(10)
		await save_shot(FIGHT_NAMES[fight])
	_yard.clear()


func _face_the_fight() -> void:
	var centre: Vector3 = Vector3.ZERO
	var n: int = 0
	for a: CombatActor in _yard.fight:
		centre += a.global_position
		n += 1
	if n == 0:
		return
	centre /= float(n)
	var to: Vector3 = centre - _player.global_position
	_player.set_look(atan2(-to.x, -to.z), -0.12)
