class_name CaptureRunner
extends Node
## Base of every capture scene (architecture.md 12.3). Renders into an own SubViewport of exact size, so the
## output does not depend on the desktop size. Subclasses override _build_scene() and _run_shots().
##
## Common args (after `--`): --out=<dir> --size=WxH --frames-warmup=N --hour=H --day=N (the calendar) --shadow=1..6
## --env=0 --fog=0 --msaa=0 --measure=N (--shadow also sets the snow line of that level)
## (--measure: frames timed per shot, default 8; 1 where no graphics card draws and the times mean nothing)
## Output: <out>/<shot>.png and <out>/report.json; the last line printed is "[CAPTURE] done shots=N".

const MEASURE_FRAMES: int = 8
const STAT_W: int = 160
const STAT_H: int = 90

var args: Dictionary = {}
var out_dir: String = ""
var capture_name: String = "capture"
var size: Vector2i = Vector2i(1920, 1080)
var warmup_frames: int = 12
var measure_frames: int = MEASURE_FRAMES
var hour: float = 12.0
var use_env: bool = true
var use_fog: bool = true
var viewport: SubViewport
var world_root: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var environment: Environment
var light: WorldEnvironmentController
var weather: int = Enums.Weather.CLEAR
var shadow_grade: int = 1
var extra_report: Dictionary = {}
var shots: Array[Dictionary] = []
var outputs: Array[String] = []
var failed: bool = false
var _start_msec: int = 0


func _ready() -> void:
	_start_msec = Time.get_ticks_msec()
	_parse_args()
	_open_window()
	_make_viewport()
	_start.call_deferred()


func _start() -> void:
	await get_tree().process_frame
	await _build_scene()
	if not failed:
		await _run_shots()
	_write_report()
	var code: int = 1 if failed else 0
	print("[CAPTURE] done shots=%d" % shots.size())
	get_tree().quit(code)


## Override: add subject, lights, set default camera. Called once, viewport and environment already exist.
func _build_scene() -> void:
	pass


## Override: call capture_shot()/save_shot() for every wanted image.
func _run_shots() -> void:
	pass


# ------------------------------------------------------------------------------------------ arguments
func _parse_args() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if not raw.begins_with("--"):
			continue
		var body: String = raw.substr(2)
		var eq: int = body.find("=")
		if eq < 0:
			args[body] = "true"
		else:
			args[body.substr(0, eq)] = body.substr(eq + 1)
	var script: Script = get_script()
	capture_name = script.resource_path.get_file().get_basename()
	out_dir = arg("out", ProjectSettings.globalize_path("res://captures/" + capture_name))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var size_text: String = arg("size", "%dx%d" % [size.x, size.y])
	var parts: PackedStringArray = size_text.to_lower().split("x")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		size = Vector2i(parts[0].to_int(), parts[1].to_int())
	warmup_frames = arg("frames-warmup", str(warmup_frames)).to_int()
	measure_frames = maxi(arg("measure", str(measure_frames)).to_int(), 1)
	hour = arg("hour", str(hour)).to_float()
	if args.has("day"):
		Game.state.time.day = arg("day").to_int()      # LORE-5: the valley's calendar (run day 0 = 3 October)
	use_env = arg("env", "1") != "0"
	use_fog = arg("fog", "1") != "0"
	var weather_text: String = arg("weather", "clear")
	var weather_names: PackedStringArray = ["clear", "fog", "rain", "storm", "drizzle"]
	var weather_index: int = weather_names.find(weather_text.to_lower())
	if weather_index < 0:
		weather_index = 0
	weather = weather_index
	shadow_grade = clampi(arg("shadow", "1").to_int(), 1, 6)


func arg(key: String, default_value: String = "") -> String:
	if args.has(key):
		var value: String = args[key]
		return value
	return default_value


func fail(message: String) -> void:
	failed = true
	print("[CAPTURE] FAIL ", message)


# ------------------------------------------------------------------------------------------ setup
func _open_window() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var usable: Vector2i = DisplayServer.screen_get_usable_rect().size
	var win_size: Vector2i = Vector2i(mini(size.x, usable.x), mini(size.y, usable.y))
	get_window().size = win_size


func _make_viewport() -> void:
	viewport = SubViewport.new()
	viewport.size = size
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED if arg("msaa", "1") == "0" else Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	world_root = Node3D.new()
	world_root.name = "World"
	viewport.add_child(world_root)
	camera = Camera3D.new()
	camera.name = "CaptureCamera"
	camera.fov = 55.0
	camera.near = 0.05
	camera.far = 400.0
	viewport.add_child(camera)
	camera.current = true
	if use_env:
		light = CaptureLight.install(viewport, use_fog, weather, shadow_grade)
		world_env = light.world_environment
		environment = light.environment
		sun = light.sun
		SnowLine.apply_level(shadow_grade)
		apply_hour(hour)


## The real WorldEnvironmentController at `new_hour` (the Clock is held; no cross-fades).
func apply_hour(new_hour: float) -> void:
	hour = new_hour
	if light != null:
		CaptureLight.apply(light, new_hour)


func point_camera(from: Vector3, target: Vector3, fov_deg: float = -1.0) -> void:
	camera.global_position = from
	camera.look_at(target, Vector3.UP)
	if fov_deg > 0.0:
		camera.fov = fov_deg


## Load res://... as a PackedScene and instance it under world_root (origin). Null and a FAIL line on error.
func instance_subject(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		fail("scene not found: " + path)
		return null
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		fail("not a PackedScene: " + path)
		return null
	var node: Node = packed.instantiate()
	var node3d: Node3D = node as Node3D
	if node3d == null:
		node.queue_free()
		fail("root is not a Node3D: " + path)
		return null
	# World scenes carry their own Environment and Weather; a capture has the real ones (use_env) or none (--env=0).
	for baked_name: String in ["Environment", "Weather"]:
		var baked: Node = node3d.get_node_or_null(baked_name)
		if baked != null and (use_env or baked_name == "Weather"):
			node3d.remove_child(baked)
			baked.free()
	world_root.add_child(node3d)
	return node3d


## World-space bounds of all visible VisualInstance3D below node (needs to be in the tree).
static func subject_aabb(node: Node) -> AABB:
	var box: AABB = AABB()
	var found: bool = false
	var todo: Array[Node] = [node]
	while not todo.is_empty():
		var current: Node = todo.pop_back()
		for child: Node in current.get_children():
			todo.append(child)
		var visual: VisualInstance3D = current as VisualInstance3D
		if visual != null and visual.visible and not (visual is Light3D):
			var world_box: AABB = visual.global_transform * visual.get_aabb()
			if found:
				box = box.merge(world_box)
			else:
				box = world_box
				found = true
	if not found:
		box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	return box


## Frame box from direction (unit vector from the box centre towards the camera).
func frame_box(box: AABB, direction: Vector3, margin: float = 1.15) -> void:
	var radius: float = maxf(box.size.length() * 0.5, 0.05)
	var vfov: float = deg_to_rad(camera.fov)
	var aspect: float = float(size.x) / float(size.y)
	var hfov: float = 2.0 * atan(tan(vfov * 0.5) * aspect)
	var dist: float = radius / sin(minf(vfov, hfov) * 0.5) * margin
	var centre: Vector3 = box.get_center()
	camera.global_position = centre + direction.normalized() * dist
	camera.look_at(centre, Vector3.UP)
	camera.near = maxf(dist * 0.01, 0.02)
	camera.far = maxf(dist * 20.0, 400.0)


# ------------------------------------------------------------------------------------------ shooting
## Warm up, measure, grab the image and record the shot. Saves <shot_name>.png unless save is false.
func capture_image(shot_name: String, warmup: int = -1, save: bool = true) -> Image:
	var frames: int = warmup_frames if warmup < 0 else warmup
	for i: int in range(frames):
		await RenderingServer.frame_post_draw
	var rid: RID = viewport.get_viewport_rid()
	var gpu_sum: float = 0.0
	var gpu_max: float = 0.0
	var cpu_sum: float = 0.0
	var t0: int = Time.get_ticks_usec()
	for i: int in range(measure_frames):
		await RenderingServer.frame_post_draw
		var gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(rid)
		gpu_sum += gpu
		gpu_max = maxf(gpu_max, gpu)
		cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var frame_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(measure_frames)
	var info_visible: int = RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var info_shadow: int = RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	var draws_visible: int = RenderingServer.viewport_get_render_info(rid, info_visible, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var draws_shadow: int = RenderingServer.viewport_get_render_info(rid, info_shadow, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var prims_visible: int = RenderingServer.viewport_get_render_info(rid, info_visible, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var prims_shadow: int = RenderingServer.viewport_get_render_info(rid, info_shadow, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var objects: int = RenderingServer.viewport_get_render_info(rid, info_visible, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	var image: Image = viewport.get_texture().get_image()
	var gpu_avg: float = gpu_sum / float(measure_frames)
	var shot: Dictionary = {
		"name": shot_name,
		"file": "",
		"hour": snappedf(hour, 0.01),
		"gpu_ms": snappedf(gpu_avg, 0.001),
		"gpu_ms_max": snappedf(gpu_max, 0.001),
		"cpu_ms": snappedf(cpu_sum / float(measure_frames), 0.001),
		"frame_ms": snappedf(frame_ms, 0.001),
		"draw_calls": draws_visible + draws_shadow,
		"draw_calls_visible": draws_visible,
		"primitives": prims_visible + prims_shadow,
		"primitives_visible": prims_visible,
		"objects": objects,
	}
	var stats: Dictionary = _image_stats(image)
	var luma_mean: float = stats["mean_luma"]
	shot.merge(stats)
	if save:
		var file_name: String = shot_name + ".png"
		var err: Error = image.save_png(out_dir.path_join(file_name))
		if err != OK:
			fail("could not save " + file_name + ": " + error_string(err))
		else:
			shot["file"] = file_name
			outputs.append(file_name)
	shots.append(shot)
	print("[CAPTURE] shot %s gpu=%.2fms draws=%d tris=%d luma=%.3f" % [shot_name, gpu_avg, draws_visible + draws_shadow, prims_visible + prims_shadow, luma_mean])
	return image


func save_shot(shot_name: String) -> void:
	await capture_image(shot_name)


## Mean display luminance, and the share of crushed blacks and clipped whites (a QA hint, not a verdict).
func _image_stats(image: Image) -> Dictionary:
	var small: Image = image.duplicate()
	small.resize(STAT_W, STAT_H, Image.INTERPOLATE_BILINEAR)
	var total: float = 0.0
	var blacks: int = 0
	var whites: int = 0
	var lumas: PackedFloat32Array = PackedFloat32Array()
	for y: int in range(STAT_H):
		for x: int in range(STAT_W):
			var c: Color = small.get_pixel(x, y)
			var luma: float = c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			total += luma
			lumas.append(luma)
			if luma < 0.02:
				blacks += 1
			if luma > 0.98:
				whites += 1
	var count: float = float(STAT_W * STAT_H)
	lumas.sort()
	return {
		"mean_luma": snappedf(total / count, 0.0001),
		"p10_luma": snappedf(lumas[floori(count * 0.1)], 0.0001),
		"black_fraction": snappedf(float(blacks) / count, 0.0001),
		"white_fraction": snappedf(float(whites) / count, 0.0001),
	}


# ------------------------------------------------------------------------------------------ report
func _write_report() -> void:
	var gpu_total: float = 0.0
	var gpu_peak: float = 0.0
	var draws_peak: int = 0
	var prims_peak: int = 0
	for shot: Dictionary in shots:
		var g: float = shot["gpu_ms"]
		gpu_total += g
		gpu_peak = maxf(gpu_peak, g)
		var d: int = shot["draw_calls"]
		var p: int = shot["primitives"]
		draws_peak = maxi(draws_peak, d)
		prims_peak = maxi(prims_peak, p)
	var version: Dictionary = Engine.get_version_info()
	var report: Dictionary = {
		"tool": capture_name,
		"status": "fail" if failed else "ok",
		"timestamp_utc": Time.get_datetime_string_from_system(true) + "Z",
		"godot": version.get("string", "?"),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"gpu_driver": RenderingServer.get_video_adapter_api_version(),
		"rendering_method": ProjectSettings.get_setting("rendering/renderer/rendering_method", "?"),
		"os": OS.get_name(),
		"cpu": OS.get_processor_name(),
		"size": [size.x, size.y],
		"frames_warmup": warmup_frames,
		"args": args,
		"elapsed_s": snappedf(float(Time.get_ticks_msec() - _start_msec) / 1000.0, 0.01),
		"summary": {
			"shots": shots.size(),
			"gpu_ms_avg": snappedf(gpu_total / maxf(float(shots.size()), 1.0), 0.001),
			"gpu_ms_peak": snappedf(gpu_peak, 0.001),
			"draw_calls_peak": draws_peak,
			"primitives_peak": prims_peak,
		},
		"outputs": outputs,
		"shots": shots,
	}
	report.merge(extra_report)
	var file: FileAccess = FileAccess.open(out_dir.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		failed = true
		print("[CAPTURE] FAIL cannot write report.json")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
