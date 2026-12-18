extends Node
## PM1-02: first-person captures of the hand lantern: the forest road at 21:00 lit and doused, the inn
## common room lit. `python tools/gd.py capture lantern_capture --out captures/pm1/lantern`

const MAIN: String = "res://scenes/main.tscn"
const SETTLE_FRAMES: int = 90

var _out: String = ""
var _main: GameMain
var _shots: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	env.force_state(Enums.Weather.CLEAR, 0)
	Clock.set_hour(21.0)
	await _teleport(Vector3(0.0, 0.0, 400.0))
	await _frames(SETTLE_FRAMES)
	env.snap()
	await _shot("road_2100_lit")
	_main.player.set_lantern_lit(false)
	await _frames(40)
	await _shot("road_2100_doused")
	_main.player.set_lantern_lit(true)
	var inn: Node3D = PlaceLoader.current(get_tree()).place(&"poi_inn")
	var at: Vector3 = inn.global_position + Vector3(-1.0, 0.06 + 0.1, -2.5)
	await _teleport(at, 0.0, at.y)
	_main.player.rotation.y = deg_to_rad(180.0)
	await _frames(SETTLE_FRAMES)
	await _shot("inn_common_room")
	print("[CAPTURE] done shots=%d" % _shots)
	get_tree().quit()


func _teleport(at: Vector3, yaw: float = 0.0, floor_y: float = -1000.0) -> void:
	var gy: float = _main.ground_y(at.x, at.z) if floor_y < -999.0 else floor_y
	_main.player.global_position = Vector3(at.x, gy + 0.3, at.z)
	_main.player.rotation.y = yaw
	_main.player.head.rotation.x = 0.0
	var s: WorldStreamer = _main.streamer
	for i: int in range(600):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	print("[CAPTURE] shot %s %dx%d" % [shot_name, img.get_width(), img.get_height()])
