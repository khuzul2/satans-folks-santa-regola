extends Node
## VIS-10: the places where a lamp shadow is seen, in the real game through the player's own camera (so the hands and the lantern are in the
## picture), with the render cost of each: peak draws and primitives (shadow passes included) and mean GPU time over MEASURE frames.
## `python tools/gd.py capture lamp_shadow_capture --out DIR --fixed-fps=60 [--only=a,b] [--cube]`
## --cube: the lamps cast six-face cube shadows instead of the two paraboloids, as the reference the paraboloid picture is compared with.
## Shot fields (lamp_shadow_cams.json): name, hour, pos (eye) and look as [x, y above ground, z], poi (the frame of that place, as in village_tour),
## fov, lantern, enemy ([x, y, z] in the same frame: a frozen en_watchman facing the eye). Writes report.json.

const MAIN: String = "res://scenes/main.tscn"
const CAMS: String = "res://tools/capture/lamp_shadow_cams.json"
const POIS: String = "res://content_src/world/pois.json"
const SETTLE_FRAMES: int = 90
const ENEMY_FRAMES: int = 45
const MEASURE: int = 36
const PLACED_FRAMES: int = 30          # after the eye is put back, before the sample
const STREAM_FRAMES: int = 600         # the longest wait for the streamer
const EYE_HEIGHT: float = 1.6

var _out: String = ""
var _only: PackedStringArray = PackedStringArray()
var _cube: bool = false
var _main: GameMain
var _field: HeightField
var _pois: Dictionary = {}


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
		elif a == "--cube":
			_cube = true
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	if _cube:
		(load(LampRegistry.TUNING_PATH) as LightTuning).lamp_shadow_dual = false      # before the registry reads it (the resource is cached)
	_field = HeightField.load_default()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS))
	var root_dict: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(root_dict, "pois"):
		var poi: Dictionary = entry
		_pois[JsonUtil.get_string(poi, "id")] = poi
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	for layer: Node in _main.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_main.player.set_physics_process(false)       # the eye stays exactly where the shot puts it
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAMS))
	var shots: Array = list
	var rows: Array[Dictionary] = []
	for item: Variant in shots:
		var shot: Dictionary = item
		var label: String = JsonUtil.get_string(shot, "name")
		if not _only.is_empty() and not _only.has(label):
			continue
		Clock.set_hour(JsonUtil.get_float(shot, "hour", 12.0))
		env.force_state(Enums.Weather.CLEAR, 0)
		weather.force_weather(Enums.Weather.CLEAR)
		_main.player.set_lantern_lit(JsonUtil.get_bool(shot, "lantern", false))
		var eye: Vector3 = _to_world(shot, "pos")
		var target: Vector3 = _to_world(shot, "look")
		await _place(eye, target)
		_main.player.camera.fov = JsonUtil.get_float(shot, "fov", 70.0)
		await _frames(SETTLE_FRAMES)
		var enemy: CombatActor = null
		if shot.has("enemy"):
			enemy = EnemySpawner.spawn(_main, &"en_watchman", _to_world(shot, "enemy"), false, eye)
			await _frames(ENEMY_FRAMES)
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
		env.snap()
		weather.snap()
		await _place(eye, target)
		await _frames(PLACED_FRAMES)
		var row: Dictionary = await _sample()
		row["cam"] = label
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [_out, label])
		print("[SHOT] cam=%s gpu=%.2f draws=%d prims=%d shadow_lamps=%d" % [label, row["gpu"], row["draws"], row["prims"],
				LampRegistry.current().shadow_lamps().size()])
		rows.append(row)
		if enemy != null:
			enemy.queue_free()
	var f: FileAccess = FileAccess.open("%s/report.json" % _out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows": rows}, "  "))
	f.close()
	print("[CAPTURE] done shots=%d" % rows.size())
	get_tree().quit()


func _to_world(shot: Dictionary, key: String) -> Vector3:
	var a: Array = JsonUtil.get_array(shot, key)
	var local: Vector3 = Vector3(JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))
	var id: String = JsonUtil.get_string(shot, "poi")
	if not _pois.has(id):
		return Vector3(local.x, _field.height_at(local.x, local.z) + local.y, local.z)
	var poi: Dictionary = _pois[id]
	var centre: Vector3 = Vector3(JsonUtil.get_float(poi, "x"), 0.0, JsonUtil.get_float(poi, "z"))
	var turned: Vector3 = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))) * Vector3(local.x, 0.0, local.z)
	return Vector3(centre.x + turned.x, _field.height_at(centre.x, centre.z) + local.y, centre.z + turned.z)


func _place(eye: Vector3, target: Vector3) -> void:
	var d: Vector3 = target - eye
	_main.player.global_position = eye - Vector3(0.0, EYE_HEIGHT, 0.0)
	_main.player.velocity = Vector3.ZERO
	_main.player.rotation.y = atan2(-d.x, -d.z)
	_main.player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	var s: WorldStreamer = _main.streamer
	for i: int in range(STREAM_FRAMES):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _sample() -> Dictionary:
	var rid: RID = get_viewport().get_viewport_rid()
	var gpu: float = 0.0
	var draws: int = 0
	var prims: int = 0
	for i: int in range(MEASURE):
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		draws = maxi(draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims = maxi(prims, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	return {"gpu": gpu / float(MEASURE), "draws": draws, "prims": prims}


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame
