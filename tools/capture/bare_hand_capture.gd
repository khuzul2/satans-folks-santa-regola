extends CaptureRunner
## The free hand with no weapon drawn, in the village square: the lantern held by day and by night, being lowered, and with the sword beside it for comparison.
## `python tools/gd.py capture bare_hand_capture --out <dir> --size=1280x720`

const DT: float = 1.0 / 60.0
const WORLD_SCENE: String = "res://scenes/world/slice_world_static.tscn"

var _p: Player
var _field: HeightField


func _build_scene() -> void:
	Game.new_game(7)
	_field = HeightField.load_default()
	instance_subject(WORLD_SCENE)
	_p = (load(CombatArena.PLAYER_SCENE) as PackedScene).instantiate() as Player
	world_root.add_child(_p)
	_p.set_physics_process(false)
	_p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_p.global_position = Vector3(3.0, _field.height_at(3.0, 14.0) + 0.05, 14.0)
	_p.set_look(0.0, -0.08)
	_p.camera.make_current()


func _tick(n: int) -> void:
	for i: int in range(n):
		_p.feed(PlayerCommand.new())
		_p._physics_process(DT)
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	_p.camera.make_current()
	var img: Image = await capture_image(shot_name, 2, false)
	if img.save_png(out_dir.path_join(shot_name + ".png")) != OK:
		fail("could not save " + shot_name)
	else:
		outputs.append(shot_name + ".png")


func _run_shots() -> void:
	for cond: Array in [["day", 12.0], ["night", 23.0]]:
		var label: String = cond[0]
		var at_hour: float = cond[1]
		Clock.set_hour(at_hour)
		apply_hour(at_hour)
		_p.combat.set_loadout([])
		_p.set_lantern_lit(true)
		await _tick(90)
		await _shot(label + "_bare_lit")
		_p.set_lantern_lit(false)
		await _tick(6)
		await _shot(label + "_bare_lowering")
		await _tick(60)
		await _shot(label + "_bare_dark")
		_p.set_lantern_lit(true)
		await _tick(60)
		_p.combat.set_loadout(CombatArena.loadout(), 4)
		await _tick(60)
		await _shot(label + "_sword")
