extends Node
## A village day in the real world, watched by VillageProbe. One part of the day per process:
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://tools/playtest/village_day.tscn -- --from=5 --to=8 --out=<abs json>
## `--scale=N` sets Engine.time_scale (default 2: the physics step is then 1/30 s). `--turn=0` keeps the player's eyes still.
## `--children=1` switches the children on (VillageTuning.children_present).

const SPOT: Vector2 = Vector2(5.0, 9.0)
const TURN_S: float = 60.0                  # the player's eyes go round once in this many game seconds
const SETTLE_TICKS: int = 200
const REPORT_HOURS: Array[float] = [19.0, 20.0, 22.5, 23.5, 2.0, 4.0]


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _ready() -> void:
	var from_h: float = _arg("from", "5").to_float()
	var to_h: float = _arg("to", "8").to_float()
	var time_scale: float = _arg("scale", "2").to_float()
	var turning: bool = _arg("turn", "1") != "0"
	var t0: int = Time.get_ticks_msec()
	var tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning     # held, or the director would load it anew
	tuning.children_present = _arg("children", "0") != "0"
	Game.new_game(_arg("seed", "1").to_int())
	Clock.hold(&"loading", true)
	var slice: VillageSlice = VillageSlice.build(self, from_h, SPOT, 0.0)
	await slice.settle()
	for i: int in range(SETTLE_TICKS):
		await get_tree().physics_frame
	Clock.hold(&"loading", false)
	var probe: VillageProbe = VillageProbe.new(slice)
	var tick_s: float = time_scale / 60.0
	Engine.time_scale = time_scale
	var start: float = ClockRules.seconds_of_hour(from_h, Clock.tuning)
	var span: float = fposmod(ClockRules.seconds_of_hour(to_h, Clock.tuning) - start, Clock.tuning.cycle_real_s)
	if span <= 0.0:
		span = Clock.tuning.cycle_real_s
	var elapsed: float = 0.0
	var next_report: int = 0
	var was_hour: float = from_h
	while elapsed < span:
		await get_tree().physics_frame
		elapsed += tick_s
		if turning:
			slice.player.rotation.y = TAU * elapsed / TURN_S
		probe.sample(tick_s)
		var h: float = Clock.now_hours()
		for r: float in REPORT_HOURS:
			if (was_hour < r and h >= r) or (was_hour > h and h >= r):
				print("[DAY] outdoors at %s: %s" % [VillageProbe.clock_text(), probe.outdoors()])
				if r >= 23.0 or r < 5.0:
					probe.doors_at_night()
		was_hour = h
	var report: Dictionary = probe.report()
	report["from"] = from_h
	report["to"] = to_h
	report["wall_s"] = (Time.get_ticks_msec() - t0) / 1000.0
	var out: String = _arg("out", "")
	if not out.is_empty():
		var f: FileAccess = FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report, " "))
	print("[DAY] %s-%s wall=%.0fs ticks=%d bodies=%d gap mean=%.2f max=%.2f director us mean=%.0f p99=%d max=%d tick us mean=%.0f p99=%d" % [
			from_h, to_h, report["wall_s"], probe.ticks, probe.most_bodies, report["gap_mean"], report["gap_max"], report["director_us_mean"],
			report["director_us_p99"], report["director_us_max"], report["tick_us_mean"], report["tick_us_p99"]])
	print("[DAY] issues %s" % str(probe.issues))
	print("[DAY] children out %.0f s, little one from parent at a standstill mean %.2f max %.2f m" % [report["child_s"], report["beside_mean"],
			report["beside_max"]])
	Engine.time_scale = 1.0
	get_tree().quit()
