extends Node
## M3-13 "Done when": kill the game at random moments many times. Two games at a time, each in a folder of its own.
##   godot --headless --path . res://tools/save_kill/kill_run.tscn -- --kills=50 --out=<folder> [--seed=1] [--lanes=2]
## Prints one line per kill and `[KILL] done kills=N failures=M ...`; exit code 1 on a failure.

const MAX_PLAY_MS: int = 14000


func _ready() -> void:
	var opts: Dictionary[String, String] = {"kills": "50", "seed": "1", "lanes": "2", "out": "user://save_kill"}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
	var total: int = opts["kills"].to_int()
	var lanes: Array[Thread] = []
	var runs: Array[SaveKillRun] = []
	var n: int = opts["lanes"].to_int()
	for i: int in n:
		var dir: String = ProjectSettings.globalize_path(opts["out"]).path_join("lane%d_%d" % [i, Time.get_ticks_usec()])
		var run: SaveKillRun = SaveKillRun.new(dir, opts["seed"].to_int() * 100 + i, MAX_PLAY_MS)
		runs.append(run)
		var share: int = total / n + (1 if i < total % n else 0)
		var t: Thread = Thread.new()
		t.start(_lane.bind(run, share, i))
		lanes.append(t)
	for t: Thread in lanes:
		t.wait_to_finish()
	var failed: Array[String] = []
	var sums: Dictionary[String, int] = {"kills": 0, "boot_kills": 0, "player_deaths": 0, "villager_deaths": 0, "worst_loss_s": 0,
			"longest_session_s": 0}
	for run: SaveKillRun in runs:
		failed.append_array(run.failures)
		sums["kills"] += run.kills
		sums["boot_kills"] += run.boot_kills
		sums["player_deaths"] += run.deaths_seen
		sums["villager_deaths"] += run.villagers_acked
		sums["worst_loss_s"] = maxi(sums["worst_loss_s"], run.worst_loss_s)
		sums["longest_session_s"] = maxi(sums["longest_session_s"], run.longest_session_s)
	for line: String in failed:
		print("[KILL] fail ", line)
	print("[KILL] done failures=%d %s" % [failed.size(), str(sums)])
	get_tree().quit(1 if not failed.is_empty() else 0)


func _lane(run: SaveKillRun, share: int, lane: int) -> void:
	for i: int in share:
		run.step(run.random_boot_kill())
		print("[KILL] lane=%d kill=%d failures=%d" % [lane, run.kills, run.failures.size()])
	run.step()                                        # one more start judges what the last kill left
	run.kills -= 1
