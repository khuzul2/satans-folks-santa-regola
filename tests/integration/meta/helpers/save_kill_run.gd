class_name SaveKillRun
extends RefCounted
## Starts SaveKillDriver, kills it at a random moment, starts it again, and checks what came back against what the journal
## says had happened: at most 60 s of play lost, a file always there once one was written, no death undone.

const DRIVER: String = "res://tests/integration/meta/helpers/save_kill_driver.tscn"
const BOOT_LIMIT_MS: int = 90000
const LOSS_LIMIT_S: int = 60
const BOOT_KILL_ONE_IN: int = 8                  # this often the process dies while it is still loading

var dir: String
var failures: Array[String] = []
var kills: int = 0
var boot_kills: int = 0
var deaths_seen: int = 0                         # runs that ended, confirmed by a later start
var villagers_acked: int = 0
var worst_loss_s: int = 0
var longest_session_s: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pid: int = -1
var _read: int = 0                               # journal lines already judged
var _last_s: int = 0
var _run: int = 1
var _died: bool = false
var _written: bool = false
var _must_be_dead: Dictionary[String, bool] = {}
var _max_play_ms: int
var _boot_ms: int = 4000


func _init(p_dir: String, seed_value: int, max_play_ms: int) -> void:
	dir = p_dir
	_rng.seed = seed_value
	_max_play_ms = max_play_ms


## Starts the game on the same save folder. `check` first with `poll`, then `finish`.
func start() -> void:
	var args: PackedStringArray = ["--headless", "--quiet", "--audio-driver", "Dummy", "--fixed-fps", "60", "--path",
			ProjectSettings.globalize_path("res://"), DRIVER, "--", "--save-dir=%s" % dir, "--driver-seed=%d" % _rng.randi()]
	_pid = OS.create_process(OS.get_executable_path(), args)


## One game: started, played for a random time, killed, its journal judged.
func step(during_boot: bool = false) -> void:
	start()
	var t0: int = Time.get_ticks_msec()
	if during_boot and _written:
		OS.delay_msec(_rng.randi_range(0, _boot_ms))
		boot_kills += 1
	else:
		while not _loaded() and Time.get_ticks_msec() - t0 < BOOT_LIMIT_MS and OS.is_process_running(_pid):
			OS.delay_msec(20)
		if not _loaded():
			failures.append("kill %d: the game never loaded" % kills)
		else:
			_boot_ms = Time.get_ticks_msec() - t0
			OS.delay_msec(_rng.randi_range(0, _max_play_ms))
	if not OS.is_process_running(_pid):
		failures.append("kill %d: the game had ended by itself" % kills)
	OS.kill(_pid)                                    # SIGKILL or TerminateProcess; returns once the process is gone
	kills += 1
	_judge()


func random_boot_kill() -> bool:
	return _rng.randi_range(1, BOOT_KILL_ONE_IN) == 1


func _lines() -> PackedStringArray:
	var file: String = dir.path_join("journal.txt")
	if not FileAccess.file_exists(file):
		return PackedStringArray()
	var all: PackedStringArray = FileAccess.get_file_as_string(file).split("\n")
	all.remove_at(all.size() - 1)                  # the empty end, or a line still being written
	return all


func _loaded() -> bool:
	var all: PackedStringArray = _lines()
	for i: int in range(_read, all.size()):
		if all[i].begins_with("loaded "):
			return true
	return false


func _judge() -> void:
	var all: PackedStringArray = _lines()
	var session_from: int = _last_s
	for i: int in range(_read, all.size()):
		var words: PackedStringArray = all[i].split(" ")
		var f: Dictionary[String, String] = {}
		for w: String in words.slice(1):
			f[w.get_slice("=", 0)] = w.get_slice("=", 1)
		match words[0]:
			"loaded":
				_check_load(f)
				session_from = _last_s
			"tick":
				_last_s = f["s"].to_int()
				longest_session_s = maxi(longest_session_s, _last_s - session_from)
			"written":
				_written = true
			"acked":
				_must_be_dead[f["id"]] = true
				villagers_acked += 1
			"died":
				_died = true
	_read = all.size()
	if _written:
		var store: SaveStore = SaveStore.new(dir)
		var readable: bool = false
		for p: String in store.candidates(SaveStore.SLOTS[0]):
			readable = readable or (FileAccess.file_exists(p) and not SaveStore.parse(FileAccess.get_file_as_string(p)).is_empty())
		if not readable:
			failures.append("kill %d: no readable save file left" % kills)


func _check_load(f: Dictionary[String, String]) -> void:
	var s: int = f["s"].to_int()
	var run: int = f["run"].to_int()
	var dead: PackedStringArray = f["dead"].split(",", false)
	var lost: int = _last_s - s
	worst_loss_s = maxi(worst_loss_s, lost)
	if lost > LOSS_LIMIT_S:
		failures.append("kill %d: %d s of play lost (%d, loaded %d)" % [kills, lost, _last_s, s])
	for id: String in _must_be_dead:
		if not id in dead:
			failures.append("kill %d: %s was dead and is alive again" % [kills, id])
	for id: String in dead:
		_must_be_dead[id] = true
	if _died and run != _run + 1:
		failures.append("kill %d: the player died in run %d and run %d was loaded" % [kills, _run, run])
	if run < _run or run > _run + 1:
		failures.append("kill %d: run %d after run %d" % [kills, run, _run])
	if run > _run:
		deaths_seen += 1
	if f["deaths"].to_int() != run - 1:
		failures.append("kill %d: %d deaths in run %d" % [kills, f["deaths"].to_int(), run])
	_run = run
	_died = false
	_last_s = s
