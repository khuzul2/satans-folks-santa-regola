extends Node
## Runs the DuelBot from the command line.
##   python tools/gd.py play --background res://tools/playtest/duel_bot.tscn -- --archetype=all --count=20 --seed=1 [--enemies=1]
##        [--weapon=5] [--sidestep=0.5] [--out=<abs file.json>] [--speed=1]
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
	Game.new_game(_arg("seed", "1").to_int())
	var bot: DuelBot = DuelBot.new()
	add_child(bot)
	bot.weapon_slot = _arg("weapon", "5").to_int()
	bot.enemies_per_duel = _arg("enemies", "1").to_int()
	bot.sidestep_skill = _arg("sidestep", "0.5").to_float()
	await bot.setup(self)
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
