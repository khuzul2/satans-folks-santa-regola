extends Node
## Frame times of the exact-cuts trial on a real GPU, in a normal window in the combat yard (about 2 minutes):
##   godot --path <project> res://tools/capture/exact_perf.tscn -- --exact-perf      (or: godot --path <project> -- --exact-perf)
## Cases: 1 and 8 brigands with the switch off, on without wounds, on with 6 wounds each; 8 brigands each cut open (the right
## arm off: the dark-inside pass and the pieces are drawn); 16 mixed human enemies off and with 6 wounds each (by real
## blows); then severing cuts (the frame spike of each). After --limit=240 seconds it writes
## what it has and quits. Prints a table of whole-frame, CPU and GPU milliseconds (median / p95 / max) and writes JSON.
## Args: --size=2560x1440  --frames=300 (measured per case)  --warmup=60  --cuts=6  --limit=240  --only=16 (just the cases of that many)  --out=<file.json>
## CPU is the render thread's work of each frame only (the viewport's render time plus the frame setup time): the engine's
## process and physics monitors are worst values refreshed about once a second, so game logic is not in it. GPU is the
## viewport's render time.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const BRIGAND: StringName = &"en_brigand"
const WOUNDS: int = 6
## (actor, variant): every human body, for the case of sixteen
const MIXED: Array[Array] = [[&"en_brigand", 0], [&"en_brigand", 1], [&"en_brigand", 2], [&"en_elite_brigand", 0],
	[&"en_watchman", 0], [&"en_villager", 0], [&"en_villager", 3], [&"en_penitent", 0], [&"en_sister", 0], [&"en_thrall", 0],
	[&"en_cross_bearer", 0], [&"en_struck", 1], [&"en_elite_struck", 0], [&"en_revived", 0], [&"en_revived", 2], [&"en_elite_revived", 0]]

var _arena: CombatArena
var _p: Player
var _spawn: Vector3
var _size: Vector2i = Vector2i(2560, 1440)
var _frames_per_case: int = 300
var _warmup: int = 60
var _cuts: int = 6
var _out: String = "user://exact_perf.json"
var _rid: RID
var _limit_s: float = 240.0
var _started_ms: int = 0
var _done_cases: Array[Dictionary] = []
var _done: bool = false
var _only: int = 0


func _ready() -> void:
	for raw: String in OS.get_cmdline_user_args():
		var pair: PackedStringArray = raw.trim_prefix("--").split("=")
		if pair.size() < 2:
			continue
		match pair[0]:
			"size":
				var xy: PackedStringArray = pair[1].split("x")
				_size = Vector2i(xy[0].to_int(), xy[1].to_int())
			"frames":
				_frames_per_case = maxi(pair[1].to_int(), 1)
			"warmup":
				_warmup = maxi(pair[1].to_int(), 0)
			"cuts":
				_cuts = maxi(pair[1].to_int(), 0)
			"only":
				_only = pair[1].to_int()
			"limit":
				_limit_s = maxf(pair[1].to_float(), 1.0)
			"out":
				_out = pair[1]
	_started_ms = Time.get_ticks_msec()
	_run.call_deferred()


func _process(_delta: float) -> void:
	if not _done and float(Time.get_ticks_msec() - _started_ms) / 1000.0 > _limit_s:
		print("[PERF] time limit of %.0f s reached: writing what there is" % _limit_s)
		_done = true
		_report(_done_cases, {})
		get_tree().quit()


func _run() -> void:
	var window: Window = get_window()
	window.mode = Window.MODE_WINDOWED
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = _size
	window.position = Vector2i.ZERO
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	add_child(_arena)
	_p = _arena.player
	_p.input.capture_mouse(false)
	_p.set_physics_process(false)
	_spawn = _p.global_position + Vector3(0.0, 0.05, 6.0)
	_p.global_position = _spawn
	_p.set_look(0.0, -0.12)
	_p.set_lantern_lit(true)
	_p.combat.equip_slot(4)
	_p.camera.make_current()
	BloodFx.ensure(_arena)
	_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	await _wait(30)
	for count: int in [1, 8]:
		for mode: int in ([0, 1, 2] if count == 1 else [0, 1, 2, 3]):
			if _only == 0 or _only == count:
				_done_cases.append(await _case(count, mode))
	for mode: int in [0, 2]:
		if _only == 0 or _only == MIXED.size():
			_done_cases.append(await _case(MIXED.size(), mode))
	var cuts: Dictionary = await _severing()
	if _done:
		return
	_done = true
	_report(_done_cases, cuts)
	get_tree().quit()


func _wait(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _brigands(count: int) -> Array[CombatActor]:
	YardFights.clear(_arena)
	DismemberGuard.clear()                # limbs of the case before are not measured in this one
	await _wait(5)
	var out: Array[CombatActor] = []
	for i: int in range(count):
		var at: Vector3 = _spawn + Vector3(0.0, 0.0, -1.5)
		if count > 1:
			at = _spawn + Vector3((float(i % 4) - 1.5) * 0.9, 0.0, -2.2 - 1.2 * floorf(float(i) / 4.0))
		var id: StringName = BRIGAND
		var variant: int = 0
		if count == MIXED.size():
			id = MIXED[i][0]
			variant = MIXED[i][1]
		var foe: CombatActor = YardFights.spawn_one(_arena, id, at, _spawn, variant)
		out.append(foe)
	await _wait(2)
	for i: int in range(20):
		await get_tree().physics_frame
	for foe: CombatActor in out:
		foe.set_physics_process(false)
	return out


## mode 0: switch off; 1: on, no wounds; 2: on, WOUNDS wounds each; 3: on, each body cut open.
func _case(count: int, mode: int) -> Dictionary:
	ExactCuts.enabled = mode > 0
	var foes: Array[CombatActor] = await _brigands(count)
	var mixed: bool = count == MIXED.size()
	var wounds: int = 0
	if mode > 0:
		for foe: CombatActor in foes:
			var exact: ExactBody = ExactBody.of(foe)
			if mode == 3:
				ExactCutProbe.sever_right_arm(foe, exact, _p.camera.global_position)
				exact.flush()
				wounds += exact.wounds.count()
			elif mode == 2 and mixed:
				wounds += ExactCutProbe.six(foe)
			elif mode == 2:
				_wound_up(exact.wounds, (foe.get_node("Dismemberment") as Dismemberment).body_mesh())
				wounds += exact.wounds.count()
	await _wait(_warmup)
	var ticks: int = Engine.get_physics_frames()
	ExactWounds.tick_usec = 0
	var samples: Array[PackedFloat32Array] = await _measure(_frames_per_case)
	ticks = maxi(Engine.get_physics_frames() - ticks, 1)
	var tick_ms: float = float(ExactWounds.tick_usec) / 1000.0 / float(ticks)
	var label: String = "%d %s%s, %s" % [count, "mixed enemie" if mixed else "brigand", "" if count == 1 else "s",
			["switch off", "on, no wounds", "on, %d wounds each" % WOUNDS, "on, each body cut open"][mode]]
	print("[PERF] measured %s: %d wounds in all, wound update %.3f ms per physics tick (%d ticks)" % [label, wounds, tick_ms, ticks])
	return {"case": label, "brigands": count, "switch": mode > 0, "wounds": WOUNDS if mode == 2 else 0,
			"wounds_in_all": wounds, "wound_tick_ms": snappedf(tick_ms, 0.0001),
			"frame": _stats(samples[0]), "cpu_render": _stats(samples[1]), "gpu": _stats(samples[2])}


## [whole frame, CPU, GPU] milliseconds of each of the next `n` frames.
func _measure(n: int) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	await get_tree().process_frame
	var last: int = Time.get_ticks_usec()
	for i: int in range(n):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		out[0].append(float(now - last) / 1000.0)
		last = now
		out[1].append(RenderingServer.viewport_get_measured_render_time_cpu(_rid) + RenderingServer.get_frame_setup_time_cpu())
		out[2].append(RenderingServer.viewport_get_measured_render_time_gpu(_rid))
	return out


## Severing cuts, one fresh brigand each: the longest frame of the 30 from the blow on, against the median before it.
func _severing() -> Dictionary:
	ExactCuts.enabled = true
	var spikes: PackedFloat32Array = PackedFloat32Array()
	var before: PackedFloat32Array = PackedFloat32Array()
	var main_ms: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(_cuts):
		var foe: CombatActor = (await _brigands(1))[0]
		var exact: ExactBody = ExactBody.of(foe)
		await _wait(mini(_warmup, 30))
		var calm: Array[PackedFloat32Array] = await _measure(mini(_frames_per_case, 30))
		var calm_median: float = _stats(calm[0])["median"]
		before.append(calm_median)
		var start: int = Time.get_ticks_usec()
		_sever(foe, exact)
		main_ms.append(float(Time.get_ticks_usec() - start) / 1000.0)
		var after: Array[PackedFloat32Array] = await _measure(30)
		# the frame of the blow holds the main-thread work of the hit: it ran before the first of these frames began
		var worst: float = main_ms[main_ms.size() - 1] + after[0][0]
		for ms: float in after[0]:
			worst = maxf(worst, ms)
		spikes.append(worst)
		print("[PERF] cut %d: worst frame %.1f ms (median before %.1f)" % [i + 1, worst, before[before.size() - 1]])
	if spikes.is_empty():
		return {}
	return {"cuts": _cuts, "worst_frame": _stats(spikes), "median_frame_before": _stats(before), "hit_call": _stats(main_ms)}


static func _stats(values: PackedFloat32Array) -> Dictionary:
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	if n == 0:
		return {"median": 0.0, "p95": 0.0, "max": 0.0}
	return {"median": snappedf(sorted[floori(float(n) / 2.0)], 0.01),
			"p95": snappedf(sorted[mini(ceili(float(n) * 0.95) - 1, n - 1)], 0.01), "max": snappedf(sorted[n - 1], 0.01)}


static func _text(value: Variant) -> String:
	var s: Dictionary = value
	return "%7.2f /%7.2f /%7.2f" % [s["median"], s["p95"], s["max"]]


func _report(cases: Array[Dictionary], cuts: Dictionary) -> void:
	var size: Vector2i = get_viewport().get_visible_rect().size
	var adapter: String = RenderingServer.get_video_adapter_name()
	print("[PERF] %s, %dx%d, %d frames a case; milliseconds as median / p95 / max" % [adapter, size.x, size.y, _frames_per_case])
	print("[PERF] %-30s | %-25s | %-25s | %-25s" % ["case", "frame", "CPU (render only)", "GPU"])
	for c: Dictionary in cases:
		print("[PERF] %-30s | %s | %s | %s" % [c["case"], _text(c["frame"]), _text(c["cpu_render"]), _text(c["gpu"])])
	if not cuts.is_empty():
		var calm: Dictionary = cuts["median_frame_before"]
		print("[PERF] %d severing cuts: worst frame %s; median frame before %.2f; the hit call itself %s" % [cuts["cuts"],
				_text(cuts["worst_frame"]), calm["median"], _text(cuts["hit_call"])])
	var data: Dictionary = {"adapter": adapter, "width": size.x, "height": size.y, "frames": _frames_per_case,
			"cases": cases, "severing": cuts}
	var file: FileAccess = FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		print("[PERF] FAIL could not write ", _out)
		return
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	print("[PERF] done, JSON at ", ProjectSettings.globalize_path(_out))


## Six gashes through the rest mesh: chest, belly, both upper arms, both thighs.
func _wound_up(exact: ExactWounds, body: MeshInstance3D) -> void:
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var lines: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(0.13, 1.40), Vector2(0.01, 1.31), Vector2(-0.11, 1.20)]),
		PackedVector2Array([Vector2(-0.10, 1.12), Vector2(0.0, 1.09), Vector2(0.10, 1.10)]),
		PackedVector2Array([Vector2(0.325, 1.48), Vector2(0.345, 1.45), Vector2(0.362, 1.41)]),
		PackedVector2Array([Vector2(-0.325, 1.48), Vector2(-0.345, 1.45), Vector2(-0.362, 1.41)]),
		PackedVector2Array([Vector2(0.06, 0.74), Vector2(0.11, 0.70), Vector2(0.16, 0.66)]),
		PackedVector2Array([Vector2(-0.06, 0.66), Vector2(-0.11, 0.70), Vector2(-0.16, 0.74)])]
	for line: PackedVector2Array in lines:
		var w: ExactWound = ExactCutProbe.wound(body, arrays, line, Vector3(0.0, 0.0, -1.0), 0.013, 0.8, 25.0)
		if w != null:
			exact.add(w)
	exact.tick(0.0)


## Takes the right upper arm off with a flat blow, as a killing blow in Ire would.
func _sever(foe: CombatActor, exact: ExactBody) -> void:
	ExactCutProbe.sever_right_arm(foe, exact, _p.camera.global_position)
