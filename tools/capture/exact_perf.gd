extends Node
## Frame times of the exact-cuts trial on a real GPU, in a normal window in the combat yard (about 2 minutes):
##   godot --path <project> res://tools/capture/exact_perf.tscn -- --exact-perf      (or: godot --path <project> -- --exact-perf)
## Cases: 1 and 8 brigands with the switch off, on without wounds, on with 6 wounds each; 8 brigands each cut open (the right
## arm off: the dark-inside pass and the pieces are drawn); 16 mixed human enemies off and with 6 wounds each (by real
## blows); then severing cuts (the frame spike of each); then full heavy club blows to the head and body of fresh brigands
## and villagers through the player's own commands, with 8 wounded brigands behind (frame spike, blow to wound, blow to
## dent, dents dropped for coming later than dent_late_s). After --limit=240 seconds it writes what it has and quits. Prints a table of whole-frame, CPU and GPU milliseconds (median / p95 / max) and writes JSON.
## --exact=0: the club blows with the exact cuts off.
## --trace prints, for each of the 30 frames from a club blow on, the whole frame, the scripts of its physics ticks and of
## its idle step (first node to last), the render thread and the GPU, and what the exact cuts did in it (ExactBody.record).
## On Windows send the output to NUL and read godot.log: one print() to a redirected file takes 3 to 17 ms and spoils the numbers.
## Args: --size=2560x1440  --frames=300 (measured per case)  --warmup=60  --cuts=6  --club=6 (club blows, 0 = none)  --limit=240  --gore=normal|high|extreme  --only=16 (just the cases of that many)  --out=<file.json>
## CPU is the render thread's work of each frame only (the viewport's render time plus the frame setup time): the engine's
## process and physics monitors are worst values refreshed about once a second, so game logic is not in it. GPU is the
## viewport's render time.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const BRIGAND: StringName = &"en_brigand"
const WOUNDS: int = 6
const PIPELINES: Dictionary[Performance.Monitor, String] = {Performance.PIPELINE_COMPILATIONS_CANVAS: "canvas",
		Performance.PIPELINE_COMPILATIONS_MESH: "mesh", Performance.PIPELINE_COMPILATIONS_SURFACE: "surface",
		Performance.PIPELINE_COMPILATIONS_DRAW: "draw", Performance.PIPELINE_COMPILATIONS_SPECIALIZATION: "special"}
const CLUB_SLOT: int = 2
const HOLD_TICKS: int = 40               # attack held this long: past feel.heavy_full_s, so the release is a full heavy
const APART_S: float = 0.7
const CLUB_AT_M: float = 0.95
## (actor, part aimed at), taken in turn
const CLUB_FOES: Array[Array] = [[&"en_brigand", Enums.BodyPart.HEAD], [&"en_villager", Enums.BodyPart.TORSO],
	[&"en_brigand", Enums.BodyPart.TORSO], [&"en_villager", Enums.BodyPart.HEAD]]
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
var _club: int = 6
var _cut_result: Dictionary = {}
var _clubbed: Array[Dictionary] = []
var _driving: bool = false
var _swing_tick: int = -1                # ticks since the press; -1: no swing asked for
var _victim: CombatActor = null
var _hit_us: int = 0                     # the start of the physics tick in which the blow landed; 0: not yet
var _hit_part: int = -1
var _crush: ExactBody.Crush = null
var _trace: bool = false
var _marks: Array[Mark] = []
var _seen_stats: Dictionary[String, int] = {}
var _pipelines: Dictionary[Performance.Monitor, int] = {Performance.PIPELINE_COMPILATIONS_CANVAS: 0,
		Performance.PIPELINE_COMPILATIONS_MESH: 0, Performance.PIPELINE_COMPILATIONS_SURFACE: 0,
		Performance.PIPELINE_COMPILATIONS_DRAW: 0, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION: 0}
var _exact: bool = true


## Two of these, run before and after every other node, take the time of the scripts between them.
class Mark extends Node:
	var first: Mark = null               # null: this is the first
	var at_us: int = 0
	var physics_us: int = 0              # since they were last read
	var idle_us: int = 0
	var ticks: int = 0

	func _physics_process(_delta: float) -> void:
		at_us = Time.get_ticks_usec()
		if first != null:
			physics_us += at_us - first.at_us
			ticks += 1

	func _process(_delta: float) -> void:
		at_us = Time.get_ticks_usec()
		if first != null:
			idle_us += at_us - first.at_us


func _ready() -> void:
	for raw: String in OS.get_cmdline_user_args():
		_trace = _trace or raw == "--trace"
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
			"club":
				_club = maxi(pair[1].to_int(), 0)
			"exact":
				_exact = pair[1] != "0"
			"only":
				_only = pair[1].to_int()
			"gore":
				DismemberGuard.gore_level = maxi(["normal", "high", "extreme"].find(pair[1]), 0) as DismemberGuard.Gore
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
		_report(_done_cases, _cut_result)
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
	if _trace:
		for i: int in range(2):
			var mark: Mark = Mark.new()
			mark.first = _marks[0] if i == 1 else null
			mark.process_priority = -100000 if i == 0 else 100000
			mark.process_physics_priority = mark.process_priority
			add_child(mark)
			_marks.append(mark)
	await _wait(30)
	for count: int in [1, 8]:
		for mode: int in ([0, 1, 2] if count == 1 else [0, 1, 2, 3]):
			if _only == 0 or _only == count:
				_done_cases.append(await _case(count, mode))
	for mode: int in [0, 2]:
		if _only == 0 or _only == MIXED.size():
			_done_cases.append(await _case(MIXED.size(), mode))
	_cut_result = await _severing()
	await _clubbing()
	if _done:
		return
	_done = true
	_report(_done_cases, _cut_result)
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


## Full heavy club blows by the player's own commands, one fresh body each, at least APART_S apart.
func _clubbing() -> void:
	if _club == 0 or _done:
		return
	ExactCuts.enabled = _exact
	YardFights.clear(_arena)
	DismemberGuard.clear()
	await _wait(5)
	var crowd: Array[CombatActor] = []
	for i: int in range(8):
		var at: Vector3 = _spawn + Vector3((float(i % 4) - 1.5) * 0.9, 0.0, -3.2 - 1.2 * floorf(float(i) / 4.0))
		crowd.append(YardFights.spawn_one(_arena, BRIGAND, at, _spawn, i % 3))
	await _wait(2)
	for i: int in range(20):
		await get_tree().physics_frame
	for foe: CombatActor in crowd:
		foe.set_physics_process(false)
		if _exact:
			_wound_up(ExactBody.of(foe).wounds, (foe.get_node("Dismemberment") as Dismemberment).body_mesh())
	_p.global_position = _spawn
	_p.combat.cancel()
	_p.combat.equip_slot(CLUB_SLOT)
	_p.hit_landed.connect(_on_club_hit)
	Audio.unpack_sounds()                        # (a headless run does not by itself)
	ReadySounds.finish(true)
	_driving = true
	get_tree().physics_frame.connect(_drive)
	await _wait(maxi(_warmup, 30))
	var last_blow_ms: int = 0
	for i: int in range(_club):
		if _done:
			break
		var blow: Dictionary = await _club_blow(i, last_blow_ms)
		last_blow_ms = Time.get_ticks_msec()
		_clubbed.append(blow)
		print("[PERF] club %d: %s" % [i + 1, _club_line(blow)])
		if _victim != null:
			_victim.queue_free()
			_victim = null
		DismemberGuard.clear()
	_driving = false
	get_tree().physics_frame.disconnect(_drive)
	_p.hit_landed.disconnect(_on_club_hit)


func _drive() -> void:
	if not _driving:
		return
	var held: Array[StringName] = []
	var pressed: Array[StringName] = []
	if _swing_tick >= 0:
		if _swing_tick < HOLD_TICKS:
			held.append(InputActions.ATTACK)
		if _swing_tick == 0:
			pressed.append(InputActions.ATTACK)
		_swing_tick += 1
	var start: int = Time.get_ticks_usec()
	var had_hit: bool = _hit_part >= 0
	_p.stamina.winded_left = 0.0
	_p.feed(PlayerCommand.make(Vector2.ZERO, held, pressed))
	_p._physics_process(1.0 / float(Engine.physics_ticks_per_second))
	if not had_hit and _hit_part >= 0:
		_hit_us = start
		ExactBody.record("blow", Time.get_ticks_usec() - start)      # the player's tick in which the club lands


func _on_club_hit(_info: HitInfo, result: HitResult, _point: Vector3) -> void:
	if _hit_part >= 0 or _victim == null:
		return
	_hit_part = result.part
	var exact: ExactBody = _victim.get_node_or_null(ExactBody.NAME) as ExactBody
	_crush = exact._crushes.back() if exact != null and not exact._crushes.is_empty() else null


func _club_blow(index: int, last_blow_ms: int) -> Dictionary:
	var id: StringName = CLUB_FOES[index % CLUB_FOES.size()][0]
	var part: int = CLUB_FOES[index % CLUB_FOES.size()][1]
	_victim = YardFights.spawn_one(_arena, id, _spawn + Vector3(0.0, 0.0, -CLUB_AT_M), _spawn, 0)
	_p.global_position = _spawn
	_p.set_look(0.0, -0.12)
	await _wait(2)
	for i: int in range(3):
		await get_tree().physics_frame
	_victim.set_physics_process(false)
	var looked: bool = false
	for zone: HitZone in _victim.zones:          # only the part aimed at takes this blow, and the view is on it
		if zone.part != part:
			zone.collision_layer = 0             # (an overhand club meets the head on its way to the trunk)
		elif not looked:
			looked = true
			var shape: Node3D = zone.find_children("*", "CollisionShape3D", true, false)[0] as Node3D
			var to: Vector3 = shape.global_position - _p.camera.global_position
			_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	var calm: Array[PackedFloat32Array] = await _measure(30)
	# the swing before is over (a press in its recovery would be lost), and APART_S since its blow
	while not _done and (_p.combat.phase != PlayerCombat.Phase.NONE or float(Time.get_ticks_msec() - last_blow_ms) * 0.001 < APART_S):
		await get_tree().process_frame
	_p.stamina.value = 100.0
	_hit_us = 0
	_hit_part = -1
	_crush = null
	ExactBody.stats.erase("dent")
	_swing_tick = 0
	var worst: float = 0.0
	var frames: int = 0
	var wound_ms: float = -1.0
	var dent_ms: float = -1.0
	var gone_ms: float = -1.0
	var asked_us: int = Time.get_ticks_usec()
	var last: int = asked_us
	while not _done:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		var frame_ms: float = float(now - last) / 1000.0
		last = now
		if _hit_us == 0:
			if _trace:
				_print_frame(0, 0.0)                # (read and thrown away)
			if now - asked_us > 5000000:
				break                               # it missed
			continue
		var since: float = float(now - _hit_us) / 1000.0
		if frames < 30:
			worst = maxf(worst, frame_ms)
			frames += 1
			if _trace:
				_print_frame(frames, frame_ms)
		var exact: ExactBody = _victim.get_node_or_null(ExactBody.NAME) as ExactBody
		var booked: bool = _crush != null and exact != null and exact._crushes.has(_crush)
		if wound_ms < 0.0 and _crush != null and (_crush.shown or not booked):
			wound_ms = since
		if dent_ms < 0.0 and ExactBody.stats.has("dent"):
			dent_ms = since
		if gone_ms < 0.0 and not booked:
			gone_ms = since
		if frames >= 30 and (gone_ms >= 0.0 or since > 2000.0):
			break
	_swing_tick = -1
	# dropped: there was a dent to show and it was not, the blow's work having ended too late
	var dropped: bool = _crush != null and _crush.smash != null and dent_ms < 0.0 and gone_ms >= 0.0
	return {"actor": String(id), "aimed": Enums.BodyPart.keys()[part],
			"hit": Enums.BodyPart.keys()[_hit_part] if _hit_part >= 0 else "MISS", "calm_frame_ms": _stats(calm[0])["median"],
			"worst_frame_ms": snappedf(worst, 0.01), "wound_ms": snappedf(wound_ms, 0.1), "dent_ms": snappedf(dent_ms, 0.1),
			"dent_dropped": dropped, "full_heavy": _p.combat.charge >= 1.0}


func _print_frame(number: int, frame_ms: float) -> void:
	var did: PackedStringArray = PackedStringArray()
	for stage: String in ExactBody.stats:
		var list: PackedInt32Array = ExactBody.stats[stage]
		var from: int = _seen_stats[stage] if _seen_stats.has(stage) else 0
		if from > list.size():                            # (the list was begun anew)
			from = 0
		for i: int in range(from, list.size()):
			did.append("%s %.1f" % [stage, float(list[i]) / 1000.0])
		_seen_stats[stage] = list.size()
	for kind: Performance.Monitor in PIPELINES:
		var made: int = roundi(Performance.get_monitor(kind))
		if made > _pipelines[kind]:
			did.append("%d pipelines (%s)" % [made - _pipelines[kind], PIPELINES[kind]])
		_pipelines[kind] = made
	var last: Mark = _marks[1]
	if number > 0 and (frame_ms > 4.0 or not did.is_empty()):
		print("[TRACE] frame %2d %6.1f ms: %d ticks %5.1f, idle %4.1f, render %4.1f, gpu %4.1f | %s" % [number, frame_ms, last.ticks,
				float(last.physics_us) / 1000.0, float(last.idle_us) / 1000.0,
				RenderingServer.viewport_get_measured_render_time_cpu(_rid) + RenderingServer.get_frame_setup_time_cpu(),
				RenderingServer.viewport_get_measured_render_time_gpu(_rid), ", ".join(did)])
	last.ticks = 0
	last.physics_us = 0
	last.idle_us = 0


static func _club_line(b: Dictionary) -> String:
	return "%-11s aimed %-5s hit %-5s worst frame %6.1f ms (median before %5.1f), wound %6.1f ms, dent %6.1f ms%s%s" % [b["actor"],
			b["aimed"], b["hit"], b["worst_frame_ms"], b["calm_frame_ms"], b["wound_ms"], b["dent_ms"],
			", DENT DROPPED" if b["dent_dropped"] else "", "" if b["full_heavy"] else ", NOT a full heavy"]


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
	var summary: PackedStringArray = PackedStringArray()
	for c: Dictionary in cases:
		var frame: Dictionary = c["frame"]
		summary.append("%s %.1f/%.1f/%.1f" % [c["case"], frame["median"], frame["p95"], frame["max"]])
	if not cuts.is_empty():
		var worst: Dictionary = cuts["worst_frame"]
		summary.append("cuts worst %.1f/%.1f/%.1f" % [worst["median"], worst["p95"], worst["max"]])
	if not _clubbed.is_empty():
		print("[PERF] %d full heavy club blows (dent_late_s %.2f):" % [_clubbed.size(), ExactCuts.tuning().dent_late_s])
		var spikes: PackedFloat32Array = PackedFloat32Array()
		var dropped: int = 0
		var missed: int = 0
		var wound_most: float = 0.0
		var dent_most: float = 0.0
		for b: Dictionary in _clubbed:
			print("[PERF]   %s" % _club_line(b))
			var spike: float = b["worst_frame_ms"]
			var wound: float = b["wound_ms"]
			var dent: float = b["dent_ms"]
			spikes.append(spike)
			dropped += 1 if b["dent_dropped"] else 0
			missed += 1 if b["hit"] == "MISS" else 0
			wound_most = maxf(wound_most, wound)
			dent_most = maxf(dent_most, dent)
		var worst: Dictionary = _stats(spikes)
		summary.append("club worst %.1f/%.1f/%.1f, wound <= %.0f ms, dent <= %.0f ms, %d dents dropped, %d missed" % [
				worst["median"], worst["p95"], worst["max"], wound_most, dent_most, dropped, missed])
	print("[PERF] summary (frame ms median/p95/max): %s" % "; ".join(summary))
	var data: Dictionary = {"adapter": adapter, "width": size.x, "height": size.y, "frames": _frames_per_case,
			"cases": cases, "severing": cuts, "club": _clubbed}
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
