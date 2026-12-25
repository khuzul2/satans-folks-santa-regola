extends Node
## The mood pictures (MOOD-1, 4, 5): fixed views of the REAL game, the same before and after a look change. Run through
## `python tools/capture/mood_shots.py`, or: python tools/gd.py capture mood_capture --out <dir> --mode=views[,read,motion,gpu]
## Cameras are in tools/capture/mood_cams.json. --size=WxH sets the window (default 1600x900; gpu uses 2560x1440).
## Modes: views (every place in every condition), read (enemies at 5/12/20 m, blood, a dropped weapon, the Cede prompt, the
## wound plate and Ire's red), motion (frames of a walk with a turn), gpu (GPU time per film setting, alternating).

const MAIN: String = "res://scenes/main.tscn"
const CAMS: String = "res://tools/capture/mood_cams.json"
const SETTLE_FRAMES: int = 40
const HOLD: StringName = &"mood_capture"
const FILM_GROUP: StringName = &"film_pass"
const GPU_ROUNDS: int = 6
const GPU_FRAMES: int = 40

var _out: String = ""
var _modes: PackedStringArray = PackedStringArray(["views"])
var _only: PackedStringArray = PackedStringArray()
var _size: Vector2i = Vector2i(1600, 900)
var _main: GameMain
var _cam: Camera3D
var _env: WorldEnvironmentController
var _weather: WeatherSystem
var _data: Dictionary = {}
var _cams: String = CAMS
var _count: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--mode="):
			_modes = a.substr(7).split(",", false)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
		elif a.begins_with("--size="):
			var wh: PackedStringArray = a.substr(7).split("x", false)
			_size = Vector2i(wh[0].to_int(), wh[1].to_int())
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(_cams))
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	get_window().size = _size
	# a window bigger than the screen is rescaled by the desktop: draw at the asked size whatever the window gets
	get_window().content_scale_size = _size
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	Clock.hold(HOLD, true)
	_env = WorldEnvironmentController.current()
	_weather = get_tree().get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	_cam = Camera3D.new()
	add_child(_cam)
	_ui(false)
	if _modes.has("views"):
		await _views()
	if _modes.has("read"):
		await _read()
	if _modes.has("motion"):
		await _motion()
	if _modes.has("gpu"):
		await _gpu()
	print("[CAPTURE] done shots=%d" % _count)
	get_tree().quit()


## Shows or hides the interface layers; the film pass is part of the picture and stays.
func _ui(on: bool) -> void:
	for n: Node in _main.find_children("*", "CanvasLayer", true, false):
		if not n.is_in_group(FILM_GROUP):
			(n as CanvasLayer).visible = on


func _wanted(label: String) -> bool:
	if _only.is_empty():
		return true
	for o: String in _only:
		if label.begins_with(o):
			return true
	return false


func _weather_id(name: String) -> int:
	var table: Dictionary = {"fog": Enums.Weather.FOG, "rain": Enums.Weather.RAIN, "storm": Enums.Weather.STORM, "drizzle": Enums.Weather.DRIZZLE}
	return JsonUtil.to_int(table.get(name, Enums.Weather.CLEAR))


## Puts the player, the camera, the clock and the weather where the view wants them and waits until the picture is still.
func _place(view: Dictionary, cond: Dictionary) -> void:
	var hour: float = JsonUtil.get_float(cond, "hour", 12.0)
	var wid: int = _weather_id(JsonUtil.get_string(cond, "weather", "clear"))
	Clock.set_hour(hour)
	MoonRules.forced = 1 if JsonUtil.get_bool(cond, "moon", false) else 0   # the pictures never depend on the calendar
	_weather.set("_wetness", 0.0)
	Clock.debug_set_weather(wid)
	_env.force_state(wid, 0)
	_weather.force_weather(wid)
	_main.player.set_lantern_lit(JsonUtil.get_bool(cond, "lantern", false))
	var pos: Array = JsonUtil.get_array(view, "position")
	var look: Array = JsonUtil.get_array(view, "look_at")
	var eye: Vector3 = Vector3(JsonUtil.to_float(pos[0]), JsonUtil.to_float(pos[1]), JsonUtil.to_float(pos[2]))
	var target: Vector3 = Vector3(JsonUtil.to_float(look[0]), JsonUtil.to_float(look[1]), JsonUtil.to_float(look[2]))
	if view.has("agl"):
		var gy: float = _main.ground_y(eye.x, eye.z)
		eye.y = gy + JsonUtil.get_float(view, "agl", 1.7)
		target.y = gy + target.y
	await _teleport(eye)
	await _burial(cond, eye, target)
	_cam.fov = JsonUtil.get_float(view, "fov", 70.0)
	_cam.global_position = eye
	_cam.look_at(target, Vector3.UP)
	_cam.current = true
	await _frames(SETTLE_FRAMES)
	_env.snap()
	_weather.snap()
	if cond.has("wetness"):
		_weather.set("_wetness", JsonUtil.get_float(cond, "wetness", 1.0))
		_weather.call("_push_wetness")
	for gn: Node in _main.find_children("*", "GrassField", true, false):
		(gn as GrassField).update_cells(Vector2(eye.x, eye.z), true)
	await _frames(30)
	print("[MOOD] tris %s__%s %d" % [JsonUtil.get_string(view, "name"), JsonUtil.get_string(cond, "name"),
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))])   # shadow passes included


## LOOK-5: the burial of a condition, set at once. Without "wait_s" the player stands well back, so that no head is turned.
func _burial(cond: Dictionary, eye: Vector3, target: Vector3) -> void:
	var director: BurialDirector = get_tree().get_first_node_in_group(BurialDirector.GROUP) as BurialDirector
	if director == null:
		return
	var on: bool = JsonUtil.get_bool(cond, "burial", false)
	Game.state.valley.burial_days.clear()
	if JsonUtil.get_bool(cond, "grave_after", false):       # the morning after a burial: one grave filled, its cross up
		Game.state.valley.burial_days[StringName(str(Clock.day() - 2))] = 1
	BurialRules.forced = 0
	director.refresh(false)
	if not on:
		if JsonUtil.get_bool(cond, "grave_after", false):     # nobody there, the player and their arms neither
			_main.player.global_position += Vector3(eye.x - target.x, 0.0, eye.z - target.z).normalized() * 9.0
		return
	BurialRules.forced = 1
	director.refresh(false)
	if not cond.has("wait_s"):
		var back: Vector3 = Vector3(eye.x - target.x, 0.0, eye.z - target.z).normalized() * 9.0
		_main.player.global_position += back
	for i: int in range(int(JsonUtil.get_float(cond, "wait_s", 1.0) * 60.0)):
		await get_tree().physics_frame


func _teleport(eye: Vector3) -> void:
	_main.player.global_position = Vector3(eye.x, _main.ground_y(eye.x, eye.z) + 0.3, eye.z)
	var s: WorldStreamer = _main.streamer
	for i: int in range(600):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, label])
	_count += 1
	print("[SHOT] %s" % label)


func _entry(group: String, name: String) -> Dictionary:
	for e: Variant in JsonUtil.get_array(_data, group):
		var d: Dictionary = e
		if JsonUtil.get_string(d, "name") == name:
			return d
	push_error("mood_capture: no %s %s" % [group, name])
	return {}


func _views() -> void:
	for pair: Variant in JsonUtil.get_array(_data, "shots"):
		var row: Array = pair
		var view: String = row[0]
		var cond: String = row[1]
		var label: String = "%s__%s" % [view, cond]
		if not _wanted(label):
			continue
		var spot: Dictionary = _entry("views", view)
		await _place(spot, _entry("conditions", cond))
		var people: Array[CombatActor] = []
		if spot.has("people"):
			people = await _people(spot)
		if JsonUtil.get_bool(spot, "wounded", false):
			await _wound(people)
		await _save(label)
		for a: CombatActor in people:
			a.free()


## A group of villagers (every body of the fodder list, on the villager's own skin) and the watchman, 3 to 5 m ahead.
func _people(spot: Dictionary) -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	var villager: ArchetypeDef = (load("res://content/actors/arch_villager.tres") as ArchetypeDef).duplicate() as ArchetypeDef
	villager.models = (load("res://content/actors/arch_fodder_proto.tres") as ArchetypeDef).models
	var rows: Array = JsonUtil.get_array(spot, "people")
	for i: int in range(rows.size()):
		var row: Array = rows[i]
		var id: StringName = StringName(str(row[0]))
		var x: float = JsonUtil.to_float(row[1])
		var z: float = JsonUtil.to_float(row[2])
		var a: CombatActor = Content.actor(id).scene.instantiate() as CombatActor
		if id == &"en_villager":
			a.archetype = villager
			a.variant = JsonUtil.to_int(row[3]) if row.size() > 3 else i
		elif row.size() > 3:
			a.variant = JsonUtil.to_int(row[3])
		a.position = Vector3(x, _main.ground_y(x, z) + 0.05, z)
		_main.world.add_child(a)
		var d: Vector3 = _cam.global_position - a.global_position
		a.rotation.y = atan2(-d.x, -d.z)
		out.append(a)
	await _frames(40)
	for a: CombatActor in out:
		a.process_mode = Node.PROCESS_MODE_DISABLED
	return out


## Two fresh wounds on the front of each chest (a splat shows only when the point lies on the cloth, not inside the body).
func _wound(people: Array[CombatActor]) -> void:
	BloodFx.ensure(_main.world)
	for a: CombatActor in people:
		var side: Vector3 = a.global_basis.x
		BloodFx.stain_at(a, _front_of(a, a.global_position + Vector3(0.0, 1.25, 0.0)), 0.7)
		BloodFx.stain_at(a, _front_of(a, a.global_position + Vector3(0.0, 1.37, 0.0) + side * 0.12), 0.4)
	await _frames(20)


## The vertex of the posed body nearest the camera side (+Z of the world here) within a hand's width of `at`.
func _front_of(a: CombatActor, at: Vector3) -> Vector3:
	var best: float = -INF
	for n: Node in a.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		var posed: Mesh = mi.bake_mesh_from_current_skeleton_pose() if mi.skin != null else mi.mesh
		for s: int in range(posed.get_surface_count()):
			var verts: PackedVector3Array = posed.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var w: Vector3 = mi.global_transform * v
				if absf(w.x - at.x) < 0.08 and absf(w.y - at.y) < 0.08:
					best = maxf(best, w.z)
	return Vector3(at.x, at.y, best if best > -INF else at.z)


# --- readability ---------------------------------------------------------------------------------------------------

func _read() -> void:
	var view: Dictionary = _entry("views", "square")
	for cond: String in ["day_clear", "dusk", "night_lantern"]:
		await _place(view, _entry("conditions", cond))
		var actors: Array[CombatActor] = []
		var ids: Array[StringName] = [&"en_villager", &"en_watchman", &"en_struck"]
		var spots: Array = JsonUtil.get_array(_data, "enemy_spots")
		for i: int in range(spots.size()):
			var s: Array = spots[i]
			var x: float = JsonUtil.to_float(s[0])
			var z: float = JsonUtil.to_float(s[1])
			var a: CombatActor = EnemySpawner.spawn(_main.world, ids[i], Vector3(x, _main.ground_y(x, z) + 0.05, z), false, _cam.global_position, 0)
			actors.append(a)
		await _frames(20)
		for a: CombatActor in actors:
			a.process_mode = Node.PROCESS_MODE_DISABLED
		await _save("read_enemies__%s" % cond)
		for a: CombatActor in actors:
			a.free()
		await _blood_and_ui(cond)


func _blood_and_ui(cond: String) -> void:
	await _place(_entry("views", "cobbles"), _entry("conditions", cond))
	var fx: BloodFx = BloodFx.ensure(_main.world)
	fx.clear_decals()
	var at: Array = JsonUtil.get_array(_data, "blood_at")
	var bx: float = JsonUtil.to_float(at[0])
	var bz: float = JsonUtil.to_float(at[1])
	fx.place_pool(Vector3(bx, _main.ground_y(bx, bz), bz), 0.55)
	for i: int in range(14):
		var p: Vector3 = Vector3(bx + cos(float(i) * 2.4) * (0.4 + 0.11 * float(i)), 0.0, bz + sin(float(i) * 2.4) * (0.3 + 0.09 * float(i)))
		p.y = _main.ground_y(p.x, p.z)
		fx.place_decal(p, Vector3.UP, 0.18 + 0.02 * float(i % 5))
	fx.simulate(30.0)
	var drop_at: Vector3 = Vector3(bx - 1.1, _main.ground_y(bx - 1.1, bz) + 0.25, bz + 0.4)
	var weapon: DroppedWeapon = DroppedWeapon.spawn(_main.world, Content.weapon(&"wpn_handaxe"), Transform3D(Basis.IDENTITY, drop_at), Vector3.ZERO)
	await _frames(90)
	await _save("read_blood__%s" % cond)
	fx.simulate(300.0)
	await _frames(30)
	await _save("dried__%s" % cond)
	_ui(true)
	Game.set_wounds(6, 0.0)
	Bus.cede_offered.emit(Enums.Sin.IRE, false)
	await get_tree().create_timer(1.2).timeout
	await _save("read_cede_wound__%s" % cond)
	Bus.cede_withdrawn.emit()
	Soul.effect_started.emit(CedeRules.IRE_SURGE)
	await get_tree().create_timer(1.2).timeout
	await _save("read_ire__%s" % cond)
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	await get_tree().create_timer(2.5).timeout
	Game.set_wounds(0, 0.0)
	_ui(false)
	fx.clear_decals()
	if weapon != null:
		weapon.queue_free()


# --- motion and cost -----------------------------------------------------------------------------------------------

func _motion() -> void:
	var m: Dictionary = JsonUtil.get_dict(_data, "motion")
	for cond: String in ["day_clear", "night_lantern"]:
		await _place(_entry("views", JsonUtil.get_string(m, "view")), _entry("conditions", cond))
		var from: Vector3 = _cam.global_position
		var yaw0: float = _cam.rotation.y
		var n: int = JsonUtil.get_int(m, "frames", 16)
		for i: int in range(n):
			var yaw: float = yaw0 + deg_to_rad(JsonUtil.get_float(m, "turn_deg", 3.0) * float(i))
			var eye: Vector3 = from + Vector3(0.0, 0.0, -JsonUtil.get_float(m, "step_m", 0.2) * float(i))
			_main.player.global_position = Vector3(eye.x, _main.player.global_position.y, eye.z)
			_cam.global_position = eye
			_cam.rotation.y = yaw
			await _frames(2)
			await _save("motion_%s_%02d" % [cond, i])


func _gpu() -> void:
	var view: Dictionary = _entry("views", "square")
	var rid: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var has_film: bool = "film_grain" in Settings
	# -1: no grade and no film, the reference; 0, 1, 2: the grade with the film setting Off, Fine, Strong
	var levels: Array = [-1, 0, 1, 2] if has_film else [0]
	var mood: Resource = _env.get("mood")     # absent before MOOD-1: the same tool takes the "before" pictures
	var strength: float = mood.get("strength") if has_film else 0.0
	for cond: String in ["day_clear", "day_rain", "night_lantern"]:
		await _place(view, _entry("conditions", cond))
		var samples: Dictionary = {}
		for round_i: int in range(GPU_ROUNDS):
			for level: int in levels:
				if has_film:
					mood.set("strength", 0.0 if level < 0 else strength)
					Settings.set("film_grain", maxi(level, 0))
				await _frames(12)
				var list: Array = samples.get(level, [])
				for i: int in range(GPU_FRAMES):
					await RenderingServer.frame_post_draw
					list.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				samples[level] = list
		for level: int in levels:
			var v: Array = samples[level]
			v.sort()
			print("[GPU] cond=%s film=%d median_ms=%.3f size=%s" % [cond, level, v[v.size() / 2], str(get_viewport().get_texture().get_size())])
	if has_film:
		mood.set("strength", strength)
		Settings.set("film_grain", 2)
