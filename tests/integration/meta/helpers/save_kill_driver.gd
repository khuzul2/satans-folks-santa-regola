extends Node
## The game process of the kill test (M3-13): the real scenes/main.tscn, saving into --save-dir, while things happen to it:
## seconds pass, the player walks on, villagers die, now and then the player. Everything is noted in <save-dir>/journal.txt
## (flushed line by line, so a killed process leaves it whole); SaveKillRun kills the process and reads it.

const MAIN: String = "res://scenes/main.tscn"
const PLAY_S: String = "driver_s"                 # seconds played in this valley, kept in ValleyState.hollow
const SEED_ARG: String = "--driver-seed="
const KILL_EVERY_S: int = 7
const DIE_ONE_IN: int = 150
const STEP_M: float = 0.02

var _main: GameMain
var _journal: FileAccess
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _frames: int = 0
var _pending: Dictionary[StringName, int] = {}    # villager -> the write that must hold the death
var _dead: bool = false


func _ready() -> void:
	var dir: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(SaveSession.SAVE_DIR_ARG):
			dir = a.substr(SaveSession.SAVE_DIR_ARG.length())
		elif a.begins_with(SEED_ARG):
			_rng.seed = a.substr(SEED_ARG.length()).to_int()
	DirAccess.make_dir_recursive_absolute(dir)
	var file: String = dir.path_join("journal.txt")
	_journal = FileAccess.open(file, FileAccess.READ_WRITE if FileAccess.file_exists(file) else FileAccess.WRITE)
	_journal.seek_end()
	_note("start")
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().physics_frame
	Saves.service.written.connect(_on_written)
	_note("loaded run=%d deaths=%d s=%d dead=%s" % [Game.state.valley.run_number, Game.state.valley.deaths, _played(),
			",".join(PackedStringArray(Game.state.valley.dead_npcs.keys()))])
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if _main == null or not _main.is_ready_to_play or _dead:
		return
	_frames += 1
	_main.player.global_position.z -= STEP_M
	if _frames % 60 != 0:
		return
	var s: int = _played() + 1
	Game.state.valley.hollow[PLAY_S] = s
	_note("tick s=%d" % s)
	if _rng.randi_range(1, KILL_EVERY_S) == 1:
		var id: StringName = StringName("amb_%d" % s)
		_pending[id] = Saves.service.last_seq + 1
		Game.kill_npc(id, &"player", 1)
		_note("killed id=%s" % id)
	if _rng.randi_range(1, DIE_ONE_IN) == 1:
		_dead = true
		var run: int = Game.state.valley.run_number
		_main.player.wounds.hurt(3)
		while not _main.player.wounds.dead:
			_main.player.wounds.hurt(3)
		_note("died run=%d" % run)                    # Game.end_run has returned: it is on disk


func _on_written(seq: int) -> void:
	_note("written seq=%d" % seq)
	for id: StringName in _pending.keys():
		if seq >= _pending[id]:
			_note("acked id=%s" % id)
			_pending.erase(id)


func _played() -> int:
	return JsonUtil.get_int(Game.state.valley.hollow, PLAY_S)


func _note(line: String) -> void:
	_journal.store_line(line)
	_journal.flush()
