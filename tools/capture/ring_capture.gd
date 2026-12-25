extends Node
## P3-100: the action ring in the running game, one picture for each use: a lock picked in the inn, a bandage on the
## road at night, the crossbow winding. The real player is fed commands; the pictures are taken while the key is down.
## `python tools/gd.py capture ring_capture --out DIR`

const MAIN: String = "res://scenes/main.tscn"
const SIZE: Vector2i = Vector2i(1600, 900)
const UY: float = 3.0                          # the inn's upper floor
const ROAD_XZ: Vector2 = Vector2(0.0, 400.0)     # the forest road
const CROSSBOW: StringName = &"wpn_crossbow"

var _out: String = ""
var _main: GameMain
var _shots: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	get_window().size = SIZE
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var p: Player = _main.player
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	env.force_state(Enums.Weather.CLEAR, 0)
	p.set_lantern_lit(true)
	p.feed(PlayerCommand.new())

	var inn: Node3D = PlaceLoader.current(get_tree()).place(&"poi_inn")
	await _settle(21.9, inn.to_global(Vector3(1.0, UY, -4.45)), env)
	var door: Door = inn.get_node("Doors/RoomDoor") as Door
	door.set_state(Enums.DoorState.LOCKED)
	await _frames(60)
	_face(inn.to_global(Vector3(1.0, UY + 1.3, -6.0)))
	await _frames(30)
	_hold(InputActions.INTERACT)
	await _frames(258)
	await _shot("pick")
	p.feed(PlayerCommand.new())

	await _settle(21.0, Vector3(ROAD_XZ.x, _main.ground_y(ROAD_XZ.x, ROAD_XZ.y) + 0.2, ROAD_XZ.y), env)
	p.set_look(0.0, 0.0)
	Game.state.player.bandage_charge = 3
	p.wounds._set_points(3)
	await _frames(240)                         # the flare of the wound goes by
	_hold(InputActions.BANDAGE)
	await _frames(75)
	await _shot("bandage")
	p.feed(PlayerCommand.new())

	p.wounds._set_points(0)
	Game.add_item(&"itm_bolt", 6)
	var loadout: Array[WeaponDef] = [Content.get_def(CROSSBOW) as WeaponDef]
	p.combat.set_loadout(loadout)
	await _frames(240)
	_hold(InputActions.ATTACK)
	await _frames(75)
	await _shot("crank")
	print("[CAPTURE] done shots=%d" % _shots)
	get_tree().quit()


func _hold(action: StringName) -> void:
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [action], [action]))


func _face(target: Vector3) -> void:
	var p: Player = _main.player
	var d: Vector3 = target - p.camera.global_position
	p.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


func _settle(hour: float, feet: Vector3, env: WorldEnvironmentController) -> void:
	Clock.set_hour(hour)
	_main.player.global_position = feet + Vector3(0.0, 0.1, 0.0)
	await _frames(60)                          # the streamer has to notice the move first
	for i: int in range(600):
		if _main.streamer.is_settled():
			break
		await get_tree().physics_frame
	await _frames(120)
	env.snap()


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	var ring: ActionRing = _main.get_node("Hud/ActionRing") as ActionRing
	print("[CAPTURE] shot %s %dx%d ring=%s '%s' %s" % [shot_name, img.get_width(), img.get_height(), ring.is_showing(),
			ring.line, ring.seconds_text()])
