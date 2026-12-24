class_name AmbushRevealBench
extends Node
## LOOK-8: frame times of one shipped ambush with "The reveal", in the combat arena at night in clear weather, as a fresh run meets it.
##   python tools/gd.py capture ambush_reveal_bench --out <dir> --size=2560x1440 [--type=struck] [--lantern=1] [--met=1] [--seed=81]
## Real time: nothing paused, no fixed fps, vsync off, no fps cap, sound muted. The game's own window renders it (its film pass,
## anti-aliasing and shadow atlas), at --size. The player stands, turns to the figure as ambush_reveal_capture does, and cannot be
## hurt; the run ends 5 s after the first burst. --met=1: the same ambush with the reveal already met (same view at the same moment).
## --quality: the game has no graphics presets; only `high` (what it renders today) is accepted.
## --tell_scale=K shortens the tell (to prove the bench on a slow machine only). --limit=S: real seconds before it gives up.
## Phases (game time) are those of PHASES; met runs have no darkness or shaft, their `lift` is the same stretch of the tell
## (the thick mist closing). Output: `[BENCH]` lines and <out>/bench.json (every frame). GPU/CPU times are the viewport's
## measured render times, which arrive a few frames late.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const PHASES: Array[String] = ["before", "darkness", "shaft_in", "hold", "shaft_out", "lift", "burst"]
const MET_PHASES: Array[String] = ["before", "lift", "burst"]
const BEFORE_S: float = 5.0
const BURST_S: float = 5.0
const SPAWN_WINDOW_S: float = 0.5          # each side of the figure's spawn: one second in all
const SETTLE_S: float = 3.0                # real seconds in the arena before the ambush starts
const FULL_LEVEL: float = 0.999

var _args: Dictionary = {}
var _out: String = ""
var _type: StringName = &""
var _met: bool = false
var _tell_scale: float = 1.0
var _limit_s: float = 280.0
var _size: Vector2i = Vector2i(2560, 1440)
var _p: Player
var _dir: WaveDirector
var _rid: RID
var _frames: Array[Dictionary] = []        # every frame since the ambush began: t_s, ms, gpu, cpu, phase
var _last_usec: int = 0
var _start_usec: int = 0
var _running: bool = false
var _peaked: bool = false
var _mist_t: float = -1.0                  # director time when the thick mist (or the reveal before it) began
var _spawn_frame: int = -1                 # the figure's spawn (met run: the same moment)
var _looked: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 1000          # after the director: a spawn is seen in the tick that made it
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--") and raw.contains("="):
			var eq: int = raw.find("=")
			_args[raw.substr(2, eq - 2)] = raw.substr(eq + 1)
	_out = _arg("out", ProjectSettings.globalize_path("res://captures/ambush_reveal_bench"))
	_type = StringName(_arg("type", "struck"))
	_met = _arg("met", "0") == "1"
	_tell_scale = _arg("tell_scale", "1.0").to_float()
	_limit_s = _arg("limit", str(_limit_s)).to_float()
	var parts: PackedStringArray = _arg("size", "2560x1440").to_lower().split("x")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		_size = Vector2i(parts[0].to_int(), parts[1].to_int())
	_start_usec = Time.get_ticks_usec()
	_run.call_deferred()


func _arg(key: String, def: String) -> String:
	if _args.has(key):
		var v: String = _args[key]
		return v
	return def


func _fail(why: String) -> void:
	_running = false
	set_process(false)
	set_physics_process(false)
	print("[BENCH] FAIL ", why)
	get_tree().quit(1)


func _run() -> void:
	if _arg("quality", "high").to_lower() != "high":
		_fail("the game has no graphics presets: only --quality=high")
		return
	if AmbushTuning.load_default().type_def(_type) == null:
		_fail("unknown ambush type " + _type)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	AudioServer.set_bus_mute(0, true)
	var window: Window = get_window()
	window.size = _size
	window.content_scale_size = _size
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	# a new player's picture, whatever this machine's settings.cfg says (tool runs never save it)
	Settings.film_grain = Settings.FILM_STRONG
	Settings.fov = 75.0
	Settings.head_bob = 2
	Settings.subtitles = true
	var seed_value: int = _arg("seed", "81").to_int()
	Game.new_game(seed_value)
	Rng.configure(seed_value, 1)
	if _met:
		AmbushReveal.mark_all_seen()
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
	_p.set_look(0.0, 0.02)
	_p.invulnerable_left = 1.0e9
	YardFights.arm_off_hand(_p, OffHand.Kind.LANTERN)
	_p.set_lantern_lit(_arg("lantern", "0") == "1")
	_p.camera.make_current()
	_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	var until: int = Time.get_ticks_usec() + int(SETTLE_S * 1.0e6)
	while Time.get_ticks_usec() < until:
		await get_tree().process_frame
	_dir = WaveDirector.start(arena, _p, _tell_scale, _type)
	if not _met and _dir.reveal_owed == &"":
		_fail("no reveal is due for " + _type)
		return
	_last_usec = Time.get_ticks_usec()
	_running = true


func _physics_process(_delta: float) -> void:
	if not _running:
		return
	if _mist_t < 0.0 and (_dir.reveal_runner != null or _dir.mist.strength > 0.0):
		_mist_t = _dir.time_s
		if _met:
			AmbushReveal.find_spot(_dir)     # the director asks once here before a reveal: the same draws, so the same spot later
	if _looked:
		return
	if not _met:
		if _dir.reveal != null:
			_look_at_figure(_dir.reveal.figure.global_position)
	elif _mist_t >= 0.0 and _dir.time_s >= _mist_t + AmbushTuning.load_default().reveal_darkness_in_s * _tell_scale:
		var spot: Vector3 = AmbushReveal.find_spot(_dir)     # its own random stream: the spot the reveal run stands him on
		if spot == Vector3.INF:
			_fail("no spot to look at")
			return
		_look_at_figure(spot)


## As ambush_reveal_capture: the figure a little off the middle.
func _look_at_figure(at: Vector3) -> void:
	var to: Vector3 = at - _p.global_position
	_p.set_look(atan2(-to.x, -to.z) + deg_to_rad(8.0), 0.04)
	_looked = true
	_spawn_frame = _frames.size()     # the frame now being made: its physics tick built the body
	print("[BENCH] look at figure dist=%.1f pos=%s" % [to.length(), str(at)])


func _process(_delta: float) -> void:
	if float(Time.get_ticks_usec() - _start_usec) / 1.0e6 > _limit_s:
		_fail("time limit of %.0f s reached" % _limit_s)
		return
	if not _running:
		return
	if get_tree().paused:
		_fail("the game paused itself")
		return
	var now: int = Time.get_ticks_usec()
	_frames.append({
		"t_s": _dir.time_s,
		"ms": float(now - _last_usec) / 1000.0,
		"gpu": RenderingServer.viewport_get_measured_render_time_gpu(_rid),
		"cpu": RenderingServer.viewport_get_measured_render_time_cpu(_rid),
		"phase": _phase(),
		"wall_usec": now,
	})
	_last_usec = now
	if _dir.phase != WaveDirector.Phase.TELL and _dir.fight_time_s >= BURST_S:
		_finish()


func _phase() -> String:
	if _dir.phase != WaveDirector.Phase.TELL:
		return "burst"
	if _dir.reveal_runner != null and not _dir.reveal_runner.finished:
		var r: AmbushReveal = _dir.reveal
		if r == null:
			return "darkness"
		if r.level >= FULL_LEVEL:
			_peaked = true
			return "hold"
		return "shaft_out" if _peaked else "shaft_in"
	return "lift" if _mist_t >= 0.0 else "before"


func _finish() -> void:
	_running = false
	set_process(false)
	set_physics_process(false)
	for f: Dictionary in _frames:
		var t: float = f["t_s"]
		if f["phase"] == "before" and (_mist_t < 0.0 or t < _mist_t - BEFORE_S):
			f["phase"] = "earlier"
	var stats: Dictionary = {}
	var missing: Array[String] = []
	for phase: String in PHASES:
		var s: Dictionary = _stats(phase)
		stats[phase] = s
		var n: int = s["frames"]
		if n == 0 and (not _met or MET_PHASES.has(phase)):
			missing.append(phase)
		print("[BENCH] phase=%s frames=%d ms_median=%.2f ms_p99=%.2f ms_max=%.2f gpu_median=%.2f gpu_p99=%.2f gpu_max=%.2f" % [
				phase, n, s["ms_median"], s["ms_p99"], s["ms_max"], s["gpu_median"], s["gpu_p99"], s["gpu_max"]])
	if not _met:
		var dark: Dictionary = stats["darkness"]
		var began_s: float = -1.0
		var at_s: float = -1.0
		for f: Dictionary in _frames:
			if f["phase"] == "darkness":
				began_s = f["t_s"] if began_s < 0.0 else began_s
				if at_s < 0.0 and f["ms"] == dark["ms_max"]:
					at_s = f["t_s"]
		print("[BENCH] darkness slowest_frame_ms=%.2f offset_s=%.2f (into the dark; the figure is built in it, out of sight)" % [dark["ms_max"], at_s - began_s])
	var spawn: Dictionary = _spawn_slowest()
	if not spawn.is_empty():
		print("[BENCH] %s slowest_frame_ms=%.2f offset_s=%.2f gpu=%.2f cpu=%.2f" % [
				"figure_spawn" if not _met else "figure_spawn(met: same moment, no figure)", spawn["ms"], spawn["offset_s"], spawn["gpu"], spawn["cpu"]])
	var adapter: String = RenderingServer.get_video_adapter_name()
	var rendered: Vector2 = get_viewport().get_texture().get_size()
	print("[BENCH] adapter=%s" % adapter)
	print("[BENCH] size=%dx%d type=%s met=%d lantern=%s quality=high tell_scale=%.2f" % [
			int(rendered.x), int(rendered.y), _type, 1 if _met else 0, _arg("lantern", "0"), _tell_scale])
	for f: Dictionary in _frames:
		f.erase("wall_usec")
	var file: FileAccess = FileAccess.open(_out.path_join("bench.json"), FileAccess.WRITE)
	if file == null:
		_fail("cannot write bench.json")
		return
	file.store_string(JSON.stringify({"adapter": adapter, "godot": Engine.get_version_info()["string"], "type": String(_type), "met": _met,
			"lantern": _arg("lantern", "0") == "1", "quality": "high", "tell_scale": _tell_scale, "size": [int(rendered.x), int(rendered.y)],
			"phases": stats, "figure_spawn": spawn, "frames": _frames}, " "))
	file.close()
	if not missing.is_empty():
		_fail("phases without frames: " + ", ".join(missing))
		return
	print("[CAPTURE] done shots=0")          # the marker tools/gd.py asks of every capture
	get_tree().quit()


func _stats(phase: String) -> Dictionary:
	var ms: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	for f: Dictionary in _frames:
		if f["phase"] == phase:
			ms.append(f["ms"])
			gpu.append(f["gpu"])
			cpu.append(f["cpu"])
	var out: Dictionary = {"frames": ms.size()}
	for pair: Array in [["ms", ms], ["gpu", gpu], ["cpu", cpu]]:
		var key: String = pair[0]
		var list: Array[float] = pair[1]
		list.sort()
		var n: int = list.size()
		out[key + "_median"] = list[n / 2] if n > 0 else 0.0
		out[key + "_p99"] = list[ceili(float(n) * 0.99) - 1] if n > 0 else 0.0      # nearest rank
		out[key + "_max"] = list[n - 1] if n > 0 else 0.0
	return out


## The slowest frame within SPAWN_WINDOW_S (real time) of the figure's spawn.
func _spawn_slowest() -> Dictionary:
	if _spawn_frame < 0 or _spawn_frame >= _frames.size():
		return {}
	var at: int = _frames[_spawn_frame]["wall_usec"]
	var worst: Dictionary = {}
	for f: Dictionary in _frames:
		var t: int = f["wall_usec"]
		var off: float = float(t - at) / 1.0e6
		var ms: float = f["ms"]
		var worst_ms: float = worst.get("ms", -1.0)
		if (absf(off) <= SPAWN_WINDOW_S or f == _frames[_spawn_frame]) and ms > worst_ms:
			worst = {"ms": ms, "offset_s": off, "gpu": f["gpu"], "cpu": f["cpu"]}
	return worst
