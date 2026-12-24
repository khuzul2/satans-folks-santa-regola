extends Node
## Pictures of the grey wolf of Shadow 1 and 2 (MOOD-14, game-design.md 8.7) in the real game, from fixed places on the
## south-east track and in the woods. The wolf is stood by the capture, never by the game's own path; the places are found
## with the haunting's own sight tests. Run through:
##   python tools/gd.py capture wolf_capture --out <dir> [--mode=views,outline,strip,tracks,refs,walk,gpu] [--size=WxH] [--only=name]

const MAIN: String = "res://scenes/main.tscn"
const HOLD: StringName = &"wolf_capture"
const EYE_M: float = 1.65
const DISTANCES: Array[float] = [35.0, 45.0, 60.0]
## Six reference views (name, player x, z, looking toward x, z), each with the moon alone and with the lantern: nothing of
## the haunting may change them while there is no sighting.
const REFS: Array[Array] = [["square", 0.0, 14.0, -1.0, -20.0], ["road", 0.0, 330.0, 0.0, 300.0], ["cross", -3.3, 204.8, 4.2, 191.8]]
const WALK_NIGHTS: int = 64
const WALK_MS: float = 3.2
const WALK_DT: float = 0.25
## Where the player stands for 35, 45 and 60 m. Off the track the south-east woods give no line of 35 m, so both sets are
## on the track through them: its manor end, and further in among the trees (mode=scan prints such places).
const VIEWS: Dictionary[String, Array] = {
	"road_manor": [Vector2(150.0, 231.0), Vector2(150.0, 231.0), Vector2(96.0, 222.0)],
	"woods_se": [Vector2(86.0, 215.0), Vector2(86.0, 215.0), Vector2(86.0, 215.0)],
}
const SETTLE_FRAMES: int = 40
const GPU_ROUNDS: int = 12
const GPU_FRAMES: int = 40

var _out: String = ""
var _modes: PackedStringArray = PackedStringArray(["views"])
var _only: String = ""
var _distances: Array[float] = DISTANCES.duplicate()
var _size: Vector2i = Vector2i(1920, 1080)
var _main: GameMain
var _env: WorldEnvironmentController
var _weather: WeatherSystem
var _haunt: MicletDirector
var _at: Vector2 = Vector2.ZERO
var _shot_t: float = 0.0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--mode="):
			_modes = a.substr(7).split(",", false)
		elif a.begins_with("--dist="):
			_distances.clear()
			for d: String in a.substr(7).split(",", false):
				_distances.append(d.to_float())
		elif a.begins_with("--only="):
			_only = a.substr(7)
		elif a.begins_with("--size="):
			var wh: PackedStringArray = a.substr(7).split("x", false)
			_size = Vector2i(wh[0].to_int(), wh[1].to_int())
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	get_window().size = _size
	get_window().content_scale_size = _size
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	Clock.hold(HOLD, true)
	_env = WorldEnvironmentController.current()
	_weather = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	_haunt = MicletDirector.current(get_tree())
	_haunt.process_mode = Node.PROCESS_MODE_DISABLED       # this capture drives the wolf itself
	for n: Node in _main.find_children("*", "CanvasLayer", true, false):
		if not n.is_in_group(&"film_pass"):
			(n as CanvasLayer).visible = false
	if _modes.has("scan"):
		await _scan()
	if _modes.has("near"):
		await _near()
	for name: String in VIEWS:
		if _modes.has("scan") or _modes.has("near") or (_modes.size() == 1 and (_modes[0] == "refs" or _modes[0] == "walk")):
			break
		if not _only.is_empty() and not name.begins_with(_only):
			continue
		await _arrive(name)
		if _modes.has("views"):
			await _views(name)
		if _modes.has("outline"):
			await _outline(name)
		if _modes.has("strip"):
			await _strip(name)
		if _modes.has("tracks"):
			await _tracks(name)
		if _modes.has("gpu"):
			await _gpu(name)
	if _modes.has("refs"):
		await _refs()
	if _modes.has("walk"):
		await _walk()
	print("[CAPTURE] done")
	get_tree().quit()


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, label])
	print("[SHOT] %s" % label)


func _eye(name: String) -> Vector3:
	var at: Vector2 = _at
	return Vector3(at.x, _main.ground_y(at.x, at.y) + EYE_M, at.y)


## Night, clear, the player standing at the place for the distance `index` (0 = 35 m).
func _arrive(name: String, index: int = 1) -> void:
	Clock.set_hour(23.0)
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	_weather.force_weather(Enums.Weather.CLEAR)
	_shadow(2)
	var places: Array = VIEWS[name]
	var place: Vector2 = places[index]
	await _arrive_at(place)


func _arrive_at(at: Vector2) -> void:
	_at = at
	_main.player.global_position = Vector3(at.x, _main.ground_y(at.x, at.y) + 0.1, at.y)
	for i: int in range(900):
		if _main.streamer.is_settled():
			break
		await get_tree().physics_frame
	_look(0.0, 0.0)
	await _frames(SETTLE_FRAMES)
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		(gn as GrassField).update_cells(at, true)
	_haunt.ground = MicletGround.make(_main.world.get_world_3d())
	_haunt.ground.read_cover()


func _shadow(level: int) -> void:
	Soul.debug_set_shadow(level)
	_env.force_state(Enums.Weather.CLEAR, level)
	_env.snap()
	_weather.snap()


## Looks toward `angle` over the ground (Vector2 x, z).
func _look(angle: float, pitch: float) -> void:
	var d: Vector2 = Vector2.from_angle(angle)
	_main.player.set_look(atan2(-d.x, -d.y), pitch)


## The place `distance` away with the most mist behind it that passes the haunting's sight tests; INF if none.
func _spot(distance: float) -> Vector3:
	var eye: Vector3 = _eye("")
	var best: Vector3 = Vector3.INF
	var best_depth: float = -INF
	for deg: int in range(0, 360, 2):
		var at: Vector2 = Vector2(eye.x, eye.z) + Vector2.from_angle(deg_to_rad(deg)) * distance
		var feet: Vector3 = Vector3(at.x, _main.ground_y(at.x, at.y), at.y)
		if not _haunt.ground.visible(eye, feet) or not _haunt.ground.standable(feet, _haunt.tuning.slope_max_deg):
			continue
		var across: Vector3 = Vector3(eye.z - feet.z, 0.0, feet.x - eye.x).normalized() * _haunt.tuning.flank_m
		if not _haunt.ground.visible(eye, feet + across) or not _haunt.ground.visible(eye, feet - across):
			continue
		var depth: float = _haunt.ground.depth_behind(eye, feet, _haunt.tuning.backdrop_max_m)
		var score: float = depth + _haunt.tuning.rise_weight * (feet.y - eye.y + EYE_M)
		if depth >= _haunt.tuning.backdrop_m and score > best_depth:
			best = feet
			best_depth = score
	return best


## The player looks at the spot; the wolf stands there, side on.
func _stand(name: String, feet: Vector3, lit: bool, notice_s: float) -> MicletView:
	var eye: Vector3 = _eye(name)
	var to: Vector3 = feet - eye
	_look(Vector2(to.x, to.z).angle(), atan2(feet.y + 0.8 - eye.y, Vector2(to.x, to.z).length()))
	_main.player.set_lantern_lit(lit)
	await _frames(20)
	var view: MicletView = _haunt.player_view()
	_clear_mist()                            # the last picture's bank would still hang in front of this one
	_haunt.place(feet, view)
	_advance(view, 3.0)
	if notice_s > 0.0:
		_haunt.wolf.notice()
		_advance(view, notice_s)
	return view


func _clear_mist() -> void:
	_haunt.dismiss()
	for n: Node in _haunt.stage.get_children():
		if n is MistBank:
			n.free()


func _advance(view: MicletView, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds - 0.001 and _haunt.wolf != null:
		_haunt.wolf.pose(1.0 / 30.0, view)
		_haunt.mist.set_strength(_haunt.mist.strength + 1.0 / 30.0 / _haunt.tuning.mist_in_s)
		t += 1.0 / 30.0


## The wolf close by under the lantern, whatever stands behind: a look at the model itself.
func _near() -> void:
	await _arrive("road_manor")
	var eye: Vector3 = _eye("road_manor")
	var at: Vector2 = Vector2(eye.x, eye.z) + Vector2(-7.0, -0.5)
	var view: MicletView = await _stand("road_manor", Vector3(at.x, _main.ground_y(at.x, at.y), at.y), true, 0.0)
	await _frames(20)
	await _save("near_side")
	_haunt.wolf.notice()
	_advance(view, 1.6)
	await _frames(8)
	await _save("near_notice")


## Looks over the south-east, track and woods, for places to stand and watch from: how much open mist lies behind at each distance.
func _scan() -> void:
	await _arrive("road_manor")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var tally: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])        # tried, blocked sight, no footing, shallow
	var found: int = 0
	for i: int in range(500):
		var at: Vector2 = Vector2(rng.randf_range(45.0, 215.0), rng.randf_range(125.0, 300.0))
		var eye: Vector3 = Vector3(at.x, _main.ground_y(at.x, at.y) + EYE_M, at.y)
		var line: String = "[SCAN] (%.0f, %.0f)" % [at.x, at.y]
		var good: int = 0
		for distance: float in DISTANCES:
			var best: float = 0.0
			var best_a: int = 0
			for deg: int in range(0, 360, 4):
				var p: Vector2 = at + Vector2.from_angle(deg_to_rad(deg)) * distance
				var feet: Vector3 = Vector3(p.x, _main.ground_y(p.x, p.y), p.y)
				tally[0] += 1
				if not _haunt.ground.visible(eye, feet):
					tally[1] += 1
					continue
				if not _haunt.ground.standable(feet, _haunt.tuning.slope_max_deg):
					tally[2] += 1
					continue
				var depth: float = _haunt.ground.depth_behind(eye, feet, _haunt.tuning.backdrop_max_m)
				if depth < _haunt.tuning.backdrop_m:
					tally[3] += 1
				elif depth > best:
					best = depth
					best_a = deg
			if best > 0.0:
				good += 1
			line += "  %.0fm: %.0f@%d" % [distance, best, best_a]
		if good >= 2:
			found += 1
			print(line)
	print("[SCAN] woods: %d eyes with two or three distances; tried %d blocked %d footing %d shallow %d" % [found, tally[0], tally[1], tally[2], tally[3]])


func _views(name: String) -> void:
	for distance: float in _distances:
		await _arrive(name, 2 if distance >= 50.0 else clampi(DISTANCES.find(distance), 0, 2))
		var feet: Vector3 = _spot(distance)
		if feet == Vector3.INF:
			print("[SPOT] %s %.0f m: none" % [name, distance])
			continue
		print("[SPOT] %s %.0f m at %s" % [name, distance, feet])
		if distance == 40.0 or distance >= 50.0 and distance < 60.0:
			for lit: bool in [false, true]:
				await _stand(name, feet, lit, 2.0)
				await _frames(30)
				await _save("%s_%dm_%s" % [name, int(distance), "lantern" if lit else "dark"])
				await _measure("%s %dm %s" % [name, int(distance), "lantern" if lit else "dark"])
			continue
		for shadow: int in [1, 2]:
			_shadow(shadow)
			for lit: bool in [false, true]:
				await _stand(name, feet, lit, 2.0)
				await _frames(20)
				await _save("%s_%dm_s%d_%s" % [name, int(distance), shadow, "lantern" if lit else "dark"])
				if shadow == 2:
					await _measure("%s %dm %s" % [name, int(distance), "lantern" if lit else "dark"])
	_haunt.dismiss()


## The body's outline: at three distances, side on, three-quarter and half way through turning away, dark and lit.
func _outline(name: String) -> void:
	var at_m: Array[float] = [35.0, 45.0, 56.0]
	if _distances != DISTANCES:
		at_m = _distances                        # --dist
	for distance: float in at_m:
		await _arrive(name, 2 if distance >= 50.0 else (0 if distance < 40.0 else 1))
		_shadow(2)
		var feet: Vector3 = _spot(distance)
		if feet == Vector3.INF:
			print("[SPOT] %s %.0f m: none" % [name, distance])
			continue
		print("[SPOT] %s %.0f m at %s" % [name, distance, feet])
		for lit: bool in [false, true]:
			var light: String = "lantern" if lit else "dark"
			for angle: String in ["side", "three_quarter", "away"]:
				var view: MicletView = await _stand(name, feet, lit, 0.0)
				if angle == "three_quarter":
					var to: Vector3 = view.eye.origin - feet
					var facing: float = atan2(-to.x, -to.z)
					_haunt.wolf.rotation.y = lerp_angle(_haunt.wolf.rotation.y, facing, 0.5)
					_advance(view, 0.1)
				elif angle == "away":
					_haunt.send_away(MicletRules.LEAVE_PATIENCE, view)
					_advance(view, _haunt.tuning.turn_s * 0.7)
				await _frames(20)
				await _save("outline_%s_%dm_%s_%s" % [name, int(distance), angle, light])
				if angle == "side":
					await _measure("%s %dm %s" % [name, int(distance), light])
	_haunt.dismiss()


## One timed strip: the empty track, the bank and the wolf forming, the head turning, the turn away, the fade, the bank
## thinning, the empty track again. Time runs as in play; each picture carries its second.
func _strip(name: String) -> void:
	await _arrive(name)
	_shadow(2)
	var feet: Vector3 = _spot(45.0)
	if feet == Vector3.INF:
		return
	print("[SPOT] strip %s at %s" % [name, feet])
	var eye: Vector3 = _eye(name)
	var to: Vector3 = feet - eye
	_look(Vector2(to.x, to.z).angle(), atan2(feet.y + 0.8 - eye.y, Vector2(to.x, to.z).length()))
	_main.player.set_lantern_lit(false)
	_clear_mist()
	var label: Label = _stamp()
	await _frames(30)
	var view: MicletView = _haunt.player_view()
	_shot_t = 0.0
	await _timed(label, name, 0, "empty")
	_haunt.place(feet, view)
	var bank: MistBank = _haunt.mist
	bank.set_physics_process(false)
	var shots: Array = [[0.5, "forming"], [1.0, "forming"], [2.2, "formed"], [2.6, "noticing"], [2.75, "glint"], [2.85, "glint"], [2.95, "glint"], [3.05, "glint"], [3.9, "head_turned"]]
	for k: int in range(1, 12):              # the turn, every tenth of a second
		shots.append([4.0 + 0.1 * k, "turning"])
	shots.append_array([[5.6, "fading"], [6.1, "fading"], [7.0, "bank_thins"], [8.0, "bank_thins"], [9.5, "empty"]])
	var i: int = 1
	var noticed: bool = false
	var sent: bool = false
	for shot: Array in shots:
		var until: float = shot[0]
		while _shot_t < until - 0.001:
			var dt: float = 1.0 / 30.0
			_shot_t += dt
			if _shot_t > 2.2 and not noticed:
				noticed = true
				_haunt.wolf.notice()
			if _shot_t > 4.0 - 0.001 and not sent:
				sent = true
				_haunt.send_away(MicletRules.LEAVE_PATIENCE, view)
			if _haunt.wolf != null:
				if _haunt.wolf.left_s() > _haunt.tuning.turn_s:
					_haunt.wolf.global_position -= _haunt.wolf.global_basis.z * _haunt.tuning.leave_speed * dt
				_haunt.wolf.pose(dt, view)
				if _haunt.wolf.left_s() >= _haunt.tuning.turn_s + _haunt.tuning.fade_s:
					_haunt.dismiss()
					bank.set_physics_process(false)
				else:
					bank.set_strength(bank.strength + dt / _haunt.tuning.mist_in_s)
			elif is_instance_valid(bank):
				bank.set_strength(bank.strength - dt / _haunt.tuning.mist_out_s)
		var what: String = shot[1]
		await _timed(label, name, i, what)
		i += 1
	label.get_parent().queue_free()
	_haunt.dismiss()


func _stamp() -> Label:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var label: Label = Label.new()
	label.position = Vector2(24.0, 24.0)
	label.add_theme_font_size_override(&"font_size", 34)
	label.modulate = Color(0.6, 0.6, 0.6)
	layer.add_child(label)
	return label


func _timed(label: Label, name: String, index: int, what: String) -> void:
	label.text = "t = %.2f s  %s" % [_shot_t, what]
	await _frames(8)
	await _save("strip_%s_%02d_%s" % [name, index, what])


## The prints it left, from close by.
func _tracks(name: String) -> void:
	await _arrive(name)
	var feet: Vector3 = _spot(45.0)
	if feet == Vector3.INF:
		return
	_haunt.dismiss()
	await _frames(400)                       # the mist of the last one is gone
	var eye: Vector3 = _eye(name)
	var away: Vector3 = Vector3(feet.x - eye.x, 0.0, feet.z - eye.z).normalized()
	if _haunt.signs != null:
		_haunt.signs.queue_free()
	_haunt.signs = WolfSigns.make(_main.world, _haunt.ground, feet, feet + away * 3.0, away)
	# from close by, then from standing height a few steps back; by lantern and by the moon on a wet night, then by day
	var back: Array[Array] = [["near", 0.7, -38.0], ["far", 2.5, -24.0]]
	var light: Array[Array] = [["lantern", 23.0, true], ["dark", 23.0, false], ["day", 12.0, false]]
	var pair: bool = OS.get_cmdline_user_args().has("--pair")   # before/after pictures: close on the claws, no hand, in rain
	if pair:
		back = [["close", 0.75, -74.0]]
		light = [["lantern", 23.0, true], ["day", 12.0, false]]
		_main.player.camera.fov = 45.0
		for n: Node in _main.player.find_children("*", "FpArms", true, false):
			(n as FpArms).visible = false
		for n: Node in _main.player.find_children("*", "PlayerLantern", true, false):
			for mesh: Node in n.find_children("*", "MeshInstance3D", true, false):
				(mesh as MeshInstance3D).visible = false
	_weather.force_weather(Enums.Weather.RAIN if pair else Enums.Weather.DRIZZLE)
	for l: Array in light:
		var hour: float = l[1]
		var lit: bool = l[2]
		Clock.set_hour(hour)
		_main.player.set_lantern_lit(lit)
		for b: Array in back:
			var metres: float = b[1]
			var pitch: float = b[2]
			var at: Vector3 = feet - away * metres
			_main.player.global_position = Vector3(at.x, _main.ground_y(at.x, at.z) + 0.1, at.z)
			_look(Vector2(away.x, away.z).angle(), deg_to_rad(pitch))
			await _frames(90)
			await _save("tracks_%s_%s_%s" % [name, l[0], b[0]])
	_weather.force_weather(Enums.Weather.CLEAR)
	Clock.set_hour(23.0)


## GPU time and draws turn about: nothing, the wolf without its bank of mist, the wolf with it.
func _gpu(name: String) -> void:
	await _arrive(name)
	var rid: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	_shadow(2)
	var feet: Vector3 = _spot(45.0)
	if feet == Vector3.INF:
		return
	var view: MicletView = await _stand(name, feet, false, 2.0)
	var draws: Array[int] = [0, 0, 0]
	var wolf_ms: Array[float] = []
	var mist_ms: Array[float] = []
	for r: int in range(GPU_ROUNDS):
		var ms: Array[float] = [0.0, 0.0, 0.0]
		for state: int in [0, 1, 2]:
			if _haunt.mist != null:
				_haunt.mist.free()
				_haunt.mist = null
			_haunt.dismiss()
			if state > 0:
				_haunt.place(feet, view)
				_haunt.wolf.notice()
				_advance(view, 3.0)
				_haunt.mist.visible = state == 2
			await _frames(20)
			var list: Array[float] = []
			for i: int in range(GPU_FRAMES):
				await RenderingServer.frame_post_draw
				list.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			list.sort()
			ms[state] = list[list.size() / 2]
			draws[state] = RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		wolf_ms.append(ms[1] - ms[0])
		mist_ms.append(ms[2] - ms[1])
	wolf_ms.sort()
	mist_ms.sort()
	print("[GPU] %s size=%s paired medians: wolf %.3f ms, mist %.3f ms; draws %d -> %d -> %d" % [name,
			str(get_viewport().get_texture().get_size()), wolf_ms[GPU_ROUNDS / 2], mist_ms[GPU_ROUNDS / 2], draws[0], draws[1], draws[2]])
	_haunt.dismiss()


## The mean of some frames: the film grain out of the way.
func _mean_frame() -> PackedFloat32Array:
	var sum: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(8):
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var data: PackedByteArray = img.get_data()
		if sum.is_empty():
			sum.resize(data.size() / 3)
		for p: int in range(sum.size()):
			sum[p] += (0.2126 * data[p * 3] + 0.7152 * data[p * 3 + 1] + 0.0722 * data[p * 3 + 2]) / 8.0
	return sum


## The wolf's width on screen and its tone against what is behind it: the pixels that change when it is taken away.
func _measure(label: String) -> void:
	if _haunt.wolf == null:
		return
	var with_it: PackedFloat32Array = await _mean_frame()
	_haunt.wolf.visible = false
	await _frames(20)
	var without: PackedFloat32Array = await _mean_frame()
	_haunt.wolf.visible = true
	var w: int = get_viewport().get_texture().get_width()
	var lo: Vector2i = Vector2i(1 << 30, 1 << 30)
	var hi: Vector2i = -lo
	var body: Array[float] = []
	var behind: Array[float] = []
	# only round the wolf: grass stirs elsewhere in the picture
	var cam: Camera3D = _main.player.camera
	var feet: Vector3 = _haunt.wolf.global_position
	var mid: Vector2 = cam.unproject_position(feet + Vector3(0.0, 0.8, 0.0))
	var reach: float = mid.distance_to(cam.unproject_position(feet + Vector3(0.0, 0.8, 0.0) + cam.global_basis.x * 2.4))
	var near: Rect2 = Rect2(mid - Vector2(reach, reach * 0.7), Vector2(reach, reach * 0.7) * 2.0)
	for p: int in range(with_it.size()):
		var at: Vector2i = Vector2i(p % w, p / w)
		if near.has_point(Vector2(at)) and without[p] - with_it[p] > 5.0:
			lo = lo.min(at)
			hi = hi.max(at)
			body.append(with_it[p])
			behind.append(without[p])
	if body.is_empty():
		print("[MEASURE] %s: nothing" % label)
		return
	body.sort()
	behind.sort()
	var b: float = body[body.size() / 2]
	var m: float = behind[behind.size() / 2]
	print("[MEASURE] %s: %d x %d px, body %.1f mist %.1f (of 255) ratio %.1f, linear luminance ratio %.1f" % [label,
			hi.x - lo.x + 1, hi.y - lo.y + 1, b, m, m / maxf(b, 0.5), _linear(m) / maxf(_linear(b), 0.0001)])


static func _linear(v: float) -> float:
	return Color(v / 255.0, v / 255.0, v / 255.0).srgb_to_linear().r


## The six reference views: twice with no sighting yet (the noise), then again after a sighting has come and gone.
func _refs() -> void:
	var taken: Dictionary[String, PackedFloat32Array] = {}
	for round_name: String in ["before", "again", "after"]:
		if round_name == "after":
			await _arrive("road_manor")
			var feet: Vector3 = _spot(45.0)
			await _stand("road_manor", feet, false, 2.0)
			_haunt.dismiss()
			await _frames(240)
		for r: Array in REFS:
			var label: String = r[0]
			var x: float = r[1]
			var z: float = r[2]
			var tx: float = r[3]
			var tz: float = r[4]
			var from: Vector2 = Vector2(x, z)
			var to: Vector2 = Vector2(tx, tz)
			for lit: bool in [false, true]:
				Clock.set_hour(23.0)
				_shadow(2)
				await _arrive_at(from)
				_look((to - from).angle(), deg_to_rad(-3.0))
				_main.player.set_lantern_lit(lit)
				await _frames(120)
				var key: String = "%s_%s" % [label, "lantern" if lit else "dark"]
				var frame: PackedFloat32Array = await _mean_frame()
				await _save("ref_%s_%s" % [key, round_name])
				if round_name == "before":
					taken[key] = frame
					_report_sky(key, frame)
				else:
					var total: float = 0.0
					var moved: int = 0
					for p: int in range(frame.size()):
						var d: float = absf(frame[p] - taken[key][p])
						total += d
						if d > 6.0:
							moved += 1
					print("[REF] %s %s: mean change %.3f of 255, %.3f%% of pixels over 6" % [key, round_name,
							total / frame.size(), 100.0 * moved / frame.size()])


## How bright the night sky's glow is here: the brightest part of the upper third, lamps left out (under 120).
func _report_sky(key: String, frame: PackedFloat32Array) -> void:
	var values: Array[float] = []
	for p: int in range(frame.size() / 3):
		if frame[p] < 120.0:
			values.append(frame[p])
	values.sort()
	print("[SKY] %s: upper third p50 %.1f p95 %.1f" % [key, values[values.size() / 2], values[int(values.size() * 0.95)]])


## Sixty-four seeded nights at Shadow 2: the player walks up the road from below the village, along the track toward the
## manor and back, looking where they go. A night counts when the game's own haunting showed the wolf and it was watched
## formed (its head turned). The player never turns to the howl.
func _walk() -> void:
	var path: PackedVector2Array = PackedVector2Array([Vector2(3, 300), Vector2(-5, 250), Vector2(0, 196), Vector2(45, 205),
			Vector2(95, 222), Vector2(145, 232), Vector2(195, 214)])
	var back: PackedVector2Array = path.duplicate()
	back.reverse()
	path.append_array(back)
	await _arrive("road_manor")
	Clock.hold(HOLD, false)
	get_tree().paused = false
	_weather.force_weather(Enums.Weather.CLEAR)
	var nights_seen: int = 0
	var nights_noticed: int = 0
	var total: int = 0
	var shown: int = 0
	var unseen: Dictionary[String, int] = {}  # why the ones nobody watched went
	_haunt.leaving.connect(func(wolf: GreyWolf, reason: StringName) -> void:
		if not _haunt.was_seen:
			var why: String = "%s at %.0f m" % [reason, snappedf(Vector2(wolf.global_position.x - _main.player.global_position.x,
					wolf.global_position.z - _main.player.global_position.z).length(), 2.0)]
			unseen[why] = unseen.get(why, 0) + 1)
	for night: int in range(WALK_NIGHTS):
		Game.state.valley.world_seed = 1000 + night
		Game.state.miclet.night_key = -1
		Game.state.miclet.night_count = 0
		Game.state.miclet.opening_over = true
		Game.state.time.day = night
		Game.state.time.weather = Enums.Weather.CLEAR
		Soul.debug_set_shadow(2)
		_haunt._rest_s = 0.0
		_haunt._spots_key = []
		var seen_n: int = 0
		var noticed_n: int = 0
		var wolf_id: int = 0
		var counted: bool = false
		var since_frame: int = 0
		for leg: int in range(path.size() - 1):
			var along: Vector2 = path[leg + 1] - path[leg]
			var d: float = 0.0
			while d < along.length():
				d += WALK_MS * WALK_DT
				var at: Vector2 = path[leg] + along.normalized() * minf(d, along.length())
				Game.state.time.hour = 23.0
				var view: MicletView = MicletView.new()
				var eye: Vector3 = Vector3(at.x, _main.ground_y(at.x, at.y) + EYE_M, at.y)
				view.eye = Transform3D(Basis.looking_at(Vector3(along.x, 0.0, along.y).normalized(), Vector3.UP), eye)
				view.tan_v = tan(deg_to_rad(75.0) * 0.5)
				view.tan_h = view.tan_v * 16.0 / 9.0
				view.screen_h_px = 1080.0
				_main.player.global_position = Vector3(at.x, _main.ground_y(at.x, at.y) + 0.1, at.y)
				since_frame += 1
				if since_frame >= 6:
					since_frame = 0
					await get_tree().physics_frame
				var was_up: bool = _haunt.wolf != null
				_haunt.step(WALK_DT, view)
				# the look for a place runs every tick in play: as many ticks as one of these steps holds
				for tick: int in range(14):
					if _haunt.wolf != null or not _haunt.is_searching():
						break
					_haunt.step(1.0 / 60.0, view)
				if _haunt.wolf != null:
					_haunt.set_physics_process(false)
					_haunt._timer.stop()
					if not was_up or _haunt.wolf.get_instance_id() != wolf_id:
						wolf_id = _haunt.wolf.get_instance_id()
						counted = false
						shown += 1
					if _haunt.wolf.noticed and not counted:
						counted = true
						noticed_n += 1
		seen_n = MicletRules.seen_tonight(Game.state.miclet, Game.state.valley.run_number, night)
		_haunt.dismiss()
		if _haunt.signs != null:
			_haunt.signs.queue_free()
			_haunt.signs = null
		total += seen_n
		if seen_n > 0:
			nights_seen += 1
		if noticed_n > 0:
			nights_noticed += 1
		if night % 8 == 7:
			print("[WALK] after %d nights: seen on %d, head turned on %d, sightings %d, stood %d" % [night + 1, nights_seen,
					nights_noticed, total, shown])
	print("[WALK] unwatched: %s" % unseen)
