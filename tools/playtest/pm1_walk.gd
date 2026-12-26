extends Node
## PM1-T1: scripted playtest of PM1 "First Night Walk" (studio/README.md) in the real game.
##
## README
## Boots res://scenes/main.tscn and drives the player ONLY through Player.feed(PlayerCommand): it turns
## toward waypoints at a human turn rate (look deltas, no rotation writes), walks, sprints, crouches,
## jumps, aims at doors and beds and presses interact. No teleports on the route; the clock is
## fast-forwarded only in the cycle segment (Clock.advance, the same call the running clock makes, so
## bells and days are announced) and through the debug console (`time`, `weather`, `dream`).
##
## Route: arrival (0,470) 18:30 -> south road (sprint, crouch, jumps, a trunk) -> crossroads (pause) ->
## gate -> lane -> inn door -> stair (sprint, jump) -> room door -> bed (interact spam) -> the Dream
## (7 places, wake at the altar) -> wake 05:00 -> bed again (must refuse) -> out of the inn -> square -> church door ->
## forge -> herbalist -> inn -> square -> rest of the cycle fast (bells, 21:00 night, storm, rain, lantern)
## -> `dream` console command (60 s idle exit, dream_skip).
##
## Watchdogs: STUCK (no 0.3 m progress toward the waypoint for 3 s; logs the position, tries to jump and
## strafe free, gives the waypoint up after 3 tries), FALL (no floor within 60 m below, or more than
## 1.5 m under the terrain outside buildings, or falling faster than 20 m/s), PERF every 5 s (frame ms
## p50/p95/max, GPU ms p50/p95/max, draw calls, primitives), BELL/PHASE/WEATHER/DAY/STAGE/FOCUS events.
## Screenshots every 40 m travelled and at every beat, one folder per beat group, under --out.
## Every line it prints starts with `[PT]`; the last one is `[PT] done`.
##
## Run (windowed, real GPU, holds the capture lock; about 20 minutes):
##   python tools/gd.py lock capture --wait 900 -- python tools/gd.py play res://tools/playtest/pm1_walk.tscn --out=<abs dir>
## Args: --out=DIR (required), --skip-idle (skip the 60 s Dream idle test), --quick-cycle (fewer cycle shots),
## --start=dream (bed triggered directly), --start=doors (PM1-T2: every Door in the game, through and back, plus a
## held-leaf test on each: placed in front of each door by a debug placement, then walked).
## PM1-T2 checks: LOOK (no view snap on the first look after every scripted view), WORLD (overworld hidden in the
## Dream and shown again after, sun/moon masks, rain node, ambience), first dawn clear until 12:00, day lantern,
## ruts and the forest road at 19:45/20:15 (debug placement there and back), wet ground on day 2.
## Contact sheets afterwards: python tools/capture/contact_sheet.py <out>/<group> --cols 4 --thumb 400

const MAIN: String = "res://scenes/main.tscn"
const SHOT_EVERY_M: float = 40.0
const STUCK_S: float = 3.0
const STUCK_PROGRESS_M: float = 0.3
const PERF_EVERY_S: float = 5.0
const TURN_RATE: float = 3.5               # rad/s, a calm mouse hand
const WALK_PITCH: float = -0.06            # eyes a little down the road
const MAX_WALL_S: float = 2400.0
const FAST_CLOCK_REAL_S_PER_FRAME: float = 3.0

var _out: String = ""
var _skip_idle: bool = false
var _quick_cycle: bool = false
var _start: String = ""
var _main: GameMain
var _p: Player
var _interactor: PlayerInteractor
var _cmds: DebugCommands
var _inn: Node3D
var _group: String = "1_opening"
var _shots: int = 0
var _dist_since_shot: float = 0.0
var _total_walked: float = 0.0
var _last_xz: Vector2 = Vector2.INF
var _start_ms: int = 0
var _last_tick_us: int = 0
var _skip_perf: int = 0
var _perf_acc: float = 0.0
var _win_frame: PackedFloat32Array = PackedFloat32Array()
var _win_gpu: PackedFloat32Array = PackedFloat32Array()
var _win_draws: PackedFloat32Array = PackedFloat32Array()
var _group_frame: Dictionary[String, PackedFloat32Array] = {}
var _group_gpu: Dictionary[String, PackedFloat32Array] = {}
var _group_draws: Dictionary[String, float] = {}
var _counts: Dictionary[String, int] = {}
var _bells: Array[String] = []
var _stages: Array[int] = []
var _held: Array[StringName] = []
var _fall_cooldown: float = 0.0
var _last_focus: StringName = &""
var _vp: RID
var _last_line: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--skip-idle":
			_skip_idle = true
		elif a.begins_with("--start="):
			_start = a.substr(8)
		elif a == "--quick-cycle":
			_quick_cycle = true
	if _out.is_empty():
		_out = ProjectSettings.globalize_path("res://captures/pm1-t1")
	DirAccess.make_dir_recursive_absolute(_out)
	_start_ms = Time.get_ticks_msec()
	_run.call_deferred()


# --- monitors ------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	var now_us: int = Time.get_ticks_usec()
	if _last_tick_us > 0 and _p != null and not get_tree().paused:
		var ms: float = float(now_us - _last_tick_us) / 1000.0
		if _skip_perf > 0:
			_skip_perf -= 1
		else:
			var gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(_vp)
			var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			_win_frame.append(ms)
			_win_gpu.append(gpu)
			_win_draws.append(draws)
			if not _group_frame.has(_group):
				_group_frame[_group] = PackedFloat32Array()
				_group_gpu[_group] = PackedFloat32Array()
				_group_draws[_group] = 0.0
			_group_frame[_group].append(ms)
			_group_gpu[_group].append(gpu)
			_group_draws[_group] = maxf(_group_draws[_group], draws)
			if ms > 33.4:
				_count("spike_33ms")
				print("[PT] SPIKE %.1f ms group=%s gpu=%.2f draws=%d pos=%s hour=%.2f after: %s" % [ms, _group, gpu, int(draws), _v3(_p.global_position), Clock.now_hours(), _last_line])
		_perf_acc += ms / 1000.0
		if _perf_acc >= PERF_EVERY_S:
			_perf_acc = 0.0
			_perf_line()
	_last_tick_us = now_us
	if Time.get_ticks_msec() - _start_ms > int(MAX_WALL_S * 1000.0):
		_log("WATCHDOG wall limit reached; quitting")
		_summary()
		get_tree().quit(2)


func _physics_process(delta: float) -> void:
	if _p == null or get_tree().paused:
		return
	var xz: Vector2 = Vector2(_p.global_position.x, _p.global_position.z)
	if _last_xz != Vector2.INF:
		var step: float = xz.distance_to(_last_xz)
		if step < 5.0:                       # bigger jumps are scripted placements (Dream, wake)
			_dist_since_shot += step
			_total_walked += step
	_last_xz = xz
	_fall_cooldown = maxf(_fall_cooldown - delta, 0.0)
	if _fall_cooldown > 0.0:
		return
	var why: String = _fall_reason()
	if not why.is_empty():
		_fall_cooldown = 2.0
		_count("fall")
		_log("FALL %s pos=%s vel=%s" % [why, _v3(_p.global_position), _v3(_p.velocity)])


func _fall_reason() -> String:
	if _p.velocity.y < -20.0:
		return "falling_fast"
	var from: Vector3 = _p.global_position + Vector3(0.0, 1.0, 0.0)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 61.0, Layers.WORLD | Layers.DOOR)
	q.exclude = [_p.get_rid()]
	var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "no_floor_below"
	if _p.global_position.y > -200.0:       # not in the Dream
		var ground: float = _main.ground_y(_p.global_position.x, _p.global_position.z)
		if _p.global_position.y < ground - 1.5 and not _in_building():
			return "below_terrain(ground=%.2f)" % ground
	return ""


func _in_building() -> bool:
	return Audio.ambience != null and Audio.ambience.indoors


func _perf_line() -> void:
	if _win_frame.is_empty():
		return
	_log("PERF group=%s frame_ms p50=%.2f p95=%.2f max=%.2f gpu_ms p50=%.2f p95=%.2f max=%.2f draws=%d prims=%d pos=%s hour=%.2f day=%d weather=%d lantern=%s" % [
		_group, _pct(_win_frame, 0.5), _pct(_win_frame, 0.95), _pct(_win_frame, 1.0),
		_pct(_win_gpu, 0.5), _pct(_win_gpu, 0.95), _pct(_win_gpu, 1.0), int(_pct(_win_draws, 1.0)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), _v3(_p.global_position),
		Clock.now_hours(), Clock.day(), int(Game.state.time.weather), str(_p.lantern.lit)])
	_win_frame.clear()
	_win_gpu.clear()
	_win_draws.clear()


func _pct(arr: PackedFloat32Array, q: float) -> float:
	if arr.is_empty():
		return 0.0
	var s: PackedFloat32Array = arr.duplicate()
	s.sort()
	var i: int = clampi(ceili(q * float(s.size())) - 1, 0, s.size() - 1)
	return s[i]


func _wire_signals() -> void:
	Bus.bell_rang.connect(func(b: Enums.Bell) -> void:
		var line: String = "%s@d%d_%05.2f" % [Enums.Bell.keys()[b], Clock.day(), Clock.now_hours()]
		_bells.append(line)
		_log("BELL %s" % line))
	Bus.phase_changed.connect(func(ph: Enums.Phase) -> void:
		_log("PHASE %s hour=%.2f" % [Enums.Phase.keys()[ph], Clock.now_hours()]))
	Bus.weather_changed.connect(func(w: Enums.Weather) -> void:
		_log("WEATHER %s hour=%.2f" % [Enums.Weather.keys()[w], Clock.now_hours()]))
	Bus.day_started.connect(func(d: int) -> void:
		_log("DAY %d hour=%.2f" % [d, Clock.now_hours()]))
	Bus.focus_changed.connect(func(k: StringName) -> void:
		_last_focus = k
		if not k.is_empty():
			_log("FOCUS %s" % k))
	_main.opening.stage_changed.connect(func(s: OpeningDirector.Stage) -> void:
		_stages.append(int(s))
		_log("STAGE %s hour=%.2f day=%d pos=%s" % [OpeningDirector.Stage.keys()[s], Clock.now_hours(), Clock.day(), _v3(_p.global_position)]))
	if Audio.bells != null:
		Audio.bells.stroke.connect(func(b: Enums.Bell, i: int) -> void:
			if i == 0:
				_log("BELL_STROKE first %s" % Enums.Bell.keys()[b]))


# --- the run -------------------------------------------------------------------------------------

func _run() -> void:
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE   # this harness runs ALWAYS; the game must pause like at the root
	add_child(_main)
	var t0: int = Time.get_ticks_msec()
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	_log("BOOT ready in %.1f s" % [float(Time.get_ticks_msec() - t0) / 1000.0])
	_p = _main.player
	_interactor = _p.get_node("PlayerInteractor") as PlayerInteractor
	_cmds = DebugCommands.new(get_tree())
	_inn = PlaceLoader.current(get_tree()).place(&"poi_inn")
	_wire_signals()
	_p.feed(PlayerCommand.new())
	_log("START pos=%s hour=%.2f day=%d lantern=%s weather=%d" % [_v3(_p.global_position), Clock.now_hours(), Clock.day(), str(_p.lantern.lit), int(Game.state.time.weather)])
	if _start == "pick":
		_log("START_AT pick: tp to the church lane (debug shortcut)")
		_console("tp -3 -27")
		await _wait_s(3.0)
		_group = "7_pick"
		await _through_door(_nearest_door(Vector2(0.0, -38.0), "church"), "church")
		await _walk_to(Vector2(0.0, -20.0), "to_herbalist")
		await _walk_to(Vector2(4.0, -6.0), "to_herbalist")
		await _walk_to(Vector2(-4.0, 4.0), "to_herbalist")
		await _walk_to(Vector2(-22.0, 8.0), "to_herbalist")
		await _walk_to(Vector2(-40.0, 28.0), "to_herbalist")
		await _walk_to(Vector2(-60.0, 42.0), "to_herbalist")
		await _through_door(_nearest_door(Vector2(-72.0, 50.0), "herbalist"), "herbalist")
		_summary()
		get_tree().quit()
		return
	if _start == "dreamcmd":
		# PM1-T2 repro: the `dream` command's view (yaw/pitch logged every frame for 90 frames).
		_group = "8_dreamcmd"
		await _settle(30)
		await _aim(Vector3(0.0, 4.0, 400.0))
		await _shot("before")
		await _lantern_test("before")
		_log("DCMD before yaw=%.3f pitch=%.3f" % [_p.rotation.y, _p.head.rotation.x])
		_console("dream")
		for i: int in range(90):
			await get_tree().physics_frame
			if i % 5 == 0:
				_log("DCMD f%d yaw=%.3f pitch=%.3f" % [i, _p.rotation.y, _p.head.rotation.x])
		await _shot("entry")
		_console("dream_skip")
		await _settle(30)
		_log("DCMD after skip yaw=%.3f pitch=%.3f" % [_p.rotation.y, _p.head.rotation.x])
		await _shot("after_skip")
		_summary()
		get_tree().quit()
		return
	if _start == "doors":
		await _door_sweep()
		_summary()
		get_tree().quit()
		return
	await _look_check("start")
	if _start == "dream":
		_log("START_AT dream: the bed is triggered directly (debug shortcut, no walk)")
		_main.sleep_spot.interactable.trigger(_p)
	else:
		await _opening_walk()
		await _inn_to_bed()
	await _dream()
	await _wake()
	await _village()
	await _cycle()
	await _dream_command()
	_summary()
	get_tree().quit()


func _opening_walk() -> void:
	_group = "1_opening"
	var arrival_ms: int = Time.get_ticks_msec()
	var h0: float = Clock.now_hours()
	await _settle(30)
	await _shot("start_1830")
	# Mode tests on the open road, each measured.
	await _measured_leg(Vector2(-5.0, 430.0), [], "walk")
	await _measured_leg(Vector2(1.0, 400.0), [InputActions.SPRINT], "sprint")
	await _measured_leg(Vector2(3.0, 390.0), [InputActions.CROUCH], "crouch")
	await _wait_s(0.6)
	await _jumps(3)
	await _walk_to(Vector2(6.0, 350.0), "road")
	await _trunk_test(Vector2(6.0, 350.0))
	await _walk_to(Vector2(3.0, 330.0), "road")
	await _walk_to(Vector2(0.0, 300.0), "road")
	await _walk_to(Vector2(-6.0, 250.0), "road")
	await _walk_to(Vector2(0.0, 200.0), "road")
	await _shot("crossroads")
	await _pause_test()
	await _walk_to(Vector2(2.0, 160.0), "road")
	await _walk_to(Vector2(0.0, 125.0), "road")
	await _shot("gate")
	await _walk_to(Vector2(0.0, 110.0), "road")
	await _lantern_test("lane")
	await _walk_to(Vector2(0.0, 104.0), "lane")
	await _walk_to(Vector2(10.0, 98.0), "lane")
	var step: Vector3 = _inn.to_global(Vector3(-1.0, 0.0, 3.0))
	await _walk_to(Vector2(step.x, step.z), "doorstep")
	var real_s: float = float(Time.get_ticks_msec() - arrival_ms) / 1000.0
	_log("ARRIVED inn doorstep after %.1f s real, walked %.1f m, clock %.2f -> %.2f" % [real_s, _total_walked, h0, Clock.now_hours()])
	_log("ROUTE_LENGTH arrival->doorstep %.1f m = %.1f s at 3.2 m/s" % [_total_walked, _total_walked / 3.2])


func _inn_to_bed() -> void:
	_group = "2_inn"
	var front: Door = _inn.get_node("Doors/FrontDoor") as Door
	var room: Door = _inn.get_node("Doors/RoomDoor") as Door
	await _walk_local(-1.0, 1.4)
	await _aim(_door_centre(front))
	await _shot("inn_door")
	await _press_interact()
	await _wait_s(1.4)
	_expect(front.state() == Enums.DoorState.OPEN, "front door opens", "state=%d" % int(front.state()))
	await _walk_local(-1.0, -1.6)
	await _close_behind(front, "front")
	for wp: Vector2 in [Vector2(-2.6, -1.3), Vector2(-4.8, -1.3), Vector2(-4.8, -2.3)]:
		await _walk_local(wp.x, wp.y)
	await _aim(_inn.to_global(Vector3(-4.8, 2.5, -6.0)))
	await _shot("stair_foot")
	# Up the stair at a sprint, with a jump halfway.
	_held = [InputActions.SPRINT]
	await _walk_local(-4.8, -4.0)
	await _jumps(1)
	await _walk_local(-4.8, -5.0)
	await _walk_local(-4.8, -7.0)
	_held = []
	var l2: Vector3 = _inn.to_local(_p.global_position)
	_expect(l2.y > 2.8, "climbed the stair", "local=%s" % _v3(l2))
	await _shot("stair_top")
	await _walk_local(-3.0, -7.0)
	await _walk_local(0.0, -7.0)
	await _walk_local(1.0, -6.8)
	await _aim(_door_centre(room))
	await _shot("room_door")
	await _press_interact()
	await _wait_s(1.4)
	_expect(room.state() == Enums.DoorState.OPEN, "room door opens", "state=%d" % int(room.state()))
	await _walk_local(1.0, -5.2)
	await _close_behind(room, "room")
	var wake: Marker3D = _inn.get_node("WakePoint") as Marker3D
	await _walk_local(wake.position.x, wake.position.z, 0.3)
	await _shot("room")
	var spot: SleepSpot = _inn.find_children("*", "SleepSpot", true, false)[0] as SleepSpot
	await _aim(spot.global_position)
	await _settle(5)
	_log("BED focus=%s dist=%.2f" % [_last_focus, spot.global_position.distance_to(_p.global_position)])
	_expect(_last_focus == &"PROMPT_SLEEP" or _interactor.focused() == spot.interactable, "bed prompt shown", "focus=%s" % _last_focus)
	await _shot("bed_prompt")
	# Interact spam: eight presses on consecutive frames, then more during the fade.
	for i: int in range(8):
		_feed(Vector2.ZERO, [], [InputActions.INTERACT])
		await get_tree().physics_frame
	await _wait_s(0.5)
	for i: int in range(4):
		_feed(Vector2(0.0, 1.0), [], [InputActions.INTERACT])   # walk and press while the screen goes dark
		await get_tree().physics_frame
	var asleep: int = _stages.count(int(OpeningDirector.Stage.FALLING_ASLEEP))
	_expect(asleep == 1, "interact spam starts exactly one sleep", "falling_asleep=%d" % asleep)


func _dream() -> void:
	_group = "3_dream"
	var t0: int = Time.get_ticks_msec()
	var dream: DreamWorld = null
	for i: int in range(900):
		await get_tree().physics_frame
		if _main.opening.dream_node is DreamWorld:
			dream = _main.opening.dream_node as DreamWorld
			break
	if dream == null:
		_bug("blocker", "the Dream never started", "dream_node=%s stage=%d" % [str(_main.opening.dream_node), int(_main.opening.stage)])
		await _shot("no_dream")
		_summary()
		get_tree().quit(3)
		return
	_p.feed(PlayerCommand.new())
	await _wait_s(float(_main.opening.fade_in_s) + 0.6)
	_log("DREAM entered pos=%s hour=%.2f held=%s" % [_v3(_p.global_position), Clock.now_hours(), str(Clock.is_held())])
	await _shot("dream_entry")
	await _world_check("dream_entry", true)
	await _look_check("dream_entry")
	var base: Vector3 = dream.global_position
	for spec: DreamPlaces.Spec in DreamPlaces.specs():
		var st: DreamStation = dream.station(spec.id)
		var tag: String = String(spec.id).to_lower()
		if st == null:
			_bug("major", "dream place %s missing" % spec.id, "")
			continue
		# down the middle of the nave first, then across to the place
		await _walk_to(Vector2(base.x, base.z + spec.stand.z), "dream_nave", 0.5)
		await _walk_to(Vector2(base.x + spec.stand.x, base.z + spec.stand.z), "dream_" + tag, 0.35)
		await _aim(st.global_position)
		await _settle(4)
		_log("DREAM place %s focus=%s ray=%s cam=%s station=%s" % [tag, _last_focus, _ray_probe(), _v3(_p.camera.global_position), _v3(st.global_position)])
		_expect(_interactor.focused() == st.interactable, "dream place %s in focus" % tag, "focus=%s" % _last_focus)
		await _shot("dream_%s_prompt" % tag)
		await _press_interact()
		await _wait_s(2.0)
		_expect(st.done, "dream place %s used" % tag, "used=%d" % dream.used)
		await _shot("dream_%s_line" % tag)
	# The altar was the last: a second press on it wakes.
	_expect(not dream.is_finished, "hearing every place does not end the Dream", "used=%d" % dream.used)
	_expect(_last_focus == &"PROMPT_DREAM_WAKE", "the altar offers to wake", "focus=%s" % _last_focus)
	await _shot("dream_wake_prompt")
	await _press_interact()
	_expect(dream.waking, "second press on the altar wakes", "waking=%s" % str(dream.waking))
	var hold_h: float = Clock.now_hours()
	for i: int in range(900):
		await get_tree().physics_frame
		if _main.opening.stage >= OpeningDirector.Stage.WAKING:
			break
	_log("DREAM done after %.1f s real (clock held at %.2f)" % [float(Time.get_ticks_msec() - t0) / 1000.0, hold_h])


func _wake() -> void:
	_group = "4_village"
	for i: int in range(600):
		await get_tree().physics_frame
		if _main.opening.stage == OpeningDirector.Stage.DONE:
			break
	_expect(_main.opening.stage == OpeningDirector.Stage.DONE, "opening reaches DONE", "stage=%d" % int(_main.opening.stage))
	var wake: Marker3D = _inn.get_node("WakePoint") as Marker3D
	var off: float = Vector2(_p.global_position.x - wake.global_position.x, _p.global_position.z - wake.global_position.z).length()
	_log("WAKE hour=%.2f day=%d pos=%s off_wakepoint=%.2f yaw=%.2f pitch=%.3f" % [Clock.now_hours(), Clock.day(), _v3(_p.global_position), off, _p.rotation.y, _p.head.rotation.x])
	_expect(Clock.day() == 1 and absf(Clock.now_hours() - 5.0) < 0.2, "wake at 05:00 day 1", "day=%d hour=%.2f" % [Clock.day(), Clock.now_hours()])
	_p.feed(PlayerCommand.new())
	await _settle(20)
	await _shot("wake_0500")
	# Pitch continuity: the first tiny mouse move after waking must not snap the view.
	var before: float = _p.head.rotation.x
	_feed(Vector2.ZERO, [], [], Vector2(0.0, 0.0005))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var after: float = _p.head.rotation.x
	_log("PITCH after wake: before=%.3f after_tiny_look=%.3f" % [before, after])
	_expect(absf(after - before) < 0.02, "no pitch snap on first look after wake", "before=%.3f after=%.3f" % [before, after])
	await _shot("wake_after_first_look")
	await _world_check("wake", false)
	_expect(Game.state.time.weather == Enums.Weather.CLEAR, "first dawn is clear", "weather=%d until=%.2f" % [int(Game.state.time.weather), Game.state.time.weather_until])
	# Sleep twice: beds are furniture after the opening (game-design.md 2).
	var spot: SleepSpot = _inn.find_children("*", "SleepSpot", true, false)[0] as SleepSpot
	await _aim(spot.global_position)
	await _settle(5)
	var n_before: int = _stages.size()
	await _press_interact()
	await _wait_s(2.5)
	_log("SLEEP_TWICE focus=%s stages_after=%d" % [_last_focus, _stages.size() - n_before])
	_expect(_stages.size() == n_before, "second sleep refused", "new stages=%d" % (_stages.size() - n_before))
	await _shot("bed_after_wake")


func _village() -> void:
	_group = "4_village"
	var front: Door = _inn.get_node("Doors/FrontDoor") as Door
	var room: Door = _inn.get_node("Doors/RoomDoor") as Door
	var t0: int = Time.get_ticks_msec()
	await _walk_local(1.0, -5.2)
	await _open_from_here(room, "room_from_inside")
	for wp: Vector2 in [Vector2(1.0, -6.8), Vector2(0.0, -7.0), Vector2(-3.0, -7.0), Vector2(-4.8, -7.0)]:
		await _walk_local(wp.x, wp.y)
	# Down the stair crouched.
	_held = [InputActions.CROUCH]
	await _walk_local(-4.8, -5.0)
	await _walk_local(-4.8, -2.3)
	_held = []
	for wp: Vector2 in [Vector2(-4.8, -1.3), Vector2(-2.6, -1.3), Vector2(-1.0, -1.6)]:
		await _walk_local(wp.x, wp.y)
	await _open_from_here(front, "front_from_inside")
	await _walk_local(-1.0, 2.0)
	await _walk_local(-1.0, 4.0)
	await _shot("inn_exit_dawn")
	_log("INN_EXIT after %.1f s real hour=%.2f" % [float(Time.get_ticks_msec() - t0) / 1000.0, Clock.now_hours()])
	await _walk_to(Vector2(10.0, 98.0), "lane")
	await _walk_to(Vector2(0.0, 104.0), "lane")
	await _walk_to(Vector2(0.0, 70.0), "road")
	await _walk_to(Vector2(0.0, 24.0), "road")
	await _walk_to(Vector2(0.0, 6.0), "square")
	_log("SQUARE reached after %.1f s real from wake, hour=%.2f" % [float(Time.get_ticks_msec() - t0) / 1000.0, Clock.now_hours()])
	await _shot("square_arrival_%05.2f" % Clock.now_hours())
	await _look_around("square")
	await _lantern_test("square_day")
	# Church: door, a step in, out, the belfry.
	await _walk_to(Vector2(4.0, -6.0), "square")
	await _walk_to(Vector2(0.0, -14.0), "church_lane")
	await _walk_to(Vector2(0.0, -22.0), "church_lane")
	await _shot("church_front")
	var church_door: Door = _nearest_door(Vector2(0.0, -38.0), "church")
	if church_door == null:
		_bug("major", "no church door found", "")
	else:
		await _through_door(church_door, "church")
	await _walk_to(Vector2(0.0, -18.0), "church_lane")
	await _aim(Vector3(0.0, 20.0, -38.0))
	await _shot("belfry")
	# Forge.
	await _walk_to(Vector2(4.0, -6.0), "square")
	await _walk_to(Vector2(14.0, 12.0), "square_se")
	await _walk_to(Vector2(22.0, 20.0), "lane_smith")
	await _walk_to(Vector2(38.0, 22.0), "lane_smith")
	await _aim(Vector3(46.0, _main.ground_y(46.0, 22.0) + 1.5, 22.0))
	await _shot("forge")
	# Herbalist.
	await _walk_to(Vector2(22.0, 20.0), "lane_smith")
	await _walk_to(Vector2(14.0, 12.0), "square_se")
	await _walk_to(Vector2(-4.0, 4.0), "square")
	await _walk_to(Vector2(-22.0, 8.0), "lane_herbalist")
	await _walk_to(Vector2(-40.0, 28.0), "lane_herbalist")
	await _walk_to(Vector2(-60.0, 42.0), "lane_herbalist")
	await _shot("herbalist")
	var herb_door: Door = _nearest_door(Vector2(-72.0, 50.0), "herbalist")
	if herb_door != null:
		await _through_door(herb_door, "herbalist")
	else:
		_log("NOTE no herbalist door found")
	# Back to the inn.
	await _walk_to(Vector2(-40.0, 28.0), "lane_herbalist")
	await _walk_to(Vector2(-22.0, 8.0), "lane_herbalist")
	await _walk_to(Vector2(-4.0, 4.0), "square")
	await _walk_to(Vector2(0.0, 24.0), "road")
	await _walk_to(Vector2(0.0, 70.0), "road")
	await _walk_to(Vector2(0.0, 104.0), "lane")
	await _walk_to(Vector2(10.0, 98.0), "lane")
	var step: Vector3 = _inn.to_global(Vector3(-1.0, 0.0, 3.0))
	await _walk_to(Vector2(step.x, step.z), "doorstep")
	await _aim(_inn.to_global(Vector3(-1.0, 2.0, 0.0)))
	await _shot("inn_return_%05.2f" % Clock.now_hours())
	_expect(Clock.now_hours() >= 12.0 or Game.state.time.weather == Enums.Weather.CLEAR, "first morning stays clear", "weather=%d hour=%.2f" % [int(Game.state.time.weather), Clock.now_hours()])
	_log("VILLAGE loop done after %.1f s real, hour=%.2f, walked total %.1f m" % [float(Time.get_ticks_msec() - t0) / 1000.0, Clock.now_hours(), _total_walked])
	await _walk_to(Vector2(0.0, 104.0), "lane")
	await _walk_to(Vector2(0.0, 24.0), "road")
	await _walk_to(Vector2(0.0, 6.0), "square")


func _cycle() -> void:
	_group = "5_cycle"
	_p.feed(PlayerCommand.new())
	await _aim(Vector3(0.0, 4.0, -38.0))
	var targets: Array[float] = [12.0, 16.0, 18.0, 19.0, 21.0, 22.0, 23.5, 0.5, 3.0, 4.9]
	if _quick_cycle:
		targets = [12.0, 18.0, 21.0, 0.5, 4.9]
	for h: float in targets:
		await _advance_to(h)
		await _settle(45)
		await _shot("square_%05.2f" % h)
		if is_equal_approx(h, 12.0):
			_log("NOON weather=%d until_abs=%.2f abs_now=%.2f" % [int(Game.state.time.weather), Game.state.time.weather_until, Clock.absolute_hours()])
			await _ruts_trip("1200")
		if is_equal_approx(h, 19.0):
			await _advance_to(19.75)
			await _road_trip("1945")
			await _advance_to(20.25)
			await _road_trip("2015")
			await _ruts_trip("2020")
		if is_equal_approx(h, 21.0):
			await _lantern_test("square_night")
			await _aim(Vector3(0.0, 1.5, 30.0))
			await _settle(20)
			await _shot("square_2100_south")
			await _aim(Vector3(0.0, 4.0, -38.0))
		if is_equal_approx(h, 22.0):
			_console("weather storm")
			await _settle(150)
			await _shot("storm_2200")
			await _lantern_test("storm")
			_console("weather rain")
			await _settle(150)
			await _shot("rain_2200")
			await _lantern_test("rain")
			await _walk_to(Vector2(4.0, -6.0), "rain_walk")
			await _walk_to(Vector2(0.0, -20.0), "rain_walk")
			await _shot("rain_church_lane")
			await _walk_to(Vector2(4.0, -6.0), "square")
			await _walk_to(Vector2(0.0, 6.0), "square")
			await _aim(Vector3(0.0, 4.0, -38.0))
			_console("weather clear")
	# The day boundary at 05:00 is crossed by the running clock.
	await _advance_to(5.2)
	_log("CYCLE bells heard: %s" % ", ".join(_bells))


func _dream_command() -> void:
	_group = "6_dream_cmd"
	_console("time 10")
	await _settle(30)
	await _shot("square_day2_1000_wet")
	await _lantern_test("day2")
	var draws_before: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var amb_before: String = str(Audio.ambience.active_layers()) if Audio.ambience != null else "-"
	var here: Vector3 = _p.global_position
	_console("dream")
	await _settle(40)
	var dream: DreamWorld = DreamWorld.active(get_tree())
	_expect(dream != null, "`dream` console command opens the Dream", "")
	await _shot("dream_cmd_entry")
	await _world_check("dream_cmd_entry", true)
	await _look_check("dream_cmd_entry")
	if not _skip_idle and dream != null:
		_p.feed(PlayerCommand.new())
		var t0: int = Time.get_ticks_msec()
		for i: int in range(60 * 75):
			await get_tree().physics_frame
			if DreamWorld.active(get_tree()) == null or dream.is_finished:
				break
		var waited: float = float(Time.get_ticks_msec() - t0) / 1000.0
		await _settle(10)
		var back: float = _p.global_position.distance_to(here)
		_log("DREAM_IDLE exit after %.1f s real, back at start off=%.2f pos=%s" % [waited, back, _v3(_p.global_position)])
		_expect(waited > 55.0 and waited < 66.0, "Dream idle exit at ~60 s", "waited=%.1f" % waited)
		_expect(back < 1.5, "`dream` returns the player where they stood", "off=%.2f" % back)
		await _shot("dream_cmd_after_idle")
		await _world_check("dream_cmd_after_idle", false)
		await _look_check("dream_cmd_after_idle")
	_console("dream")
	await _settle(40)
	_feed(Vector2(0.0, 1.0), [], [])
	await _wait_s(1.0)
	_p.feed(PlayerCommand.new())
	_console("dream_skip")
	await _settle(30)
	_expect(DreamWorld.active(get_tree()) == null, "dream_skip leaves the Dream", "")
	var off2: float = _p.global_position.distance_to(here)
	_log("DREAM_SKIP back off=%.2f pos=%s" % [off2, _v3(_p.global_position)])
	await _shot("dream_cmd_after_skip")
	await _world_check("dream_cmd_after_skip", false)
	await _look_check("dream_cmd_after_skip")
	await _settle(60)
	var draws_after: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var amb_after: String = str(Audio.ambience.active_layers()) if Audio.ambience != null else "-"
	_log("DREAM_CMD draws before=%d after=%d ambience before=%s after=%s" % [int(draws_before), int(draws_after), amb_before, amb_after])
	_expect(amb_before == amb_after, "ambience restored after the Dream", "%s -> %s" % [amb_before, amb_after])


# --- PM1-T2 checks --------------------------------------------------------------------------------

## The view must not snap on the first small look after a scripted view (set_look at every spawn).
func _look_check(tag: String) -> void:
	await _settle(3)
	var p0: float = _p.head.rotation.x
	var y0: float = _p.rotation.y
	_feed(Vector2.ZERO, [], [], Vector2(0.0005, 0.0005))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_p.feed(PlayerCommand.new())
	var p1: float = _p.head.rotation.x
	var dy: float = absf(wrapf(_p.rotation.y - y0, -PI, PI))
	_log("LOOK %s yaw=%.3f pitch before=%.3f after=%.3f dyaw=%.3f" % [tag, y0, p0, p1, dy])
	_expect(absf(p1 - p0) < 0.02 and dy < 0.02, "no view snap on first look (%s)" % tag, "pitch %.3f -> %.3f dyaw %.3f" % [p0, p1, dy])


## Overworld hidden in the Dream, shown again after; sun and moon masks; rain node; ambience layers.
func _world_check(tag: String, in_dream: bool) -> void:
	await _settle(5)
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	var sun_mask: int = ctrl.sun.light_cull_mask if ctrl != null and ctrl.sun != null else -1
	var moon_mask: int = ctrl.moon.light_cull_mask if ctrl != null and ctrl.moon != null else -1
	var sun_vis: bool = ctrl != null and ctrl.sun != null and ctrl.sun.is_visible_in_tree()
	var ws: WeatherSystem = null
	var found: Array[Node] = get_tree().root.find_children("*", "WeatherSystem", true, false)
	if not found.is_empty():
		ws = found[0] as WeatherSystem
	var ws_vis: bool = ws != null and ws.is_visible_in_tree()
	var amb: String = str(Audio.ambience.active_layers()) if Audio.ambience != null else "-"
	var dream_mask: int = DreamWorld.RENDER_LAYER
	var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_log("WORLD %s world_visible=%s sun_visible=%s sun_mask=%x moon_mask=%x weather_visible=%s weather=%d lantern=%s ambience=%s draws=%d" % [
		tag, str(_main.world.visible), str(sun_vis), sun_mask, moon_mask, str(ws_vis), int(Game.state.time.weather), str(_p.lantern.lit), amb, int(draws)])
	if in_dream:
		_expect(not _main.world.visible, "overworld hidden in the Dream (%s)" % tag, "visible=%s" % str(_main.world.visible))
	else:
		_expect(_main.world.visible, "overworld shown again (%s)" % tag, "visible=%s" % str(_main.world.visible))
		_expect(sun_mask < 0 or (sun_mask & dream_mask) != 0, "sun light mask restored (%s)" % tag, "mask=%x" % sun_mask)
		_expect(moon_mask < 0 or (moon_mask & dream_mask) != 0, "moon light mask restored (%s)" % tag, "mask=%x" % moon_mask)
		_expect(DreamWorld.active(get_tree()) == null, "no Dream left in the tree (%s)" % tag, "")


## Debug placement (logged): stand at `xz` on the ground, looking toward `look_at`.
func _place(xz: Vector2, why: String) -> void:
	var y: float = _main.ground_y(xz.x, xz.y)
	_p.velocity = Vector3.ZERO
	_p.global_position = Vector3(xz.x, y + 0.1, xz.y)
	_log("PLACE %s at %s (debug placement)" % [why, _v3(_p.global_position)])
	_last_xz = Vector2.INF
	await _settle(30)


## The crossroads ruts (CrossroadsRuts), looked at from 4 m.
func _ruts_trip(tag: String) -> void:
	var back: Vector3 = _p.global_position
	var ruts: Array[Node] = get_tree().root.find_children("*", "CrossroadsRuts", true, false)
	var at: Vector3 = Vector3(0.0, 0.0, 200.0)
	if not ruts.is_empty():
		at = (ruts[0] as Node3D).global_position
	await _place(Vector2(at.x + 3.0, at.z + 4.0), "ruts_" + tag)
	await _settle(60)
	await _aim(Vector3(at.x, _main.ground_y(at.x, at.z), at.z))
	await _settle(10)
	await _shot("ruts_%s" % tag)
	await _place(Vector2(back.x, back.z), "back_from_ruts")
	await _aim(Vector3(0.0, 4.0, -38.0))


## The forest road south of the crossroads, looking down the road (night readability).
func _road_trip(tag: String) -> void:
	var back: Vector3 = _p.global_position
	await _place(Vector2(0.0, 300.0), "road_" + tag)
	await _settle(60)
	await _aim(Vector3(-3.0, _main.ground_y(-3.0, 260.0) + 1.2, 260.0))
	await _settle(10)
	await _shot("road_%s" % tag)
	await _lantern_test("road_" + tag)
	await _place(Vector2(back.x, back.z), "back_from_road")
	await _aim(Vector3(0.0, 4.0, -38.0))


## Every Door in the game: placed 3 m outside it (debug placement), walk through and back, close behind,
## then a held-leaf test: stand in the swing, close, the leaf must halt without moving the player, then
## finish closing once the player steps out.
func _door_sweep() -> void:
	_group = "7_doors"
	await _settle(30)
	var doors: Array[Door] = []
	for n: Node in get_tree().root.find_children("*", "Door", true, false):
		if n is Door:
			doors.append(n as Door)
	_log("DOORS %d found" % doors.size())
	for door: Door in doors:
		var c: Vector3 = _door_centre(door)
		var n: Vector3 = door.global_basis.z
		n.y = 0.0
		n = n.normalized()
		# Outside: the side with the lower ground cover; use the side farther from the building's origin.
		var parent3: Node3D = door.get_parent_node_3d()
		var owner3: Node3D = parent3.get_parent_node_3d() if parent3 != null else null
		if owner3 != null and n.dot(owner3.global_position - c) > 0.0:
			n = -n
		var outside: Vector3 = c + n * 3.0
		var tag: String = String(door.door_id)
		var in_building: bool = c.y - _main.ground_y(c.x, c.z) > 1.8
		if in_building:
			_p.velocity = Vector3.ZERO
			_p.global_position = Vector3(outside.x, c.y - 1.0, outside.z)
			_last_xz = Vector2.INF
			_log("PLACE door %s upstairs at %s (debug placement)" % [tag, _v3(_p.global_position)])
			await _settle(30)
		else:
			await _place(Vector2(outside.x, outside.z), "door " + tag)
		var t0: int = Time.get_ticks_msec()
		await _through_door(door, tag)
		_log("DOOR_SWEEP %s through and back in %.1f s state=%d" % [tag, float(Time.get_ticks_msec() - t0) / 1000.0, int(door.state())])
		if door.state() == Enums.DoorState.CLOSED:
			await _held_test(door, tag)


func _held_test(door: Door, tag: String) -> void:
	await _open_from_here(door, tag + "_held_open")
	if door.state() != Enums.DoorState.OPEN:
		return
	await _wait_s(1.5)
	var cl: Vector3 = _door_centre(door)
	# The doorway centre while shut is the hinge-side midpoint; stand 0.6 m inside it, where the leaf sweeps.
	var hinge: Vector3 = door.global_position
	var n: Vector3 = door.global_basis.z
	n.y = 0.0
	n = n.normalized()
	if n.dot(_p.global_position - hinge) < 0.0:
		n = -n
	var leaf_dir: Vector3 = (cl - hinge)
	leaf_dir.y = 0.0
	# Half way back along the arc the leaf will sweep while closing, 1.3 leaf-half-widths from the hinge.
	var mid: Vector3 = leaf_dir.rotated(Vector3.UP, -door._angle * 0.5)
	var stand: Vector3 = hinge + mid.normalized() * maxf(leaf_dir.length() * 1.3, 0.55)
	_log("HELD %s hinge=%s leaf_centre=%s angle=%.2f stand=%s" % [tag, _v3(hinge), _v3(cl), door._angle, _v3(stand)])
	await _walk_to(Vector2(stand.x, stand.z), tag + "_held_stand", 0.35)
	await _aim(_door_centre(door))
	await _settle(3)
	var p0: Vector3 = _p.global_position
	await _press_interact()
	await _wait_s(1.5)
	var moved: float = _p.global_position.distance_to(p0)
	_log("HELD %s state=%d blocked=%s settled=%s moved=%.3f focus=%s" % [tag, int(door.state()), str(door.is_blocked()), str(door.is_settled()), moved, _last_focus])
	await _shot("%s_held" % tag)
	_expect(moved < 0.05, "held %s leaf does not move the player" % tag, "moved %.3f" % moved)
	# Step back out along the doorway normal, then the leaf must finish.
	var out: Vector3 = _door_centre(door) + n * 2.0
	out = hinge + n * 2.2
	await _walk_to(Vector2(out.x, out.z), tag + "_held_out", 0.4)
	var t0: int = Time.get_ticks_msec()
	while not door.is_settled() and Time.get_ticks_msec() - t0 < 5000:
		await get_tree().physics_frame
	_log("HELD %s released: settled=%s after %.1f s blocked=%s state=%d" % [tag, str(door.is_settled()), float(Time.get_ticks_msec() - t0) / 1000.0, str(door.is_blocked()), int(door.state())])
	_expect(door.is_settled(), "held %s leaf finishes once the way is clear" % tag, "blocked=%s" % str(door.is_blocked()))
	await _shot("%s_held_released" % tag)


# --- tests on the way ----------------------------------------------------------------------------

func _measured_leg(target: Vector2, held: Array[StringName], mode: String) -> void:
	_held = held
	var a: Vector3 = _p.global_position
	var t0: int = Time.get_ticks_msec()
	var w0: float = _total_walked
	await _walk_to(target, "road_" + mode)
	var secs: float = float(Time.get_ticks_msec() - t0) / 1000.0
	var d: float = _total_walked - w0
	_held = []
	_log("SPEED mode=%s dist=%.1f m time=%.1f s avg=%.2f m/s (from %s) stamina=%.2f" % [mode, d, secs, d / maxf(secs, 0.01), _v3(a), _p.stamina.ratio()])
	await _shot("road_" + mode)


func _jumps(n: int) -> void:
	for i: int in range(n):
		var y0: float = _p.global_position.y
		var top: float = y0
		_feed(Vector2(0.0, 1.0), _held, [InputActions.JUMP_MANTLE])
		for f: int in range(60):
			await get_tree().physics_frame
			top = maxf(top, _p.global_position.y)
			_feed(Vector2(0.0, 1.0), _held, [])
		_log("JUMP %d rise=%.2f m on_floor=%s" % [i, top - y0, str(_p.is_on_floor())])


func _trunk_test(road: Vector2) -> void:
	var cyl: Array = _vegetation_near(_p.global_position, 30.0)
	if cyl.is_empty():
		_log("TRUNK none found near %s" % _v3(_p.global_position))
		return
	for entry: Variant in cyl.slice(0, 2):
		var pair: Array = entry
		var c: Vector3 = pair[0]
		var r: float = pair[1]
		var target: Vector2 = Vector2(c.x, c.z)
		_log("TRUNK walk into %s instance at %s collider radius %.2f (has collider %s)" % [str(pair[4]), _v3(c), r, str(pair[3])])
		if r <= 0.0:
			r = 0.3                          # collider not matched by the query; the walk-in below is the proof
		await _walk_to(target - (target - Vector2(_p.global_position.x, _p.global_position.z)).normalized() * (r + 1.5), "to_trunk", 0.6)
		var min_d: float = 1e9
		for f: int in range(150):
			_steer(target, [])
			await get_tree().physics_frame
			min_d = minf(min_d, Vector2(_p.global_position.x, _p.global_position.z).distance_to(target))
		var limit: float = r + _p.tuning.radius - 0.05
		_log("TRUNK min centre distance %.2f (collider r %.2f + player r %.2f)" % [min_d, r, _p.tuning.radius])
		_expect(min_d >= limit, "trunk/rock blocks the player", "min=%.2f limit=%.2f at %s" % [min_d, limit, _v3(c)])
		await _aim(c + Vector3(0.0, 1.0, 0.0))
		await _shot("trunk_%d" % int(c.z))
	await _walk_to(road, "back_to_road")


## [[collider centre, radius, distance, has_collider]] of trees and rocks near `at`: instance positions from
## every VegetationField, matched to a cylinder collider within 1.5 m of the instance.
func _vegetation_near(at: Vector3, radius: float) -> Array:
	var out: Array = []
	var colliders: Array = _nearest_cylinders(at, radius + 3.0)
	var total: int = 0
	for n: Node in get_tree().root.find_children("*", "VegetationField", true, false):
		var field: VegetationField = n as VegetationField
		if field == null:
			continue
		for key: Variant in field.species.keys():
			var prefix: String = str(key)
			var info: Dictionary = field.species[key]
			var kind: String = str(info.get("kind", ""))
			var rad: float = info.get("radius", 0.0)
			if (kind != "tree" and kind != "rock") or rad <= 0.0:
				continue
			var ps: PackedVector3Array = field.positions_of(prefix)
			total += ps.size()
			for pos: Vector3 in ps:
				var d: float = Vector2(pos.x - at.x, pos.z - at.z).length()
				if d > radius or d < 3.0:
					continue
				var match_c: Vector3 = pos
				var match_r: float = 0.0
				for entry: Variant in colliders:
					var e: Array = entry
					var cc: Vector3 = e[0]
					if Vector2(cc.x - pos.x, cc.z - pos.z).length() < 1.5:
						match_c = cc
						match_r = e[1]
						break
				out.append([match_c, match_r, d, match_r > 0.0, prefix])
	_log("TRUNK search: %d instances in fields, %d cylinder colliders within %.0f m, %d candidates" % [total, colliders.size(), radius + 3.0, out.size()])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		var da: float = a[2]
		var db: float = b[2]
		return da < db)
	return out


func _nearest_cylinders(at: Vector3, radius: float) -> Array:
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var s: SphereShape3D = SphereShape3D.new()
	s.radius = radius
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = Layers.WORLD
	q.exclude = [_p.get_rid()]
	var hits: Array[Dictionary] = _p.get_world_3d().direct_space_state.intersect_shape(q, 256)
	var out: Array = []
	for h: Dictionary in hits:
		var obj: Object = h["collider"]
		var body: CollisionObject3D = obj as CollisionObject3D
		if body == null:
			continue
		var shape_idx: int = h["shape"]
		var owner_id: int = body.shape_find_owner(shape_idx)
		var col: CollisionShape3D = body.shape_owner_get_owner(owner_id) as CollisionShape3D
		if col == null or not (col.shape is CylinderShape3D):
			continue
		var cs: CylinderShape3D = col.shape as CylinderShape3D
		out.append([col.global_position, cs.radius, at.distance_to(col.global_position)])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		var da: float = a[2]
		var db: float = b[2]
		return da < db)
	return out


func _pause_test() -> void:
	var h0: float = Clock.now_hours()
	var pos0: Vector3 = _p.global_position
	_feed(Vector2(0.0, 1.0), [], [])
	_main.pause_menu.open()
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	await _shot("pause_menu")
	var h1: float = Clock.now_hours()
	var moved: float = _p.global_position.distance_to(pos0)
	_main.pause_menu.close()
	_expect(is_equal_approx(h0, h1), "clock stops in the pause menu", "%.4f -> %.4f" % [h0, h1])
	_expect(moved < 0.05, "player frozen in the pause menu", "moved %.2f m" % moved)
	_log("PAUSE 3 s: clock %.4f -> %.4f, moved %.3f m, mouse_mode after close=%d" % [h0, h1, moved, int(Input.mouse_mode)])
	await _wait_s(0.5)


func _lantern_test(tag: String) -> void:
	await _shot("%s_lantern_lit" % tag)
	_feed(Vector2.ZERO, [], [InputActions.TOGGLE_LIGHT])
	await _settle(30)
	_expect(not _p.lantern.lit, "L douses the lantern (%s)" % tag, "lit=%s" % str(_p.lantern.lit))
	await _shot("%s_lantern_out" % tag)
	_feed(Vector2.ZERO, [], [InputActions.TOGGLE_LIGHT])
	await _settle(30)
	_expect(_p.lantern.lit, "L lights the lantern again (%s)" % tag, "lit=%s" % str(_p.lantern.lit))


func _look_around(tag: String) -> void:
	for i: int in range(4):
		var yaw: float = _p.rotation.y + PI * 0.5
		var tgt: Vector3 = _p.camera.global_position + Vector3(-sin(yaw), -0.05, -cos(yaw)) * 10.0
		await _aim(tgt)
		await _settle(10)
		await _shot("%s_look_%d" % [tag, i])


## Closes `door` from where the player stands. Logs how far the swinging leaf moved the player and whether
## it put them on the other side of the door; if it did, opens again, walks 2.3 m in and closes once more.
func _close_behind(door: Door, tag: String, retry: bool = true) -> void:
	var c_open: Vector3 = _door_centre(door)
	await _aim(c_open)
	await _settle(3)
	var aimed: Vector3 = _p.global_position
	await _press_interact()
	await _wait_s(1.4)
	var after: Vector3 = _p.global_position
	# The plane of the doorway is only known once the leaf is shut again.
	var c: Vector3 = _door_centre(door)
	var n: Vector3 = door.global_basis.z
	n.y = 0.0
	n = n.normalized()
	var side0: float = signf(n.dot(aimed - c))
	var side1: float = signf(n.dot(after - c))
	var moved: float = Vector2(after.x - aimed.x, after.z - aimed.z).length()
	_log("DOOR_CLOSE %s player %.2f m from door centre, moved %.2f m by the closing leaf, side %d -> %d" % [
		tag, Vector2(aimed.x - c.x, aimed.z - c.z).length(), moved, int(side0), int(side1)])
	_expect(door.state() == Enums.DoorState.CLOSED, "%s door closes behind" % tag, "state=%d" % int(door.state()))
	_expect(side0 == side1, "closing %s door keeps the player on their side" % tag, "moved %.2f m from %s to %s" % [moved, _v3(aimed), _v3(after)])
	await _shot("%s_door_closed_behind" % tag)
	if side0 != side1 and retry:
		var back: Vector3 = c + n * side1 * 1.3
		await _walk_to(Vector2(back.x, back.z), tag + "_retry_back", 0.3)
		await _open_from_here(door, tag + "_retry")
		var inside: Vector3 = c + n * side0 * 2.3
		await _walk_to(Vector2(inside.x, inside.z), tag + "_retry_in", 0.3)
		await _close_behind(door, tag + "_retry", false)


func _open_from_here(door: Door, tag: String) -> void:
	await _aim(_door_centre(door))
	await _settle(3)
	if door.state() != Enums.DoorState.OPEN:
		await _press_interact()
		await _wait_s(1.4)
	_expect(door.state() == Enums.DoorState.OPEN, "%s opens" % tag, "state=%d focus=%s" % [int(door.state()), _last_focus])


## Approach a village door from outside, open it, step 1.5 m in, shoot, step out, close it.
func _through_door(door: Door, tag: String) -> void:
	var c: Vector3 = _door_centre(door)
	var n: Vector3 = door.global_basis.z
	n.y = 0.0
	n = n.normalized()
	var me: Vector3 = _p.global_position
	if n.dot(me - c) < 0.0:
		n = -n
	var outside: Vector2 = Vector2(c.x + n.x * 1.5, c.z + n.z * 1.5)
	await _walk_to(outside, tag + "_door")
	await _aim(c)
	await _settle(4)
	_log("DOOR %s id=%s focus=%s state=%d" % [tag, door.door_id, _last_focus, int(door.state())])
	await _shot("%s_door" % tag)
	if door.state() == Enums.DoorState.LOCKED:
		await _pick(door, tag)
	else:
		await _press_interact()
	await _wait_s(1.4)
	_expect(door.state() == Enums.DoorState.OPEN, "%s door opens" % tag, "state=%d focus=%s" % [int(door.state()), _last_focus])
	if door.state() != Enums.DoorState.OPEN:
		return
	await _walk_to(Vector2(c.x - n.x * 1.8, c.z - n.z * 1.8), tag + "_inside", 0.4)
	await _aim(Vector3(c.x - n.x * 6.0, c.y + 0.3, c.z - n.z * 6.0))
	await _settle(10)
	await _shot("%s_inside" % tag)
	# Back through the middle of the doorway (a straight line from inside can graze the open leaf).
	await _walk_to(Vector2(c.x - n.x * 0.5, c.z - n.z * 0.5), tag + "_doorway", 0.3)
	var out_ok: bool = await _walk_to(outside, tag + "_out", 0.4)
	if not out_ok:
		_bug("major", "%s: cannot walk back out through the open door" % tag, "pos=%s%s" % [_v3(_p.global_position), _door_near()])
		await _shot("%s_trapped" % tag)
		# What a player would do: press E on the leaf, then try again.
		await _aim(_door_centre(door))
		await _settle(3)
		await _press_interact()
		await _wait_s(1.4)
		_log("ESCAPE %s after E: %s" % [tag, _door_near()])
		if door.state() != Enums.DoorState.OPEN:
			await _press_interact()
			await _wait_s(1.4)
			_log("ESCAPE %s after 2nd E: %s" % [tag, _door_near()])
		out_ok = await _walk_to(outside, tag + "_escape", 0.4)
		_expect(out_ok, "%s: escape after pressing E" % tag, "pos=%s%s" % [_v3(_p.global_position), _door_near()])
		await _shot("%s_escape" % tag)
		if not out_ok:
			await _place(outside, "rescue from behind " + tag)
			await _settle(30)
	await _close_behind(door, tag)


## What the interactor's ray (camera forward, reach from interact_tuning) hits right now.
func _ray_probe() -> String:
	var from: Vector3 = _p.camera.global_position
	var to: Vector3 = from - _p.camera.global_basis.z * _interactor.tuning.reach_m
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.INTERACT | Layers.WORLD | Layers.DOOR, [_p.get_rid()])
	q.collide_with_areas = true
	var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "nothing within %.1f m" % _interactor.tuning.reach_m
	var col: Object = hit["collider"]
	var at: Vector3 = hit["position"]
	var nd: Node = col as Node
	return "%s (%s) at %.2f m" % [str(nd.get_path()) if nd != null else str(col), col.get_class(), at.distance_to(from)]


## Holds interact on a locked door until it gives (game-design.md 3: 6 s simple, 12 s strong), at most 16 s.
func _pick(door: Door, tag: String) -> void:
	var t0: int = Time.get_ticks_msec()
	var ev: Dictionary[String, int] = {"started": 0, "cancelled": 0, "progress": 0}
	var last: Array[float] = [0.0]
	var i: Interactable = door.interactable
	var on_s: Callable = func(_a: Node) -> void: ev["started"] += 1
	var on_c: Callable = func() -> void: ev["cancelled"] += 1
	var on_p: Callable = func(r: float) -> void:
		ev["progress"] += 1
		last[0] = r
	i.started.connect(on_s)
	i.cancelled.connect(on_c)
	i.progress.connect(on_p)
	_log("PICK start hold_time=%.1f prompt=%s holding=%s state_id=%d" % [i.hold_time, i.prompt_key, str(_interactor.is_holding()), _p.state_id])
	_feed(Vector2.ZERO, [InputActions.INTERACT], [InputActions.INTERACT])
	await get_tree().physics_frame          # let the player consume the press before the next feed replaces it
	var next_log: int = 1000
	while door.state() == Enums.DoorState.LOCKED and Time.get_ticks_msec() - t0 < 16000:
		await get_tree().physics_frame
		_feed(Vector2.ZERO, [InputActions.INTERACT], [])
		if Time.get_ticks_msec() - t0 > next_log:
			next_log += 2000
			_log("PICK t=%.1f holding=%s focus=%s ray=%s state_id=%d events=%s progress=%.2f" % [
				float(Time.get_ticks_msec() - t0) / 1000.0, str(_interactor.is_holding()), _last_focus, _ray_probe(), _p.state_id, str(ev), last[0]])
	i.started.disconnect(on_s)
	i.cancelled.disconnect(on_c)
	i.progress.disconnect(on_p)
	var secs: float = float(Time.get_ticks_msec() - t0) / 1000.0
	_feed(Vector2.ZERO, [], [])
	_log("PICK %s id=%s took %.1f s, state now %d" % [tag, door.door_id, secs, int(door.state())])
	_expect(door.state() != Enums.DoorState.LOCKED and secs > 5.0 and secs < 13.5, "%s lock picks in 6 or 12 s" % tag, "%.1f s state=%d" % [secs, int(door.state())])


func _door_centre(door: Door) -> Vector3:
	for c: Node in door.interactable.get_children():
		var cs: CollisionShape3D = c as CollisionShape3D
		if cs != null:
			return cs.global_position
	return door.global_position + Vector3(0.0, 1.1, 0.0)


func _nearest_door(xz: Vector2, hint: String) -> Door:
	var best: Door = null
	var best_d: float = 1e9
	for n: Node in get_tree().root.find_children("*", "Door", true, false):
		var d: Door = n as Door
		if d == null:
			continue
		var dist: float = Vector2(d.global_position.x, d.global_position.z).distance_to(xz)
		if String(d.door_id).contains(hint) and dist < best_d:
			best = d
			best_d = dist
	return best


func _advance_to(hour: float) -> void:
	# Clock.advance is what the running clock calls every frame: bells and days are announced.
	for i: int in range(4000):
		var now: float = Clock.now_hours()
		var diff: float = fposmod(hour - now, 24.0)
		if diff < 0.02 or diff > 22.0:
			break
		Clock.advance(minf(FAST_CLOCK_REAL_S_PER_FRAME, maxf(diff * 30.0, 0.05)))
		_feed(Vector2.ZERO, [], [])
		await get_tree().physics_frame
	_log("CLOCK at %.2f day=%d" % [Clock.now_hours(), Clock.day()])


# --- movement primitives -------------------------------------------------------------------------

func _feed(move: Vector2, held: Array[StringName], pressed: Array[StringName], look: Vector2 = Vector2.ZERO) -> void:
	var c: PlayerCommand = PlayerCommand.make(move, held, pressed)
	c.look = look
	_p.feed(c)


func _steer(target: Vector2, held: Array[StringName], speed_scale: float = 1.0) -> float:
	var dt: float = get_physics_process_delta_time()
	var dx: float = target.x - _p.global_position.x
	var dz: float = target.y - _p.global_position.z
	var want: float = atan2(-dx, -dz)
	var err: float = wrapf(want - _p.rotation.y, -PI, PI)
	var step: float = clampf(err, -TURN_RATE * dt, TURN_RATE * dt)
	var pitch_err: float = clampf(WALK_PITCH - _p.head.rotation.x, -TURN_RATE * dt, TURN_RATE * dt)
	var fwd: float = speed_scale if absf(err) < 0.5 else 0.25 * speed_scale
	_feed(Vector2(0.0, fwd), held, [], Vector2(step, pitch_err))
	return Vector2(dx, dz).length()


func _walk_to(target: Vector2, tag: String, tol: float = 0.6) -> bool:
	var d: float = Vector2(target.x - _p.global_position.x, target.y - _p.global_position.z).length()
	var best: float = d
	var best_ms: int = Time.get_ticks_msec()
	var tries: int = 0
	var limit_ms: int = Time.get_ticks_msec() + int((d / 1.2 + 25.0) * 1000.0)
	while true:
		d = Vector2(target.x - _p.global_position.x, target.y - _p.global_position.z).length()
		if d < tol:
			break
		if _dist_since_shot >= SHOT_EVERY_M:
			_dist_since_shot = 0.0
			await _shot("walk_%04dm_%s" % [int(_total_walked), tag])
		if d < best - STUCK_PROGRESS_M:
			best = d
			best_ms = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - best_ms > int(STUCK_S * 1000.0):
			tries += 1
			_count("stuck")
			_log("STUCK %s pos=%s target=(%.1f, %.1f) dist=%.2f try=%d held=%s%s" % [tag, _v3(_p.global_position), target.x, target.y, d, tries, str(_held), _door_near()])
			if tries == 1:
				await _shot("stuck_%s_%d" % [tag, int(_total_walked)])
			if tries > 3:
				_count("gave_up")
				_log("GAVE_UP %s pos=%s target=(%.1f, %.1f)" % [tag, _v3(_p.global_position), target.x, target.y])
				_p.feed(PlayerCommand.new())
				return false
			await _unstick(tries)
			best_ms = Time.get_ticks_msec()
			best = d
		if Time.get_ticks_msec() > limit_ms:
			_count("gave_up")
			_log("TIMEOUT %s pos=%s target=(%.1f, %.1f) dist=%.2f" % [tag, _v3(_p.global_position), target.x, target.y, d])
			return false
		_steer(target, _held)
		await get_tree().physics_frame
	return true


## The nearest door within 3 m: id, state, leaf angle and target, blocked.
func _door_near() -> String:
	for n: Node in get_tree().root.find_children("*", "Door", true, false):
		var d: Door = n as Door
		if d != null and d.global_position.distance_to(_p.global_position) < 3.0:
			return " door=%s state=%d angle=%.2f target=%.2f blocked=%s" % [d.door_id, int(d.state()), d._angle, d._target, str(d.is_blocked())]
	return ""


func _unstick(attempt: int) -> void:
	var side: float = 1.0 if attempt % 2 == 1 else -1.0
	_feed(Vector2(side, 0.3), [], [InputActions.JUMP_MANTLE])
	for f: int in range(45):
		await get_tree().physics_frame
		_feed(Vector2(side, 0.0), [], [])
	_feed(Vector2(0.0, -1.0), [], [])
	for f: int in range(20):
		await get_tree().physics_frame


func _walk_local(x: float, z: float, tol: float = 0.25) -> void:
	var g: Vector3 = _inn.to_global(Vector3(x, 0.0, z))
	await _walk_to(Vector2(g.x, g.z), "inn(%.1f,%.1f)" % [x, z], tol)
	_feed(Vector2.ZERO, _held, [])
	await _settle(4)


func _aim(point: Vector3) -> void:
	for i: int in range(120):
		var dt: float = get_physics_process_delta_time()
		var d: Vector3 = point - _p.camera.global_position
		var want_yaw: float = atan2(-d.x, -d.z)
		var want_pitch: float = atan2(d.y, Vector2(d.x, d.z).length())
		var ey: float = wrapf(want_yaw - _p.rotation.y, -PI, PI)
		var ep: float = want_pitch - _p.head.rotation.x
		if absf(ey) < 0.01 and absf(ep) < 0.01:
			break
		var rate: float = TURN_RATE * 1.5 * dt
		_feed(Vector2.ZERO, [], [], Vector2(clampf(ey, -rate, rate), clampf(ep, -rate, rate)))
		await get_tree().physics_frame
	_feed(Vector2.ZERO, [], [])


func _press_interact() -> void:
	_feed(Vector2.ZERO, [], [InputActions.INTERACT])
	await get_tree().physics_frame
	await get_tree().physics_frame
	_feed(Vector2.ZERO, [], [])


func _wait_s(s: float) -> void:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await get_tree().physics_frame


func _settle(frames: int) -> void:
	for i: int in range(frames):
		await get_tree().process_frame


# --- output --------------------------------------------------------------------------------------

func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var dir: String = "%s/%s" % [_out, _group]
	DirAccess.make_dir_recursive_absolute(dir)
	_shots += 1
	var file: String = "%s/%03d_%s.png" % [dir, _shots, shot_name.replace(":", "")]
	img.save_png(file)
	_skip_perf = 3
	_log("SHOT %s/%03d_%s pos=%s hour=%.2f" % [_group, _shots, shot_name, _v3(_p.global_position), Clock.now_hours()])


func _console(line: String) -> void:
	for o: String in _cmds.run_line(line):
		_log("CMD %s -> %s" % [line, o])


func _expect(ok: bool, what: String, detail: String) -> void:
	if ok:
		_count("pass")
		_log("PASS %s" % what)
	else:
		_count("fail")
		_log("FAIL %s (%s) pos=%s hour=%.2f" % [what, detail, _v3(_p.global_position), Clock.now_hours()])


func _bug(sev: String, what: String, detail: String) -> void:
	_count("bug_" + sev)
	_log("BUG %s %s (%s)" % [sev, what, detail])


func _count(key: String) -> void:
	var n: int = _counts.get(key, 0)
	_counts[key] = n + 1


func _summary() -> void:
	_perf_line()
	for g: String in _group_frame.keys():
		var f: PackedFloat32Array = _group_frame[g]
		var gp: PackedFloat32Array = _group_gpu[g]
		_log("PERF_SUMMARY group=%s frames=%d frame_ms p50=%.2f p95=%.2f p99=%.2f max=%.2f gpu_ms p50=%.2f p95=%.2f max=%.2f draws_max=%d" % [
			g, f.size(), _pct(f, 0.5), _pct(f, 0.95), _pct(f, 0.99), _pct(f, 1.0), _pct(gp, 0.5), _pct(gp, 0.95), _pct(gp, 1.0), int(_group_draws[g])])
	_log("BELLS %s" % ", ".join(_bells))
	_log("COUNTS %s" % str(_counts))
	_log("done shots=%d walked=%.1f m wall=%.1f s" % [_shots, _total_walked, float(Time.get_ticks_msec() - _start_ms) / 1000.0])


func _log(line: String) -> void:
	_last_line = line.substr(0, 90)
	print("[PT] %s" % line)


func _v3(v: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]
