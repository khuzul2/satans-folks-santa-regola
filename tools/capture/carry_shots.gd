extends Node
## Pictures of the character page and the chest on a stand-in for the game (no valley). Needs a renderer:
##   godot --path . res://tools/capture/carry_shots.tscn -- --out=<folder>

var _out: String = "user://carry"
var _main: GameMain
var _menu: CharacterMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	RenderingServer.set_default_clear_color(Color(0.11, 0.09, 0.07))
	Game.new_game(1)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	p.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(p)
	p.visible = false
	_main = GameMain.new()
	_main.player = p
	_main.is_ready_to_play = true
	_main.visit = DreamVisit.new()
	_main.pause_menu = PauseMenu.new()
	add_child(_main.pause_menu)
	_menu = CharacterMenu.new()
	_menu.main = _main
	add_child(_menu)
	await _run()
	get_tree().quit()


func _shot(name_of: String) -> void:
	for i: int in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path: String = _out.path_join(name_of + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("[CARRY] %s" % path.get_file())


func _page(name_of: String, select: StringName = &"") -> void:
	_menu.open()
	if select != &"":
		var row: Button = _menu.item_rows[select]
		row.grab_focus()
	await _shot(name_of)
	_menu.close()
	get_tree().paused = false


func _run() -> void:
	await _page("page_empty")
	for id: StringName in [&"wpn_knife", &"wpn_sword", &"wpn_bow", Arsenal.BUCKLER]:
		Game.add_item(id, 1)
	var things: Dictionary[StringName, int] = {&"itm_arrow": 14, &"itm_hood": 1, &"itm_gloves": 1, &"itm_garlic": 2, &"itm_cloth": 1,
			&"itm_baron_letter": 1, &"alc_wine": 3, &"itm_filings": 4, &"itm_throwing_knife": 5, &"itm_bolt": 6}
	for id: StringName in things:
		Game.add_item(id, things[id])
	Game.state.player.equipped[&"head"] = &"itm_hood"
	Game.set_blood(0.4)
	Arsenal.arm(_main.player)
	await _page("page_full")
	await _page("page_selected", &"itm_hood")
	await _page("page_selected_letter", &"itm_baron_letter")
	UiTheme.user_scale = 2.0
	await _page("page_full_largest_text", &"itm_hood")
	UiTheme.user_scale = 1.0
	var chest: StringName = &"container_inn_chest"
	ChestRules.put(chest, ChestRules.PENNIES, 7)
	ChestRules.put(chest, &"itm_arrow", 9)
	ChestRules.put(chest, &"itm_garlic", 1)
	ChestRules.put(chest, &"wpn_sword", 1)
	ChestRules.put(chest, &"alc_wine", 2)
	_menu.chest_menu.open(chest)
	await _shot("chest_open")
	UiTheme.user_scale = 2.0
	_menu.chest_menu.close()
	_menu.chest_menu.open(chest)
	await _shot("chest_open_largest_text")
