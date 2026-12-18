extends Node
## PM1-01: captures of the game shell (scenes/main.tscn) as the player sees it: the road at 18:40, the
## interact prompt at the bed, the pause menu and its settings page, the dream placeholder.
## `python tools/gd.py capture shell_capture --out captures/pm1/shell`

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
	env.force_state(Enums.Weather.CLEAR, 0)    # the random opening weather must not decide the picture
	Clock.set_hour(18.0 + 40.0 / 60.0)
	await _frames(SETTLE_FRAMES)
	env.snap()
	await _frames(10)
	await _shot("road_1840")
	Clock.set_hour(12.0)
	await _teleport(Vector3(0.0, 0.0, 30.0), 0.0)
	await _frames(SETTLE_FRAMES)
	await _shot("square_noon")
	Clock.set_hour(18.0 + 40.0 / 60.0)
	# The bed, seen from five metres: the prompt.
	await _teleport(Vector3(18.0, 0.0, 94.5), 0.0)
	_aim_at(_main.sleep_spot.global_position)
	await _frames(SETTLE_FRAMES)
	await _shot("prompt_at_bed")
	_main.pause_menu.open()
	await _frames(20)
	await _shot("pause_menu")
	_main.pause_menu._show_settings()
	await _frames(10)
	await _shot("pause_settings")
	_main.pause_menu.close()
	_main.sleep_spot.interactable.trigger(_main.player)
	await _frames(420)
	await _shot("dream_placeholder")
	print("[CAPTURE] done shots=%d" % _shots)
	get_tree().quit()


func _teleport(at: Vector3, yaw: float) -> void:
	_main.player.global_position = Vector3(at.x, _main.ground_y(at.x, at.z) + 0.3, at.z)
	_main.player.rotation.y = yaw
	_main.player.head.rotation.x = 0.0
	var s: WorldStreamer = _main.streamer
	for i: int in range(600):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _aim_at(target: Vector3) -> void:
	var d: Vector3 = target - _main.player.camera.global_position
	_main.player.rotation.y = atan2(-d.x, -d.z)
	_main.player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	print("[CAPTURE] shot %s %dx%d" % [shot_name, img.get_width(), img.get_height()])
