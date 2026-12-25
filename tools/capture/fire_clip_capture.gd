extends Node
## One clip of MOOD-17 "living fire" as numbered PNG frames of the REAL game through the player's own camera, at a fixed
## frame step, so that the clip is smooth however slowly the frames are saved. Views in fire_clips.json; fire_clips.py
## runs one view at a time and encodes the frames. Needs nothing MOOD-17 added: it also films a tree without it.
##   godot --path . --fixed-fps 30 res://tools/capture/fire_clip_capture.tscn -- --out=DIR --only=candle --flame-live
## --size=WxH (1920x1080) and --fps=N (30, the same number as --fixed-fps) for a smaller first look. With --fixed-fps a
## frame is a frame however long it takes to draw, so a slow (software) renderer gives the same clip.
## --flame-live wakes the flames, which rest in every other capture. --stills: one picture of every view named by --only
## (comma separated; all without it), to check the cameras. --seconds=N shortens or lengthens a clip.
## A view with pos_to is walked there by the game's own player, head motion and all.

const MAIN: String = "res://scenes/main.tscn"
const CLIPS: String = "res://tools/capture/fire_clips.json"
const POIS: String = "res://content_src/world/pois.json"
const SETTLE_FRAMES: int = 60
const WARM_UP_FRAMES: int = 150       # embers, smoke and torch particles are in full swing after it
const ACTOR_FRAMES: int = 40
const STREAM_FRAMES: int = 600
const EYE_HEIGHT: float = 1.6
const PRE_WALK_S: float = 1.5         # a walk is under way when the clip starts
const HOLD: StringName = &"fire_clip_capture"
const RAW: String = "frames.rgb"      # fire_clips.py reads it
const FILM_GROUP: StringName = &"film_pass"

var _out: String = ""
var _only: PackedStringArray = PackedStringArray()
var _stills: bool = false
var _raw: bool = false
var _seconds: float = 0.0
var _size: Vector2i = Vector2i(1920, 1080)
var _fps: int = 30
var _actors: Array[CombatActor] = []
var _main: GameMain
var _field: HeightField
var _pois: Dictionary = {}


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
		elif a.begins_with("--size="):
			var wh: PackedStringArray = a.substr(7).split("x", false)
			_size = Vector2i(wh[0].to_int(), wh[1].to_int())
		elif a.begins_with("--fps="):
			_fps = a.substr(6).to_int()
		elif a == "--stills":
			_stills = true
		elif a == "--raw":
			_raw = true
		elif a.begins_with("--seconds="):
			_seconds = a.substr(10).to_float()
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_field = HeightField.load_default()
	var root_dict: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS))
	for entry: Variant in JsonUtil.get_array(root_dict, "pois"):
		var poi: Dictionary = entry
		_pois[JsonUtil.get_string(poi, "id")] = poi
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CLIPS))
	var views: Array[Dictionary] = []
	for e: Variant in JsonUtil.get_array(data, "clips"):
		var d: Dictionary = e
		if _only.is_empty() or _only.has(JsonUtil.get_string(d, "name")):
			views.append(d)
	if views.is_empty() or (not _stills and views.size() != 1):
		push_error("fire_clip_capture: name one clip with --only, or take --stills")
		get_tree().quit(1)
		return
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	get_window().size = _size
	get_window().content_scale_size = _size
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	Clock.hold(HOLD, true)
	for view: Dictionary in views:
		await _film(view)
	print("[CAPTURE] done clips=%d" % views.size())
	get_tree().quit()


func _film(view: Dictionary) -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	var weather: WeatherSystem = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	var player: Player = _main.player
	for old: CombatActor in _actors:
		old.free()
	_actors.clear()
	player.set_physics_process(false)      # the eye is where the clip puts it
	Clock.set_hour(JsonUtil.get_float(view, "hour", 22.0))
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	env.force_state(Enums.Weather.CLEAR, 0)
	weather.force_weather(Enums.Weather.CLEAR)
	var light: String = JsonUtil.get_string(view, "light", "none")
	_hold(light)
	for n: Node in _main.find_children("*", "CanvasLayer", true, false):
		if not n.is_in_group(FILM_GROUP):
			(n as CanvasLayer).visible = false
	var eye: Vector3 = _point(view, "pos")
	var look: Vector3 = _point(view, "look")
	var eye_to: Vector3 = _point(view, "pos_to") if view.has("pos_to") else eye
	await _aim(eye, look)
	player.camera.fov = JsonUtil.get_float(view, "fov", 70.0)
	await _frames(SETTLE_FRAMES)
	await _people(view, eye)
	env.snap()
	weather.snap()
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		(gn as GrassField).update_cells(Vector2(eye.x, eye.z), true)
	await _aim(eye, look)
	await _frames(WARM_UP_FRAMES)
	var clip: String = JsonUtil.get_string(view, "name")
	if _stills:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, clip])
		print("[SHOT] %s" % clip)
		return
	var seconds: float = _seconds if _seconds > 0.0 else JsonUtil.get_float(view, "seconds", 9.0)
	var count: int = roundi(seconds * _fps)
	if view.has("pos_to"):
		await _set_off(eye, eye_to, look, JsonUtil.get_float(view, "speed", 1.1))
	# raw pixels in one file: packing each frame as a picture took seconds a frame, and only the film is kept
	var film: FileAccess = FileAccess.open("%s/%s" % [_out, RAW], FileAccess.WRITE) if _raw else null
	for i: int in range(count):
		# the bodies only breathe: their animator runs, their mind and legs do not
		for a: CombatActor in _actors:
			a.animator.tick(1.0 / float(_fps))
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		if film == null:
			image.save_png("%s/f%04d.png" % [_out, i])
			continue
		image.convert(Image.FORMAT_RGB8)
		film.store_buffer(image.get_data())
	if film != null:
		film.close()
	print("[SHOT] %s frames=%d" % [clip, count])


## The player walks from `eye` toward `to` at `speed` on its own legs (bob, lantern swing), looking along `look - eye` as
## it goes. It sets off a little behind the start, so that the clip begins in full stride.
func _set_off(eye: Vector3, to: Vector3, look: Vector3, speed: float) -> void:
	var player: Player = _main.player
	var way: Vector3 = Vector3(to.x - eye.x, 0.0, to.z - eye.z).normalized()
	var from: Vector3 = eye - way * speed * PRE_WALK_S
	await _aim(from, from + (look - eye))
	var forward: Vector3 = -player.global_basis.z
	var right: Vector3 = player.global_basis.x
	var move: Vector2 = Vector2(way.dot(right), way.dot(forward)) * (speed / player.tuning.walk_speed)
	player.set_physics_process(true)
	player.feed(PlayerCommand.make(move))
	await _frames(roundi(PRE_WALK_S * _fps))


## "lantern", "torch" (in the off hand) or "none".
func _hold(light: String) -> void:
	_main.player.set_lantern_lit(light == "lantern")
	if light == "torch":
		_main.player.off_hand.grant(OffHand.Kind.TORCH)
		if not _main.player.off_hand.select(OffHand.Kind.TORCH):
			push_error("fire_clip_capture: the torch was refused")
	for n: Node in _main.player.find_children("*", "FpArms", true, false):
		(n as FpArms).visible = light != "none"


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


## [x, height above the ground, z], in the frame of the view's `poi` if it has one.
func _point(view: Dictionary, key: String) -> Vector3:
	var a: Array = JsonUtil.get_array(view, key)
	var x: float = JsonUtil.to_float(a[0])
	var y: float = JsonUtil.to_float(a[1])
	var z: float = JsonUtil.to_float(a[2])
	var id: String = JsonUtil.get_string(view, "poi")
	if not _pois.has(id):
		return Vector3(x, _field.height_at(x, z) + y, z)
	var poi: Dictionary = _pois[id]
	var centre: Vector3 = Vector3(JsonUtil.get_float(poi, "x"), 0.0, JsonUtil.get_float(poi, "z"))
	var turned: Vector3 = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))) * Vector3(x, 0.0, z)
	return Vector3(centre.x + turned.x, _field.height_at(centre.x, centre.z) + y, centre.z + turned.z)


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


## Bodies where the view lists them ([actor id, x, z]), turned to the eye and standing idle: they and their shadows move.
func _people(view: Dictionary, eye: Vector3) -> void:
	if not view.has("people"):
		return
	for entry: Variant in JsonUtil.get_array(view, "people"):
		var row: Array = entry
		var at: Vector3 = _point({"poi": view.get("poi", ""), "at": [row[1], 0.05, row[2]]}, "at")
		_actors.append(EnemySpawner.spawn(_main.world, StringName(str(row[0])), at, false, eye, 0))
	await _frames(ACTOR_FRAMES)
	for a: CombatActor in _actors:
		a.set_physics_process(false)
