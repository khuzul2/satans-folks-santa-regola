extends Node
## PM1-R4-W: the crossroads ruts at fixed cameras: day 12:00, dusk 19:30, night 21:00 with the lantern, and a high view.
## `python tools/gd.py capture r4w_capture --out <dir> [-- --wet=0.8]`

const MAIN: String = "res://scenes/main.tscn"
const SETTLE_FRAMES: int = 90

var _out: String = ""
var _main: GameMain
var _shots: int = 0
var _wet: float = 0.0     # --wet=0..1: rain, with the ground held at this wetness


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--wet="):
			_wet = a.substr(6).to_float()
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	env.force_state(Enums.Weather.RAIN if _wet > 0.0 else Enums.Weather.CLEAR, 1 if _wet > 0.0 else 0)
	_main.player.set_lantern_lit(false)
	for spec: Array in [["day_1200", 12.0, false], ["dusk_1930", 19.5, false], ["night_2100", 21.0, true]]:
		var hour: float = spec[1]
		Clock.set_hour(hour)
		var lit: bool = spec[2]
		_main.player.set_lantern_lit(lit)
		for v: Array in [["a", Vector2(-3.3, 204.8), -30.0, -14.0], ["b", Vector2(2.5, 208.0), 0.0, -22.0], ["c", Vector2(-9.0, 196.0), -90.0, -12.0]]:
			var at: Vector2 = v[1]
			var yaw: float = v[2]
			var pitch: float = v[3]
			await _teleport(Vector3(at.x, 0.0, at.y))
			await _frames(SETTLE_FRAMES)
			env.snap()
			await _shot("%s_%s" % [spec[0], v[0]], pitch, yaw)
	_main.player.set_lantern_lit(false)
	Clock.set_hour(12.0)
	await _teleport(Vector3(0.0, 0.0, 206.0))
	await _frames(SETTLE_FRAMES)
	env.snap()
	var cam: Camera3D = Camera3D.new()
	add_child(cam)
	var gy: float = _main.ground_y(0.0, 196.0)
	cam.global_position = Vector3(0.0, gy + 22.0, 214.0)
	cam.look_at(Vector3(0.0, gy, 196.0), Vector3.UP)
	cam.make_current()
	await _frames(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/high_1200.png" % _out)
	_shots += 1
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


## Pitch and yaw are pinned right before the grab: stray mouse input must not move the view between shots.
func _shot(shot_name: String, pitch_deg: float = -9.0, yaw_deg: float = 0.0) -> void:
	if _wet > 0.0:
		WorldEnvironmentController.current().set_wetness(_wet)
		await _frames(2)
	_main.player.set("_pitch", deg_to_rad(pitch_deg))
	_main.player.head.rotation.x = deg_to_rad(pitch_deg)
	_main.player.rotation.y = deg_to_rad(yaw_deg)
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	print("[CAPTURE] shot %s %dx%d" % [shot_name, img.get_width(), img.get_height()])
