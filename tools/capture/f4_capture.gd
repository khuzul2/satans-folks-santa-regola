extends Node
## PM1-F4: first-person look captures in the real game: forest road z 300..200 at 19:45-20:30 with the lantern, the
## crossroads ruts and the lantern viewmodel by day, the village clear / after rain. `python tools/gd.py capture f4_capture --out captures/pm1-f4/before`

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
	var only_wet: bool = OS.get_cmdline_user_args().has("--only=wet")
	if not only_wet:
		await _main_shots(env)
	await _wet_shots(env)
	print("[CAPTURE] done shots=%d" % _shots)
	get_tree().quit()


## Clear weather with the ground still wet from the rain: wetness 1.0, 0.6 and 0.3 (the dry-out), at dawn and by day.
func _wet_shots(env: WorldEnvironmentController) -> void:
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	for h: float in [9.0, 15.0]:
		Clock.set_hour(h)
		await _teleport(Vector3(0.0, 0.0, 60.0))
		for w: float in [0.0, 0.3, 0.6, 1.0]:
			weather.set("_wetness", w)
			weather.call("_push_wetness")
			await _frames(30)
			await _shot("wet_%02d_%d" % [roundi(h), roundi(w * 100.0)], -14.0)


func _main_shots(env: WorldEnvironmentController) -> void:
	for h: float in [19.75, 20.0, 20.5]:
		Clock.set_hour(h)
		for z: float in [300.0, 250.0, 200.0]:
			await _teleport(Vector3(0.0, 0.0, z))
			await _frames(SETTLE_FRAMES)
			env.snap()
			await _shot("tour_road_%d_%d" % [roundi(h * 100.0), roundi(z)])
	Clock.set_hour(12.0)
	await _teleport(Vector3(0.0, 0.0, 212.0))
	await _frames(SETTLE_FRAMES)
	env.snap()
	await _shot("day_crossroads_ruts", -22.0)
	await _teleport(Vector3(3.0, 0.0, 203.0))
	await _frames(SETTLE_FRAMES)
	await _shot("day_crossroads_ruts2", -30.0, -50.0)
	Clock.set_hour(9.0)
	await _teleport(Vector3(0.0, 0.0, 60.0))
	await _frames(SETTLE_FRAMES)
	env.snap()
	await _shot("day_village_dry")
	Bus.focus_changed.emit(&"PROMPT_SLEEP")
	await _frames(40)
	await _shot("day_prompt")
	Bus.focus_changed.emit(&"")
	env.force_state(Enums.Weather.RAIN, 0)
	await _frames(SETTLE_FRAMES)
	env.snap()
	await _shot("day_village_rain")
	env.force_state(Enums.Weather.CLEAR, 0)
	for i: int in range(6):
		await _frames(SETTLE_FRAMES)
		env.snap()
		await _shot("day_village_after_rain_%d" % i)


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
	_main.player.set("_pitch", deg_to_rad(pitch_deg))
	_main.player.head.rotation.x = deg_to_rad(pitch_deg)
	_main.player.rotation.y = deg_to_rad(yaw_deg)
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	print("[CAPTURE] shot %s %dx%d" % [shot_name, img.get_width(), img.get_height()])
