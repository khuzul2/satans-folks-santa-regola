extends Node
## What faces that move (FaceMoves) cost on a real graphics card, in a normal window in the combat yard (about 2 minutes):
##   python3 tools/capture/face_speed.py            (makes the old body without a face for comparison, runs this, prints the table, cleans up)
## 1, 10 and 30 villagers stand within 6 m of the camera, so that every one shows its detailed body, and play their idle clip. Each crowd is
## measured in three ways, in turn, `--rounds` times: `old` (the body before it had a face), `still` (the new body, its face at rest) and
## `moving` (every face afraid, screaming and blinking all the time: worse than any scene of the game).
## Args: --id=en_folk_priest --old=<res path of the old glb> --size=2560x1440 --frames=300 --warmup=60 --rounds=3 --crowds=1,10,30 --out=<file.json>
## frame: the whole frame; cpu: the render thread's work; gpu: the viewport's render time. Medians in milliseconds.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const CLIPS: String = "res://assets/forged/characters/humanoid_animations.res"
const WAYS: Array[String] = ["old", "still", "moving"]
const PER_ROW: int = 6

var _args: Dictionary[String, String] = {"id": "en_folk_priest", "old": "", "size": "2560x1440", "frames": "300", "warmup": "60", "rounds": "3",
		"crowds": "1,10,30", "out": "user://face_speed.json"}
var _camera: Camera3D
var _crowd: Node3D
var _faces: Array[FaceMoves] = []
var _way: String = ""
var _since: int = 0
var _found: Dictionary[String, Dictionary] = {}        # "<count> <way>" -> what was measured, one value per round


func _ready() -> void:
	for raw: String in OS.get_cmdline_user_args():
		var pair: PackedStringArray = raw.trim_prefix("--").split("=")
		if pair.size() == 2:
			_args[pair[0]] = pair[1]
	_run.call_deferred()


func _run() -> void:
	var xy: PackedStringArray = _args["size"].split("x")
	var window: Window = get_window()
	window.mode = Window.MODE_WINDOWED
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(xy[0].to_int(), xy[1].to_int())
	window.position = Vector2i.ZERO
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Game.new_game(7)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	add_child(arena)
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(12.0)
	var from: Vector3 = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_camera.position = from + Vector3(0.0, 1.6, 0.0)
	add_child(_camera)
	_camera.make_current()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for i: int in range(120):
		await get_tree().process_frame
	for round_: int in range(_args["rounds"].to_int()):
		for count: String in _args["crowds"].split(","):
			for way: String in WAYS:
				if way == "old" and _args["old"].is_empty():
					continue
				await _case(count.to_int(), way, from)
	var out: FileAccess = FileAccess.open(_args["out"], FileAccess.WRITE)
	out.store_string(JSON.stringify({"gpu": RenderingServer.get_video_adapter_name(), "size": _args["size"], "found": _found}, "  "))
	out.close()
	print("[FACE] done ", ProjectSettings.globalize_path(_args["out"]))
	get_tree().quit()


func _case(count: int, way: String, from: Vector3) -> void:
	_crowd = Node3D.new()
	add_child(_crowd)
	_faces.clear()
	_way = way
	var path: String = _args["old"] if way == "old" else "res://assets/forged/characters/{0}/{0}.glb".format([_args["id"]])
	var clips: AnimationLibrary = load(CLIPS) as AnimationLibrary
	for i: int in range(count):
		var host: Node3D = Node3D.new()
		var row: int = floori(float(i) / PER_ROW)
		host.position = from + (Vector3(0.0, 0.0, -1.1) if count == 1 else Vector3((float(i % PER_ROW) - 2.5) * 0.75, 0.0, -2.2 - 0.8 * float(row)))
		_crowd.add_child(host)
		var model: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		host.add_child(model)                      # it looks along +Z, at the camera
		var player: AnimationPlayer = AnimationPlayer.new()
		model.add_child(player)
		player.root_node = player.get_path_to(model)
		player.add_animation_library(&"", clips)
		player.play(&"Idle")
		player.seek(0.37 * float(i), true)
		SkirtBend.mount(host, model)
		var face: FaceMoves = FaceMoves.mount(host, model) if way != "old" else null
		if face != null:
			_faces.append(face)
			if way == "still":
				face.set_process(false)
	_since = 0
	for i: int in range(_args["warmup"].to_int()):
		await get_tree().process_frame
	var rid: RID = get_viewport().get_viewport_rid()
	var frame: PackedFloat64Array = PackedFloat64Array()
	var cpu: PackedFloat64Array = PackedFloat64Array()
	var gpu: PackedFloat64Array = PackedFloat64Array()
	var last: int = Time.get_ticks_usec()
	for i: int in range(_args["frames"].to_int()):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		frame.append(float(now - last) / 1000.0)
		last = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	var key: String = "%d %s" % [count, way]
	if not _found.has(key):
		_found[key] = {"frame": [], "cpu": [], "gpu": [], "triangles": 0, "video_mb": 0.0}
	var medians: Dictionary[String, float] = {"frame": _middle(frame), "cpu": _middle(cpu), "gpu": _middle(gpu)}
	for what: String in medians:
		var rounds: Array = _found[key][what]
		rounds.append(medians[what])
	_found[key]["triangles"] = get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	_found[key]["video_mb"] = snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)
	print("[FACE] %-10s frame %.3f cpu %.3f gpu %.3f ms" % [key, _middle(frame), _middle(cpu), _middle(gpu)])
	if _args.has("picture"):
		get_viewport().get_texture().get_image().save_jpg(_args["picture"].path_join(key.replace(" ", "_") + ".jpg"))
	_crowd.free()


func _process(_delta: float) -> void:
	if _way != "moving":
		return
	_since += 1
	for i: int in range(_faces.size()):
		if is_instance_valid(_faces[i]):
			_faces[i].act(FaceMoves.Move.FEAR, 1.0)
			if (_since + i * 17) % 90 == 0:
				_faces[i].act(FaceMoves.Move.SCREAM, 0.4)


static func _middle(values: PackedFloat64Array) -> float:
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	return snappedf(sorted[floori(sorted.size() * 0.5)], 0.001)
