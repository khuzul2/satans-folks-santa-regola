extends Node
## The village houses (MOOD-7): fixed views of the REAL game through the player's own camera, the same before and after a change.
##   python tools/gd.py capture house_capture --out DIR [--only=square,lane__noon] [--size=2560x1440] [--gpu] [--cams=cross_yard_cams.json]
## --level=0..2 is the player's Graphics level (Low, High, Cinematic). --shadow=N starts the run at that Shadow level (the hides in the square, MOOD-8).
## Every view of tools/capture/house_cams.json is taken in every condition (`--only` keeps the shots whose name starts so).
## A view may name pieces that are not in the game yet: "props": [[id, x, z, yaw], ...] puts assets/forged/props/<id>.glb on the ground for that shot.
## Each shot prints its peak draw calls and triangles, shadow passes included. --gpu saves no picture: it prints the median
## GPU time instead, with the spread (10th to 90th percentile), because the PC is shared.

const MAIN: String = "res://scenes/main.tscn"
const CAMS_DIR: String = "res://tools/capture/"
const POIS: String = "res://content_src/world/pois.json"
const SETTLE_FRAMES: int = 60
const COUNT_FRAMES: int = 36
const STREAM_FRAMES: int = 600
const GPU_FRAMES: int = 120
const EYE_HEIGHT: float = 1.6
const HOLD: StringName = &"house_capture"
const FILM_GROUP: StringName = &"film_pass"

var _out: String = ""
var _only: PackedStringArray = PackedStringArray()
var _size: Vector2i = Vector2i(1600, 900)
var _gpu: bool = false
var _cams: String = "house_cams.json"
var _shadow: int = -1
var _main: GameMain
var _field: HeightField
var _pois: Dictionary = {}
var _env: WorldEnvironmentController
var _weather: WeatherSystem


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
		elif a.begins_with("--size="):
			var wh: PackedStringArray = a.substr(7).split("x", false)
			_size = Vector2i(wh[0].to_int(), wh[1].to_int())
		elif a.begins_with("--cams="):
			_cams = a.substr(7)
		elif a.begins_with("--shadow="):
			_shadow = a.substr(9).to_int()
		elif a.begins_with("--level="):
			Settings.graphics_level = a.substr(8).to_int()
		elif a == "--gpu":
			_gpu = true
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_field = HeightField.load_default()
	var cams: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMS_DIR + _cams))
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS))
	for entry: Variant in JsonUtil.get_array(places, "pois"):
		var poi: Dictionary = entry
		_pois[JsonUtil.get_string(poi, "id")] = poi
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	if _shadow >= 0:
		Soul.debug_set_shadow(_shadow)
		Game.state.run.flags.erase(HideFrames.FLAG)       # as a run that began at this level
		for hides: Node in _main.find_children("*", "HideFrames", true, false):
			(hides as HideFrames).refresh()
	get_window().size = _size
	# a window bigger than the screen is rescaled by the desktop: draw at the asked size whatever the window gets
	get_window().content_scale_size = _size
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	Clock.hold(HOLD, true)
	_env = WorldEnvironmentController.current()
	_weather = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	_main.player.set_physics_process(false)       # the eye stays exactly where the shot puts it
	for n: Node in _main.find_children("*", "CanvasLayer", true, false):
		if not n.is_in_group(FILM_GROUP):
			(n as CanvasLayer).visible = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var count: int = 0
	for v: Variant in JsonUtil.get_array(cams, "views"):
		var view: Dictionary = v
		for c: Variant in JsonUtil.get_array(cams, "conditions"):
			var cond: Dictionary = c
			var label: String = "%s__%s" % [JsonUtil.get_string(view, "name"), JsonUtil.get_string(cond, "name")]
			if _wanted(label):
				await _shot(label, view, cond)
				count += 1
	print("[CAPTURE] done shots=%d" % count)
	get_tree().quit()


func _wanted(label: String) -> bool:
	for o: String in _only:
		if label.begins_with(o):
			return true
	return _only.is_empty()


func _point(view: Dictionary, key: String) -> Vector3:
	var a: Array = JsonUtil.get_array(view, key)
	var at: Vector3 = Vector3(JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))
	var id: String = JsonUtil.get_string(view, "poi")
	if not _pois.has(id):
		return Vector3(at.x, _field.height_at(at.x, at.z) + at.y, at.z)
	var poi: Dictionary = _pois[id]
	var centre: Vector2 = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
	var turned: Vector3 = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))) * Vector3(at.x, 0.0, at.z)
	return Vector3(centre.x + turned.x, _field.height_at(centre.x, centre.y) + at.y, centre.y + turned.z)


func _aim(eye: Vector3, target: Vector3) -> void:
	var d: Vector3 = target - eye
	_main.player.global_position = eye - Vector3(0.0, EYE_HEIGHT, 0.0)
	_main.player.velocity = Vector3.ZERO
	_main.player.rotation.y = atan2(-d.x, -d.z)
	_main.player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	for i: int in range(STREAM_FRAMES):
		if _main.streamer.is_settled():
			break
		await get_tree().physics_frame


func _shot(label: String, view: Dictionary, cond: Dictionary) -> void:
	var names: Dictionary = {"fog": Enums.Weather.FOG, "rain": Enums.Weather.RAIN}
	var wid: int = JsonUtil.to_int(names.get(JsonUtil.get_string(cond, "weather"), Enums.Weather.CLEAR))
	MoonRules.forced = 1 if JsonUtil.get_bool(cond, "moon", false) else 0   # the pictures never depend on the calendar
	BurialRules.forced = 1 if JsonUtil.get_bool(cond, "burial", false) else 0
	Clock.set_hour(JsonUtil.get_float(cond, "hour", 12.0))
	_weather.set("_wetness", 0.0)
	Clock.debug_set_weather(wid)
	_env.force_state(wid, 0)
	_weather.force_weather(wid)
	_main.player.set_lantern_lit(JsonUtil.get_bool(cond, "lantern", false))
	var eye: Vector3 = _point(view, "pos")
	var target: Vector3 = _point(view, "look")
	await _aim(eye, target)
	_main.player.camera.fov = JsonUtil.get_float(view, "fov", 70.0)
	await _frames(SETTLE_FRAMES)
	_env.snap()
	_weather.snap()
	if cond.has("wetness"):
		_weather.set("_wetness", JsonUtil.get_float(cond, "wetness", 1.0))
		_weather.call("_push_wetness")
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		(gn as GrassField).update_cells(Vector2(eye.x, eye.z), true)
	var props: Node3D = _show_props(view)
	await _aim(eye, target)
	await _frames(SETTLE_FRAMES)
	var rid: RID = get_viewport().get_viewport_rid()
	var draws: int = 0
	var prims: int = 0
	var times: Array[float] = []
	for i: int in range(GPU_FRAMES if _gpu else COUNT_FRAMES):
		await RenderingServer.frame_post_draw
		times.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		# the shadow cascades are not all redrawn every frame: the peak is what a walk would see
		draws = maxi(draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims = maxi(prims, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	times.sort()
	var n: int = times.size()
	print("[HOUSE] %s draws=%d prims=%d gpu_ms=%.3f p10=%.3f p90=%.3f size=%s" % [label, draws, prims, times[n / 2], times[n / 10],
			times[n * 9 / 10], str(get_viewport().get_texture().get_size())])
	if not _gpu:
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, label])
	props.queue_free()


func _show_props(view: Dictionary) -> Node3D:
	var root: Node3D = Node3D.new()
	_main.add_child(root)
	for entry: Variant in JsonUtil.get_array(view, "props"):
		var row: Array = entry
		var piece: Node3D = (load("res://assets/forged/props/%s.glb" % str(row[0])) as PackedScene).instantiate() as Node3D
		var x: float = JsonUtil.to_float(row[1])
		var z: float = JsonUtil.to_float(row[2])
		root.add_child(piece)
		piece.global_position = Vector3(x, _field.height_at(x, z), z)
		piece.rotation_degrees.y = JsonUtil.to_float(row[3])
	return root


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame
