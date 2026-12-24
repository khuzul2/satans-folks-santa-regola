extends Node
## What the haunting costs the main thread in the real main scene (MOOD-14), headless:
##   python tools/gd.py tool res://tools/capture/wolf_cost.tscn
## Prints the first appearance, the first leaving with its prints, and the ticks spent looking for a place along the road.

const MAIN: String = "res://scenes/main.tscn"
const EYE_M: float = 1.65
const PATH: Array[Vector2] = [Vector2(3, 300), Vector2(-5, 250), Vector2(0, 196), Vector2(45, 205), Vector2(95, 222),
		Vector2(145, 232), Vector2(195, 214)]
const TICKS_PER_STOP: int = 80

var _main: GameMain
var _haunt: MicletDirector


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	Clock.hold(&"wolf_cost", true)
	_haunt = MicletDirector.current(get_tree())
	_haunt.process_mode = Node.PROCESS_MODE_DISABLED
	Soul.debug_set_shadow(2)
	Game.state.miclet.set(&"opening_over", true)
	Game.state.time.hour = 23.0
	Game.state.time.weather = Enums.Weather.CLEAR

	var tun: MicletTuning = _haunt.tuning
	var view0: MicletView = _view(PATH[3], Vector2(1.0, 0.0))
	_haunt._need_ground()
	while not _haunt.ground.cover_ready():
		await get_tree().process_frame
	var feet: Vector3 = view0.eye.origin + Vector3(50.0, -1.0, 0.0)
	var parts: Dictionary[String, Callable] = {
		"ways": func() -> void: MicletRules.way_spots(1, 1, 1, 0, tun),
		"spots": func() -> void: MicletRules.spots(1, 1, 1, 0, tun),
		"wolf": func() -> void:
			var w: GreyWolf = GreyWolf.make(tun)
			_haunt.stage.add_child(w)
			w.pose(0.0, view0)
			w.queue_free(),
		"mist": func() -> void: MistBank.make(_haunt.stage, _haunt.ground, feet, view0.eye.origin, tun).queue_free(),
		"howl": func() -> void: Audio.play_at(tun.howl_cue, feet),
		"place": func() -> void: _haunt.place(feet, view0),
		"dismiss": func() -> void: _haunt.dismiss(),
		"log": func() -> void: Log.info(&"ai", &"cost_probe", {"pos": feet}),
		"pose": func() -> void:
			if _haunt.wolf != null:
				_haunt.wolf.pose(0.016, view0),
		"visible": func() -> void: _haunt.ground.visible(view0.eye.origin, feet),
		"depth": func() -> void: _haunt.ground.depth_behind(view0.eye.origin, feet, tun.backdrop_max_m),
		"standable": func() -> void: _haunt.ground.standable(feet, tun.slope_max_deg),
	}
	for part: String in parts:
		var line: String = "[COST] %s:" % part
		for i: int in range(3):
			await get_tree().process_frame
			var t: int = Time.get_ticks_usec()
			parts[part].call()
			line += " %.2f" % ((Time.get_ticks_usec() - t) / 1000.0)
		print(line)

	var ticks: Array[float] = []
	var places: Array[float] = []
	var found: int = 0
	var first_tick: float = -1.0
	for leg: int in range(PATH.size() - 1):
		for half: int in range(2):
			var at: Vector2 = PATH[leg].lerp(PATH[leg + 1], 0.25 + 0.5 * half)
			var view: MicletView = _view(at, (PATH[leg + 1] - PATH[leg]).normalized())
			Game.state.time.day = leg * 2 + half
			Game.state.miclet.night_count = 0
			Game.state.miclet.night_key = -1
			_haunt._rest_s = 0.0
			for i: int in range(TICKS_PER_STOP):
				await get_tree().physics_frame
				var t0: int = Time.get_ticks_usec()
				_haunt.step(MicletDirector.LOOK_S, view)
				var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
				if _haunt.wolf != null:
					places.append(ms)
					found += 1
					if found == 1:
						print("[COST] first appearance tick %.2f ms" % ms)
						_haunt.was_seen = true
						t0 = Time.get_ticks_usec()
						_haunt.send_away(MicletRules.LEAVE_PATIENCE, view)
						print("[COST] first send_away with prints %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
					_haunt.dismiss()
					break
				if first_tick < 0.0 and _haunt.ground != null and _haunt.ground.cover_ready():
					first_tick = ms
				ticks.append(ms)
				if ms > 2.0:
					print("[COST] slow look %.2f ms: stop %d tick %d, listed %d, pass at %d" % [ms, leg * 2 + half, i, _haunt._spots.size(), _haunt._index])
	ticks.sort()
	places.sort()
	print("[COST] looking: %d ticks, p50 %.2f p95 %.2f max %.2f ms; %d of %d stops found a place" % [ticks.size(),
			ticks[ticks.size() / 2], ticks[int(ticks.size() * 0.95)], ticks[-1], found, (PATH.size() - 1) * 2])
	print("[COST] ticks that placed the wolf: p50 %.2f max %.2f ms" % [places[places.size() / 2], places[-1]])
	get_tree().quit()


func _view(at: Vector2, heading: Vector2) -> MicletView:
	var view: MicletView = MicletView.new()
	var eye: Vector3 = Vector3(at.x, _main.ground_y(at.x, at.y) + EYE_M, at.y)
	view.eye = Transform3D(Basis.looking_at(Vector3(heading.x, 0.0, heading.y), Vector3.UP), eye)
	view.tan_v = tan(deg_to_rad(75.0) * 0.5)
	view.tan_h = view.tan_v * 16.0 / 9.0
	_main.player.global_position = eye - Vector3(0.0, EYE_M - 0.1, 0.0)
	return view
