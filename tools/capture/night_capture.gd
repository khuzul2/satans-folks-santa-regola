extends Node
## The night pictures of MOOD-2, MOOD-3 and VIS-9: fixed views of the REAL game through the player's own camera (so the held
## lantern is in the picture), the same before and after a lamp or night change.
##   python tools/gd.py capture night_capture --out DIR [--only=a,b] [--size=2560x1440] [--gpu]
## --raw: without the black-and-white grade, to read the colours the grade is given.
## --nofilm: without the film pass (its grain moves), to compare two builds' pictures. A view with "open" hides the doors within 6 m.
## --level=0|1|2: the Graphics level Low, High (as without it) or Cinematic.
## --people=<glb>: every villager wears that body (its light sibling and distance as in the game), to measure what new bodies cost.
## Strips: --hours=18.9,19.1 takes each shot once per hour; --frames=8 --every=9 takes that many pictures that many frames apart.
## tools/capture/night_cams.json: `views` (pos, look as [x, height above ground, z], in the frame of `poi` if it has one, `people`
## as [actor id, x, z] in the same frame, `prompt` to keep the interface), `conditions` (hour, weather, wetness, lantern) and
## `shots` as [view, condition]. --gpu: no pictures, the median GPU time of each shot over GPU_ROUNDS rounds.

const MAIN: String = "res://scenes/main.tscn"
const CAMS: String = "res://tools/capture/night_cams.json"      # --cams=NAME reads tools/capture/NAME.json
const POIS: String = "res://content_src/world/pois.json"
const SETTLE_FRAMES: int = 60
const ENEMY_FRAMES: int = 40
const STREAM_FRAMES: int = 600
const GPU_ROUNDS: int = 3
const GPU_FRAMES: int = 40
const EYE_HEIGHT: float = 1.6
const HOLD: StringName = &"night_capture"
const FILM_GROUP: StringName = &"film_pass"

var _out: String = ""
var _cams: String = CAMS
var _only: PackedStringArray = PackedStringArray()
var _size: Vector2i = Vector2i(1600, 900)
var _gpu: bool = false
var _raw: bool = false
var _nofilm: bool = false
var _glb: String = ""
var _hours: PackedStringArray = PackedStringArray()
var _strip: int = 1
var _every: int = 9
var _main: GameMain
var _field: HeightField
var _pois: Dictionary = {}
var _data: Dictionary = {}
var _env: WorldEnvironmentController
var _weather: WeatherSystem
var _count: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--cams="):
			_cams = "res://tools/capture/%s.json" % a.substr(7)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
		elif a.begins_with("--size="):
			var wh: PackedStringArray = a.substr(7).split("x", false)
			_size = Vector2i(wh[0].to_int(), wh[1].to_int())
		elif a.begins_with("--hours="):
			_hours = a.substr(8).split(",", false)
		elif a.begins_with("--frames="):
			_strip = a.substr(9).to_int()
		elif a.begins_with("--every="):
			_every = a.substr(8).to_int()
		elif a == "--raw":
			_raw = true
		elif a.begins_with("--people="):
			_glb = a.substr(9)
		elif a == "--nofilm":
			_nofilm = true
		elif a.begins_with("--level="):
			Settings.graphics_level = a.substr(8).to_int()
		elif a == "--gpu":
			_gpu = true
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	if _nofilm:
		film_off()
	_field = HeightField.load_default()
	_data = JSON.parse_string(FileAccess.get_file_as_string(_cams))
	var root_dict: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS))
	for entry: Variant in JsonUtil.get_array(root_dict, "pois"):
		var poi: Dictionary = entry
		_pois[JsonUtil.get_string(poi, "id")] = poi
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	get_window().size = _size
	get_window().content_scale_size = _size
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	Clock.hold(HOLD, true)
	_env = WorldEnvironmentController.current()
	if _raw:
		_env.mood = _env.mood.duplicate() as MoodTuning
		_env.mood.strength = 0.0
		_env.mood.dark_value = Vector2(-1.0, -0.5)    # no greying of dim warm colours either
		_env.mood.red_deepen = 1.0
	_weather = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	_main.player.set_physics_process(false)       # the eye stays exactly where the shot puts it
	if _gpu:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for pair: Variant in JsonUtil.get_array(_data, "shots"):
		var row: Array = pair
		var view: String = row[0]
		var cond: String = row[1]
		var label: String = "%s__%s" % [view, cond]
		if not _wanted(label):
			continue
		if _hours.is_empty():
			await _shot(label, _entry("views", view), _entry("conditions", cond))
			continue
		for hour: String in _hours:
			var at: Dictionary = _entry("conditions", cond).duplicate()
			at["hour"] = hour.to_float()
			await _shot("%s_h%05.2f" % [label, hour.to_float()], _entry("views", view), at)
	print("[CAPTURE] done shots=%d" % _count)
	get_tree().quit()


## Puts the body mesh of the glb at `path` on every villager.
func _dress(path: String) -> void:
	var root: Node = (load(path) as PackedScene).instantiate()
	var from: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var worn: int = 0
	for node: Node in _main.find_children("*", "CharacterBody3D", true, false):
		var actor: CombatActor = node as CombatActor
		if actor == null or actor.archetype == null or not actor.archetype.id in [&"arch_villager", &"arch_watchman"] \
				or actor.has_node(NodePath(BodyDistance.NODE_NAME)):
			continue
		for found: Node in actor.find_children("*", "MeshInstance3D", true, false):
			var body: MeshInstance3D = found as MeshInstance3D
			if body.skin == null:
				continue
			body.material_override = null
			for s: int in range(body.mesh.get_surface_count()):
				body.set_surface_override_material(s, null)
			body.mesh = from.mesh
			body.skin = from.skin
			BodyDistance.mount(actor, body.get_parent())
			SkirtBend.mount(actor, body.get_parent())
			worn += 1
			break
	root.free()
	print("[CAPTURE] %d villagers wear %s" % [worn, path])


func _wanted(label: String) -> bool:
	if _only.is_empty():
		return true
	for o: String in _only:
		if label.begins_with(o):
			return true
	return false


func _entry(group: String, name: String) -> Dictionary:
	for e: Variant in JsonUtil.get_array(_data, group):
		var d: Dictionary = e
		if JsonUtil.get_string(d, "name") == name:
			return d
	push_error("night_capture: no %s %s" % [group, name])
	return {}


func _ui(on: bool) -> void:
	for n: Node in _main.find_children("*", "CanvasLayer", true, false):
		if not n.is_in_group(FILM_GROUP):
			(n as CanvasLayer).visible = on


## The film pass shows itself again every frame, so hiding it does nothing: it is turned off through the setting. A tool
## run never writes the player's settings file (Settings.save_settings).
static func film_off() -> void:
	Settings.film_grain = 0


func _open_doors(eye: Vector3) -> void:
	for n: Node in _main.find_children("*", "AnimatableBody3D", true, false):
		var door: Door = n as Door
		if door != null and door.global_position.distance_to(eye) < 6.0:
			door.visible = false


func _weather_id(name: String) -> int:
	return JsonUtil.to_int(Enums.Weather.get(name.to_upper(), Enums.Weather.CLEAR))


func _world(view: Dictionary, x: float, y: float, z: float) -> Vector3:
	var id: String = JsonUtil.get_string(view, "poi")
	if not _pois.has(id):
		return Vector3(x, _field.height_at(x, z) + y, z)
	var poi: Dictionary = _pois[id]
	var centre: Vector3 = Vector3(JsonUtil.get_float(poi, "x"), 0.0, JsonUtil.get_float(poi, "z"))
	var turned: Vector3 = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))) * Vector3(x, 0.0, z)
	return Vector3(centre.x + turned.x, _field.height_at(centre.x, centre.z) + y, centre.z + turned.z)


func _point(view: Dictionary, key: String) -> Vector3:
	var a: Array = JsonUtil.get_array(view, key)
	return _world(view, JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))


func _aim(eye: Vector3, target: Vector3) -> void:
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


func _shot(label: String, view: Dictionary, cond: Dictionary) -> void:
	var wid: int = _weather_id(JsonUtil.get_string(cond, "weather", "clear"))
	Clock.set_hour(JsonUtil.get_float(cond, "hour", 23.0))
	_weather.set("_wetness", 0.0)
	_weather.set("_wash", 0.0)      # a rain shot before must not wash this one (absent before MOOD-6: ignored)
	Clock.debug_set_weather(wid)
	_env.force_state(wid, 0)
	_weather.force_weather(wid)
	_main.player.set_lantern_lit(JsonUtil.get_bool(cond, "lantern", false))
	_hide_dark_hands(JsonUtil.get_bool(cond, "lantern", false))
	_ui(view.has("prompt"))
	var eye: Vector3 = _point(view, "pos")
	var target: Vector3 = _point(view, "look")
	await _aim(eye, target)
	_main.player.camera.fov = JsonUtil.get_float(view, "fov", 70.0)
	await _frames(SETTLE_FRAMES)
	var actors: Array[CombatActor] = await _people(view, eye)
	_blood(view)
	if view.has("open"):
		_open_doors(eye)
	_env.snap()
	_weather.snap()
	if OS.get_cmdline_user_args().has("--nodrops"):   # the ground without the falling rain (to judge the ground, or a mark in front of it)
		for field: String in ["_rain", "_splash"]:
			var drops: GPUParticles3D = _weather.get(field)
			drops.layers = 0
	if cond.has("wetness"):
		_weather.set("_wetness", JsonUtil.get_float(cond, "wetness", 1.0))
		_weather.call("_push_wetness")
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		(gn as GrassField).update_cells(Vector2(eye.x, eye.z), true)
	await _aim(eye, target)
	await _frames(SETTLE_FRAMES)
	if not _glb.is_empty():      # (now: the village makes its bodies when the hour is set)
		_dress(_glb)
		await _frames(SETTLE_FRAMES)
	if _gpu:
		await _measure(label)
	else:
		for i: int in range(_strip):
			if i > 0:
				await _frames(_every)
			await RenderingServer.frame_post_draw
			var file: String = label if _strip == 1 else "%s_f%02d" % [label, i]
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, file])
		print("[SHOT] %s shadow_lamps=%d" % [label, LampRegistry.current().shadow_lamps().size()])
	_count += 1
	if view.has("blood"):
		BloodFx.ensure(_main.world).clear_decals()
		BloodFx.ensure(_main.world).rain_override = -1.0
	for a: CombatActor in actors:
		a.free()


## `blood` in a view: [x, z] of a half-dried pool with a few splashes round it, in the view's frame.
func _blood(view: Dictionary) -> void:
	if not view.has("blood"):
		return
	var at: Array = JsonUtil.get_array(view, "blood")
	var x: float = JsonUtil.to_float(at[0])
	var z: float = JsonUtil.to_float(at[1])
	var fx: BloodFx = BloodFx.ensure(_main.world)
	fx.clear_decals()
	fx.rain_override = 0.0       # the picture is of blood on wet ground, not of rain taking it away
	fx.place_pool(_world(view, x, 0.0, z), 0.55)
	for i: int in range(14):
		var p: Vector3 = _world(view, x + cos(float(i) * 2.4) * (0.4 + 0.11 * float(i)), 0.0, z + sin(float(i) * 2.4) * (0.3 + 0.09 * float(i)))
		fx.place_decal(p, Vector3.UP, 0.18 + 0.02 * float(i % 5))
	fx.simulate(30.0)


func _measure(label: String) -> void:
	var rid: RID = get_viewport().get_viewport_rid()
	var samples: Array[float] = []
	for r: int in GPU_ROUNDS:
		await _frames(12)
		for i: int in range(GPU_FRAMES):
			await RenderingServer.frame_post_draw
			samples.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	samples.sort()
	print("[GPU] %s median_ms=%.3f size=%s" % [label, samples[samples.size() / 2], str(get_viewport().get_texture().get_size())])
	# what the frame draws and what the video memory holds, shadow passes included
	print("[MEM] %s primitives=%d draws=%d video_mb=%.1f texture_mb=%.1f" % [label,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0,
			float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0])


## Frozen bodies where the view lists them, turned to the eye.
func _people(view: Dictionary, eye: Vector3) -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	if not view.has("people"):
		return out
	var rows: Array = JsonUtil.get_array(view, "people")
	for i: int in range(rows.size()):
		var row: Array = rows[i]
		var at: Vector3 = _world(view, JsonUtil.to_float(row[1]), JsonUtil.to_float(row[3]) if row.size() > 3 else 0.05, JsonUtil.to_float(row[2]))
		var a: CombatActor = EnemySpawner.spawn(_main.world, StringName(str(row[0])), at, false, eye, 0)
		out.append(a)
	await _frames(ENEMY_FRAMES)
	for a: CombatActor in out:
		a.process_mode = Node.PROCESS_MODE_DISABLED
	return out


## The eye is held by stopping the player's physics, which also stops the hands following the lantern down as they do in
## play. A shot without the lantern therefore shows no arms.
func _hide_dark_hands(lit: bool) -> void:
	for n: Node in _main.player.find_children("*", "FpArms", true, false):
		(n as FpArms).visible = lit


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame
