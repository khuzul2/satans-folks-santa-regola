class_name PaleDetailBench
extends Node
## LOOK-9: what the pale detail costs. Ten living enemies 5 to 12 m from the player in the combat yard, clear night, no lantern.
##   python tools/gd.py capture pale_detail_bench --out <dir> --size=2560x1440 [--cold=0] [--warm=1]
## Real time: no fixed fps, vsync off, no fps cap, sound muted; the game's own window renders it, as ambush_reveal_bench does.
## Order: the bodies stand without the overlay; then it is put on one body at a time (the longest frame after each is the price of its
## first appearance); then STRETCHES stretches of STRETCH_S alternate overlay on / off, the first DROP_S of each left out.
## "Off" is the overlay taken off and its node stopped, from here: nothing of it is drawn or computed. --cold=1 (default) changes a
## constant of the shader in memory so that no shader or pipeline cache knows it: the first appearance is then a first compile.
## --warm=1 calls PaleDetail.prewarm (as the game does while loading) before the bodies are built, and keeps no hold of the shader itself.
## Output: `[BENCH]` lines, <out>/bench.json (every frame) and <out>/on.png, <out>/off.png.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const SETTLE_S: float = 3.0
const APPEAR_S: float = 0.4               # between two bodies' first appearances
const STRETCH_S: float = 4.0
const DROP_S: float = 0.5
const STRETCHES: int = 6
## [actor, metres to the side of the player, metres ahead]
const BODIES: Array[Array] = [
	[&"en_demon", -1.0, 5.0], [&"en_shade", 1.4, 5.5], [&"en_revived", -3.0, 6.5], [&"en_penitent", 3.2, 7.0],
	[&"en_shade", 0.3, 8.0], [&"en_demon", -2.0, 9.0], [&"en_revived", 2.2, 9.5], [&"en_penitent", -0.6, 10.5],
	[&"en_demon", 4.0, 11.0], [&"en_shade", -4.0, 12.0],
]

var _args: Dictionary = {}
var _out: String = ""
var _p: Player
var _actors: Array[CombatActor] = []
var _pales: Array[PaleDetail] = []
var _shader: Shader                        # kept: the changed code must be the one every body loads
var _rid: RID
var _last_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--") and raw.contains("="):
			var eq: int = raw.find("=")
			_args[raw.substr(2, eq - 2)] = raw.substr(eq + 1)
	_out = _arg("out", ProjectSettings.globalize_path("res://captures/pale_detail_bench"))
	_run.call_deferred()


func _arg(key: String, def: String) -> String:
	if _args.has(key):
		var v: String = _args[key]
		return v
	return def


func _fail(why: String) -> void:
	print("[BENCH] FAIL ", why)
	get_tree().quit(1)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	AudioServer.set_bus_mute(0, true)
	var size_parts: PackedStringArray = _arg("size", "2560x1440").to_lower().split("x")
	var size: Vector2i = Vector2i(size_parts[0].to_int(), size_parts[1].to_int())
	var window: Window = get_window()
	window.size = size
	window.content_scale_size = size
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	Settings.film_grain = Settings.FILM_STRONG      # a new player's picture (tool runs never save it)
	Settings.fov = 75.0
	Settings.head_bob = 2
	Settings.subtitles = false
	Game.new_game(7)
	Rng.configure(7, 1)
	var cold: bool = _arg("cold", "1") == "1"
	_shader = load(PaleDetail.SHADER_PATH) as Shader
	if cold:
		var was: String = "cover <= 0.002)"
		if not _shader.code.contains(was):
			_fail("the shader has changed: no constant to vary for --cold=1")
			return
		randomize()
		_shader.code = _shader.code.replace(was, "cover <= %.10f)" % (0.002 + float(randi_range(1, 900000)) * 1.0e-9))
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.hour = 23.0
	arena.spawn_player = false
	add_child(arena)
	Clock.debug_set_weather(Enums.Weather.CLEAR)
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	if env == null:
		_fail("no environment in the arena")
		return
	env.force_state(Enums.Weather.CLEAR, 0)
	env.snap()
	_p = arena.spawn()
	_p.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.set_look(0.0, -0.04)
	_p.invulnerable_left = 1.0e9
	YardFights.arm_off_hand(_p, OffHand.Kind.LANTERN)
	_p.set_lantern_lit(false)
	_p.camera.make_current()
	for i: int in range(20):
		await get_tree().physics_frame
	_p.set_physics_process(false)
	var warm: bool = _arg("warm", "0") == "1"
	var prewarm_ms: float = 0.0
	if warm:
		var began: int = Time.get_ticks_usec()
		await PaleDetail.prewarm(self)
		prewarm_ms = float(Time.get_ticks_usec() - began) / 1000.0
		_shader = null                                 # the prewarm must be what keeps it
		print("[BENCH] prewarm_ms=%.2f" % prewarm_ms)
	for spec: Array in BODIES:
		var id: StringName = spec[0]
		var side: float = spec[1]
		var ahead: float = spec[2]
		var at: Vector3 = Vector3(_p.global_position.x + side, 0.0, _p.global_position.z - ahead)
		var a: CombatActor = EnemySpawner.spawn(arena, id, at, false, _p.global_position, 0)
		a.set_physics_process(false)                  # they stand where they are and do not attack
		var idle: StringName = StringName(EnemySheets.IDLE[String(id)])
		if not a.animator.has_clip(idle):
			_fail("no idle clip on " + id)
			return
		a.animator.play(idle)                         # the brain, which would ask for it, does not run
		a.animator.tick(1.0)                          # past the fade in from the bind pose
		var pale: PaleDetail = a.get_node_or_null(^"PaleDetail") as PaleDetail
		if pale == null:
			_fail("no pale detail on " + id)
			return
		_overlay(pale, false)                          # before any frame draws it
		_actors.append(a)
		_pales.append(pale)
	_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	await _frames_for(SETTLE_S)
	var before: Array[Dictionary] = await _frames_for(1.0)
	var appear: Array[Dictionary] = []
	for i: int in range(_pales.size()):
		_overlay(_pales[i], true)
		var worn: bool = _pales[i].worn()
		var frames: Array[Dictionary] = await _frames_for(APPEAR_S)
		var worst: float = _longest(frames)
		var first_ms: float = frames[0]["ms"]
		var in_view: bool = _p.camera.is_position_in_frustum(_actors[i].global_position + Vector3.UP)
		var d: float = _actors[i].global_position.distance_to(_p.global_position)
		var id: StringName = BODIES[i][0]
		appear.append({"body": String(id), "dist_m": d, "longest_ms": worst, "first_ms": first_ms,
				"level": _pales[i].level, "worn": worn, "in_view": in_view})
		print("[BENCH] appear body=%d %s dist=%.1f longest_ms=%.2f first_ms=%.2f level=%.2f worn=%d in_view=%d" % [
				i, id, d, worst, first_ms, _pales[i].level, int(worn), int(in_view)])
	var on: Array[Dictionary] = []
	var off: Array[Dictionary] = []
	var all: Array = []
	for s: int in range(STRETCHES):
		var is_on: bool = s % 2 == 0
		for pale: PaleDetail in _pales:
			_overlay(pale, is_on)
		var frames: Array[Dictionary] = await _frames_for(STRETCH_S)
		var t: float = 0.0
		for f: Dictionary in frames:
			var ms: float = f["ms"]
			t += ms / 1000.0
			if t > DROP_S:
				(on if is_on else off).append(f)
		all.append({"on": is_on, "frames": frames})
	var stats: Dictionary = {"on": _stats(on), "off": _stats(off)}
	for key: String in ["on", "off"]:
		var st: Dictionary = stats[key]
		print("[BENCH] overlay=%s frames=%d ms_median=%.3f ms_p95=%.3f gpu_median=%.3f gpu_p95=%.3f cpu_median=%.3f cpu_p95=%.3f" % [
				key, st["frames"], st["ms_median"], st["ms_p95"], st["gpu_median"], st["gpu_p95"], st["cpu_median"], st["cpu_p95"]])
	var base_worst: float = _longest(before)
	var adapter: String = RenderingServer.get_video_adapter_name()
	var rendered: Vector2 = get_viewport().get_texture().get_size()
	print("[BENCH] longest_frame_without_overlay_ms=%.2f (1 s before the first appearance)" % base_worst)
	print("[BENCH] adapter=%s size=%dx%d cold=%d warm=%d bodies=%d" % [adapter, int(rendered.x), int(rendered.y), int(cold), int(warm), _pales.size()])
	for pale: PaleDetail in _pales:
		_overlay(pale, true)
	await _shot("on")
	for pale: PaleDetail in _pales:
		_overlay(pale, false)
	await _shot("off")
	var file: FileAccess = FileAccess.open(_out.path_join("bench.json"), FileAccess.WRITE)
	if file == null:
		_fail("cannot write bench.json")
		return
	file.store_string(JSON.stringify({"adapter": adapter, "godot": Engine.get_version_info()["string"], "size": [int(rendered.x), int(rendered.y)],
			"cold": cold, "warm": warm, "prewarm_ms": prewarm_ms, "stats": stats, "appear": appear, "longest_before_appear_ms": base_worst, "stretches": all}, " "))
	file.close()
	print("[CAPTURE] done shots=2")          # the marker tools/gd.py asks of every capture
	get_tree().quit()


func _longest(frames: Array[Dictionary]) -> float:
	var worst: float = 0.0
	for f: Dictionary in frames:
		var ms: float = f["ms"]
		worst = maxf(worst, ms)
	return worst


func _overlay(pale: PaleDetail, on: bool) -> void:
	if on:
		pale.process_mode = Node.PROCESS_MODE_INHERIT
		pale.refresh(INF)
		return
	pale.process_mode = Node.PROCESS_MODE_DISABLED
	for n: Node in pale.actor.model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.material_overlay == pale.material:
			mi.material_overlay = null


## Every frame in the next `seconds` of real time, the first one being the frame now being made (the callers resume at the start
## of a frame, so a change made just before is inside it). GPU and CPU times are the viewport's, which arrive a few frames late.
func _frames_for(seconds: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_last_usec = Time.get_ticks_usec()
	var until: int = _last_usec + int(seconds * 1.0e6)
	while _last_usec < until:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		out.append({"ms": float(now - _last_usec) / 1000.0, "gpu": RenderingServer.viewport_get_measured_render_time_gpu(_rid),
				"cpu": RenderingServer.viewport_get_measured_render_time_cpu(_rid)})
		_last_usec = now
	return out


func _stats(frames: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {"frames": frames.size()}
	for key: String in ["ms", "gpu", "cpu"]:
		var list: Array[float] = []
		for f: Dictionary in frames:
			list.append(f[key])
		list.sort()
		var n: int = list.size()
		out[key + "_median"] = list[n / 2] if n > 0 else 0.0
		out[key + "_p95"] = list[ceili(float(n) * 0.95) - 1] if n > 0 else 0.0      # nearest rank
	return out


func _shot(label: String) -> void:
	for i: int in range(8):
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(label + ".png"))
