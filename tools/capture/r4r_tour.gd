extends Node
## PM1-R4-R: camera tour of the REAL game with per-camera weather. `python tools/gd.py capture r4r_tour --out <dir> --cameras=res://tools/capture/r4r_cams.json [--only=a,b] [--skyref]`
## Camera fields: name, agl (optional: eye height above terrain; look_at.y then also relative to terrain), hour, fov, position, look_at, weather (clear|fog|rain|storm), wetness (0..1, rain only, pinned after the snap), frames (extra settle frames).
## Prints "[SHOT] cam=.. draws=.. prims=.." (peak over 36 frames, shadow passes included) and saves <cam>.png. Writes report.json. --skyref also saves <cam>_sky.png with everything but the sky hidden (hills against sky).

const MAIN: String = "res://scenes/main.tscn"
const SETTLE_FRAMES: int = 60
const MEASURE: int = 36

var _out: String = ""
var _cams_path: String = ""
var _only: PackedStringArray = PackedStringArray()
var _main: GameMain
var _cam: Camera3D
var _peak_all: int = 0
var _nodual: bool = false
var _skyref: bool = false


func _process(_delta: float) -> void:
	_peak_all = maxi(_peak_all, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--cameras="):
			_cams_path = a.substr(10)
		elif a == "--skyref":
			_skyref = true
		elif a == "--nodual":
			_nodual = true
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	if _nodual and LampRegistry.current() != null:
		LampRegistry.current().tuning.lamp_shadow_dual = false
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	for layer: Node in _main.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	add_child(_cam)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_cams_path))
	var cams: Array = parsed
	var rows: Array[Dictionary] = []
	for entry: Variant in cams:
		var c: Dictionary = entry
		var label: String = JsonUtil.get_string(c, "name")
		if not _only.is_empty() and not _only.has(label):
			continue
		Clock.set_hour(JsonUtil.get_float(c, "hour", 12.0))
		var wname: String = JsonUtil.get_string(c, "weather", "clear")
		var wid: int = Enums.Weather.CLEAR
		if wname == "fog":
			wid = Enums.Weather.FOG
		elif wname == "rain":
			wid = Enums.Weather.RAIN
		elif wname == "drizzle":
			wid = Enums.Weather.DRIZZLE
		elif wname == "storm":
			wid = Enums.Weather.STORM
		weather.set("_wetness", 0.0)
		Clock.debug_set_weather(wid)
		env.force_state(wid, 0)
		weather.force_weather(wid)
		_main.player.set_lantern_lit(JsonUtil.get_bool(c, "lantern", false))
		var pos: Array = JsonUtil.get_array(c, "position")
		var look: Array = JsonUtil.get_array(c, "look_at")
		var eye: Vector3 = Vector3(JsonUtil.to_float(pos[0]), JsonUtil.to_float(pos[1]), JsonUtil.to_float(pos[2]))
		var target: Vector3 = Vector3(JsonUtil.to_float(look[0]), JsonUtil.to_float(look[1]), JsonUtil.to_float(look[2]))
		if c.has("agl"):
			# PM1-R5-R: y fields are metres above the terrain at the eye (interiors whose height is not known)
			var gy0: float = _main.ground_y(eye.x, eye.z)
			eye.y = gy0 + JsonUtil.get_float(c, "agl", 1.6)
			target.y = gy0 + target.y
		_peak_all = 0
		await _teleport(eye)
		_cam.fov = JsonUtil.get_float(c, "fov", 70.0)
		_cam.global_position = eye
		_cam.look_at(target, Vector3.UP)
		_cam.current = true
		await _frames(SETTLE_FRAMES + JsonUtil.get_int(c, "frames", 0))
		env.snap()
		weather.snap()
		if c.has("wetness"):
			weather.set("_wetness", JsonUtil.get_float(c, "wetness", 1.0))
			weather.call("_push_wetness")
		for gn: Node in _all(get_tree().root):
			var gfield: GrassField = gn as GrassField
			if gfield != null:
				gfield.update_cells(Vector2(eye.x, eye.z), true)
		await _frames(30)
		var base: Dictionary = await _sample()
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [_out, label])
		if _skyref:
			await _save_sky(label)
		var shadow_lights: int = 0
		var omnis: int = 0
		for ln: Node in _all(get_tree().root):
			var lt: Light3D = ln as Light3D
			if lt != null and lt.is_visible_in_tree() and lt.shadow_enabled and lt.light_energy > 0.0:
				shadow_lights += 1
			if lt is OmniLight3D and lt.is_visible_in_tree() and lt.light_energy > 0.0:
				omnis += 1
		print("[SHOT] cam=%s prims=%d gpu=%.2f draws=%d peak_all=%d shadow_lights=%d omnis=%d" % [label, base["prims"], base["gpu"], base["draws"], _peak_all, shadow_lights, omnis])
		rows.append({"cam": label, "prims": base["prims"], "gpu": base["gpu"], "draws": base["draws"], "peak_all": _peak_all, "shadow_lights": shadow_lights, "omnis": omnis})
	var f: FileAccess = FileAccess.open("%s/report.json" % _out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows": rows}, "  "))
	f.close()
	print("[CAPTURE] done shots=%d" % rows.size())
	get_tree().quit()


func _save_sky(label: String) -> void:
	var hidden: Array[Node3D] = []
	for n: Node in _all(_main):
		var v: Node3D = n as Node3D
		if v != null and v.visible and v is GeometryInstance3D:
			v.visible = false
			hidden.append(v)
	await _frames(8)
	get_viewport().get_texture().get_image().save_png("%s/%s_sky.png" % [_out, label])
	for v: Node3D in hidden:
		v.visible = true


func _sample() -> Dictionary:
	var rid: RID = get_viewport().get_viewport_rid()
	var gpu: float = 0.0
	var draws: int = 0
	var prims: int = 0
	for i: int in range(MEASURE):
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		# the shadow cascades are not all redrawn every frame: the peak over the window is what the walk would see
		draws = maxi(draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims = maxi(prims, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	return {"gpu": gpu / float(MEASURE), "draws": draws, "prims": prims}


func _teleport(eye: Vector3) -> void:
	var gy: float = _main.ground_y(eye.x, eye.z)
	_main.player.global_position = Vector3(eye.x, gy + 0.3, eye.z)
	var s: WorldStreamer = _main.streamer
	for i: int in range(600):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


static func _all(node: Node) -> Array[Node]:
	var out: Array[Node] = [node]
	for c: Node in node.get_children():
		out.append_array(_all(c))
	return out
