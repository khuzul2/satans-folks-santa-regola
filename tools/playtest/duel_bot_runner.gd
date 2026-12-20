extends Node
## Runs the DuelBot from the command line.
##   python tools/gd.py play --background res://tools/playtest/duel_bot.tscn -- --archetype=all --count=20 --seed=1 [--enemies=1]
##        [--weapon=5] [--type=struck|red_eyes|brigands|revived] [--lights_out=1] [--lantern=1] [--sidestep=0.5] [--out=<abs file.json>] [--speed=1]
##   python tools/gd.py play --background res://tools/playtest/duel_bot.tscn -- --wave --count=10 --seed=1 [--weapons=1,2,3,4,5]
##        [--type=struck|red_eyes|brigands|revived] [--lights_out=1] [--lantern=1] [--sidestep=0.5] [--shove=0.5] [--kite=0] [--block=0.4] [--speed=4] [--out=<abs file.json>]     (M2-18: seeded night-ambush waves in the yard)
## Prints one `[DUEL]` line per duel and a `[DUEL] summary` per archetype; the process ends when it is done.

const ALL: Array[StringName] = [&"dummy", &"villager", &"watchman", &"wolf"]


func _arg(key: String, default_value: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return default_value


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var speed: float = _arg("speed", "1").to_float()
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = speed
	if speed > 1.0:
		Engine.physics_ticks_per_second = roundi(60.0 * speed)      # a physics step of the game stays 1/60 s (time_scale scales delta)
	Game.new_game(_arg("seed", "1").to_int())
	var bot: DuelBot = DuelBot.new()
	add_child(bot)
	bot.weapon_slot = _arg("weapon", "5").to_int()
	bot.enemies_per_duel = _arg("enemies", "1").to_int()
	bot.sidestep_skill = _arg("sidestep", "0.5").to_float()
	await bot.setup(self)
	if OS.get_cmdline_user_args().has("--wave"):
		await _run_waves(bot)
		return
	var which: String = _arg("archetype", "all")
	var list: Array[StringName] = []
	if which == "all":
		list.append_array(ALL)
	else:
		list.append(StringName(which))
	var count: int = _arg("count", "20").to_int()
	var base_seed: int = _arg("seed", "1").to_int()
	var report: Dictionary = {}
	for arch: StringName in list:
		var results: Array[DuelBot.Result] = await bot.run_batch(arch, count, base_seed)
		for r: DuelBot.Result in results:
			print("[DUEL] %s seed=%d %s %.2fs wounds=%d hits=%d/%d errors=%d" % [arch, r.seed_value, r.outcome, r.time_s,
					r.wounds, r.hits_dealt, r.hits_taken, r.errors.size()])
		for r: DuelBot.Result in results:
			for e: String in r.errors.slice(0, 2):
				print("[DUEL] error seed=%d: %s" % [r.seed_value, e])
		var summary: DuelBot.Summary = DuelBot.summarize(results)
		print("[DUEL] summary %s %s" % [arch, JSON.stringify(summary.to_dict())])
		report[String(arch)] = summary.to_dict()
	var out: String = _arg("out", "")
	if out != "":
		var f: FileAccess = FileAccess.open(out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "  "))
	bot.teardown()
	get_tree().quit()


func _run_waves(bot: DuelBot) -> void:
	bot.shove_skill = _arg("shove", "0.5").to_float()
	bot.block_skill = _arg("block", "0.4").to_float()
	bot.kite_skill = _arg("kite", "0.0").to_float()
	bot.trace_s = _arg("trace", "0").to_float()
	bot.wave_type = StringName(_arg("type", String(WaveDirector.TYPE_STRUCK)))
	bot.lights_out = _arg("lights_out", "0") == "1"
	bot.torch = _arg("lantern", "0") == "1"                 # P2-G: the player holds a lit lantern (the shades keep out of its light)
	var slots: Array[int] = []
	for part: String in _arg("weapons", "1,2,3,4,5").split(","):
		slots.append(part.to_int())
	var count: int = _arg("count", "10").to_int()
	var base_seed: int = _arg("seed", "1").to_int()
	var all: Array[DuelBot.WaveResult] = []
	var report: Dictionary = {}
	for slot: int in slots:
		var results: Array[DuelBot.WaveResult] = await bot.run_waves([slot] as Array[int], count, base_seed)
		for r: DuelBot.WaveResult in results:
			print("[WAVE] %s %s seed=%d %s clear=%.1fs wounds=%d (peak %d) hits=%d landed f/e=%d/%d of %d/%d fodder=%d/%d elite=%d/%d alive=%d kills=%d escaped=%d risen=%d errors=%d" % [r.type, r.weapon,
					r.seed_value, r.outcome, r.time_s, r.wounds_end, r.wounds_peak, r.hits_taken, r.landed_fodder, r.landed_elite,
					r.started_fodder, r.started_elite, r.peak_fodder_attackers, r.fodder, r.peak_elite_attackers, r.elites, r.peak_alive,
					r.kills, r.escaped, r.risen, r.errors.size()])
			for e: String in r.errors.slice(0, 2):
				print("[WAVE] error %s seed=%d: %s" % [r.weapon, r.seed_value, e])
		all.append_array(results)
		var per: Dictionary = DuelBot.summarize_waves(results)
		print("[WAVE] summary slot %d %s" % [slot, JSON.stringify(per)])
		report["slot_%d" % slot] = per
	var total: Dictionary = DuelBot.summarize_waves(all)
	print("[WAVE] summary all %s" % JSON.stringify(total))
	report["all"] = total
	var out: String = _arg("out", "")
	if out != "":
		var f: FileAccess = FileAccess.open(out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "  "))
	bot.teardown()
	get_tree().quit()
