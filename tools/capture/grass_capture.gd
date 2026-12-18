extends Node
## PM1-L5: first-person looks at the ground cover in the real game, with GPU time and draw calls of the grass
## (the same view measured with the field shown and hidden). `python tools/gd.py capture grass_capture --out captures/pm1-l5/after`
## Args: --grass=0 (no field at all, the "before" set), --only=name,name  --size=WxH is the window's.

const MAIN: String = "res://scenes/main.tscn"
const SETTLE_FRAMES: int = 90
const MEASURE_FRAMES: int = 40
## name, x, z, yaw (deg, 0 = north, +90 = west), pitch (deg), hour, weather (Enums.Weather), wetness
const SHOTS: Array = [
	["road_2015_z250", 0.0, 250.0, 0.0, -9.0, 20.25, 0, 0.0],
	["road_2015_z300", 0.0, 300.0, 0.0, -9.0, 20.25, 0, 0.0],
	["meadow_noon_low", 133.0, 20.0, 90.0, -3.0, 12.0, 0, 0.0],
	["meadow_noon_high", 133.0, 20.0, 90.0, -28.0, 12.0, 0, 0.0],
	["meadow_dusk_lantern", 133.0, 20.0, 90.0, -10.0, 20.0, 0, 0.0],
	["forest_noon", -88.0, 143.0, 0.0, -12.0, 12.0, 0, 0.0],
	["forest_road_noon", 0.0, 230.0, 0.0, -6.0, 12.0, 0, 0.0],
	["village_walls_noon", 10.0, 70.0, 160.0, -14.0, 12.0, 0, 0.0],
	["village_square_noon", 0.0, 22.0, 0.0, -10.0, 12.0, 0, 0.0],
	["rain_meadow_a", 133.0, 20.0, 90.0, -6.0, 17.0, 2, 1.0],
	["storm_meadow_a", 133.0, 20.0, 90.0, -6.0, 17.0, 3, 1.0],
	["storm_meadow_b", 133.0, 20.0, 90.0, -6.0, 17.0, 3, 1.0],
]

var _out: String = ""
var _grass_on: bool = true
var _only: PackedStringArray = PackedStringArray()
var _main: GameMain
var _shots: int = 0
var _report: Array[Dictionary] = []


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--grass=0":
			_grass_on = false
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	if not _grass_on and env.grass != null:
		env.grass.queue_free()
		env.grass = null
		env.grass_on = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	for entry: Array in SHOTS:
		var shot_name: String = entry[0]
		if not _only.is_empty() and not _only.has(shot_name):
			continue
		var hour: float = entry[5]
		Clock.set_hour(hour)
		var wx: int = entry[6]
		Clock.debug_set_weather(wx as Enums.Weather)
		env.force_state(wx, 0)
		var px: float = entry[1]
		var pz: float = entry[2]
		var yaw: float = entry[3]
		var pitch: float = entry[4]
		await _teleport(Vector3(px, 0.0, pz), yaw)
		weather.set("_wetness", entry[7])
		weather.call("_push_wetness")
		await _frames(SETTLE_FRAMES)
		env.snap()
		await _shot(shot_name, pitch, yaw)
		if shot_name.ends_with("_b"):
			continue
		await _measure(shot_name, env)
	var f: FileAccess = FileAccess.open("%s/report.json" % _out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"shots": _report}, "  "))
	f.close()
	print("[CAPTURE] done shots=%d" % _shots)
	get_tree().quit()


func _measure(shot_name: String, env: WorldEnvironmentController) -> void:
	var rid: RID = get_viewport().get_viewport_rid()
	var with: Dictionary = await _sample(rid)
	var without: Dictionary = with
	if env.grass != null:
		env.grass.visible = false
		without = await _sample(rid)
		env.grass.visible = true
	var g_with: float = with["gpu"]
	var g_without: float = without["gpu"]
	var d_with: int = with["draws"]
	var d_without: int = without["draws"]
	var row: Dictionary = {
		"shot": shot_name, "file": shot_name + ".png",
		"gpu_ms": g_with, "gpu_ms_without_grass": g_without,
		"grass_gpu_ms": g_with - g_without,
		"frame_p95_ms": with["p95"], "draw_calls": d_with, "draw_calls_without_grass": d_without,
		"grass_draw_calls": d_with - d_without,
		"shown_cells": env.grass.shown_cells() if env.grass != null else 0,
	}
	_report.append(row)
	print("[GRASS] %s" % JSON.stringify(row))


func _sample(rid: RID) -> Dictionary:
	var gpu: float = 0.0
	var draws: int = 0
	var frames: Array[float] = []
	for i: int in range(MEASURE_FRAMES):
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		draws = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		frames.append(get_process_delta_time() * 1000.0)
	frames.sort()
	return {"gpu": gpu / float(MEASURE_FRAMES), "draws": draws, "p95": frames[int(float(frames.size()) * 0.95)]}


func _teleport(at: Vector3, yaw_deg: float) -> void:
	var gy: float = _main.ground_y(at.x, at.z)
	_main.player.global_position = Vector3(at.x, gy + 0.3, at.z)
	_main.player.rotation.y = deg_to_rad(yaw_deg)
	_main.player.head.rotation.x = 0.0
	var s: WorldStreamer = _main.streamer
	for i: int in range(600):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _shot(shot_name: String, pitch_deg: float, yaw_deg: float) -> void:
	_main.player.set("_pitch", deg_to_rad(pitch_deg))
	_main.player.head.rotation.x = deg_to_rad(pitch_deg)
	_main.player.rotation.y = deg_to_rad(yaw_deg)
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	_shots += 1
	print("[CAPTURE] shot %s %dx%d" % [shot_name, img.get_width(), img.get_height()])
