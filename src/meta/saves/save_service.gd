class_name SaveService
extends Node
## What the autoload Saves does (architecture.md 9): writes the current valley by itself. Off until `begin`; only GameMain
## calls that, so tests, captures and tools never write. Writes: every INTERVAL_S, at each bell, after a deed, a Cede, a
## change of wound tier, a death, a change of items, a find, a step of the opening (GameMain) and on quit. Requests are
## gathered: at most one write a frame. The state is serialised here (at most SERIALISE_BUDGET_MS) and written by SaveWriter;
## the end of a run is written before this function returns.

signal written(seq: int)
signal write_failed                      # the first failed write; not again until a write has succeeded

## Under the 60 s that may be lost (BALANCE: architecture.md 9 "every 60 s").
const INTERVAL_S: float = 55.0
const SERIALISE_BUDGET_MS: float = 2.0

var store: SaveStore
var slot: StringName = &""
var gather: Callable = Callable()      # func(state_dict: Dictionary) -> void, after Game.state has been brought up to date
var prepare: Callable = Callable()     # func() -> void: writes what only the scene knows into Game.state
var suspended: bool = false            # the combat yard: nothing of it may reach the file
var writes: int = 0
var last_serialise_ms: float = 0.0
var last_seq: int = 0
var failing: bool = false                # the last write failed

var _writer: SaveWriter = SaveWriter.new()
var _queued: bool = false
var _since_s: float = 0.0
var _tier: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Bus.bell_rang.connect(func(_b: Enums.Bell) -> void: request())
	Bus.deed_committed.connect(func(_d: Deed) -> void: request())
	Bus.sin_ceded.connect(func(_s: Enums.Sin, _v: int, _f: bool) -> void: request())
	Bus.actor_died.connect(func(_a: StringName, _k: StringName, _w: int) -> void: request())
	Bus.item_changed.connect(func(_i: StringName, _c: int) -> void: request())
	Bus.evidence_found.connect(func(_e: Evidence, _f: StringName) -> void: request())
	Bus.truth_found.connect(func(_t: StringName) -> void: request())
	Bus.truth_spoken.connect(func(_t: StringName, _e: StringName) -> void: request())
	Bus.mark_gained.connect(func(_m: StringName, _s: int) -> void: request())
	Bus.dialogue_ended.connect(func(_n: StringName) -> void: request())
	Bus.ritual_finished.connect(func(_r: StringName, _ok: bool) -> void: request())
	Bus.player_wounded.connect(_on_wounded)
	Bus.run_ended.connect(_on_run_ended)


func begin(p_store: SaveStore, p_slot: StringName) -> void:
	store = p_store
	slot = p_slot
	suspended = false
	failing = false
	_queued = false
	_since_s = 0.0
	_tier = int(Game.tier_of(Game.state.player.wound_points))


func end() -> void:
	_writer.drain()
	_report()
	store = null
	slot = &""
	gather = Callable()
	prepare = Callable()
	_queued = false


func is_saving() -> bool:
	return store != null and not suspended


## A write at the end of this frame.
func request() -> void:
	if not is_saving() or _queued:
		return
	_queued = true
	_flush.call_deferred()


## Writes now and returns once it is on disk. False when saving is off or the write failed.
func save_now() -> bool:
	if not is_saving():
		return false
	_queued = false
	_push()
	_writer.drain()
	return _report()


## The write before the game or the valley is left: what the village has yet to book goes in first.
func save_leaving() -> bool:
	var witness: WitnessService = WitnessService.current()
	if witness != null and witness.watch != null and witness.watch.is_inside_tree():
		witness.watch.settle_now()
	return save_now()


func _flush() -> void:
	if not _queued:
		return
	_queued = false
	if is_saving():
		_push()


func _push() -> void:
	if prepare.is_valid():
		prepare.call()
	var t0: int = Time.get_ticks_usec()
	Rng.save_states()
	var d: Dictionary = Game.state.to_dict()
	if gather.is_valid():
		gather.call(d)
	var text: String = JSON.stringify(d, "", true, true)       # as GameState.to_json: full float precision
	last_serialise_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	if last_serialise_ms > SERIALISE_BUDGET_MS:
		Log.warn(&"saves", &"slow_serialise", {"ms": last_serialise_ms, "bytes": text.length()})
	_since_s = 0.0
	writes += 1
	last_seq = _writer.push(store.path(slot), text)


func _process(delta: float) -> void:
	_report()
	if not is_saving():
		return
	_since_s += delta
	if _since_s >= INTERVAL_S:
		request()


## Logs the finished writes; false if one of them failed.
func _report() -> bool:
	var ok: bool = true
	for r: Dictionary in _writer.take_results():
		var error: int = r["error"]
		var seq: int = r["seq"]
		if error != OK:
			ok = false
			Log.error(&"saves", &"write_failed", {"error": error, "file": str(r["path"]).get_file()})
			if not failing:
				failing = true
				write_failed.emit()
			continue
		failing = false
		var ms: float = r["ms"]
		Log.info(&"saves", &"written", {"seq": seq, "serialise_ms": last_serialise_ms, "write_ms": ms})
		written.emit(seq)
	return ok


func _on_wounded(_points: int, tier: Enums.WoundTier) -> void:
	if int(tier) != _tier:
		_tier = int(tier)
		request()


## A run that has ended is on disk, marked as over, before anybody can see it (game-design.md 11).
func _on_run_ended(_cause: Enums.RunEnd) -> void:
	if not is_saving():
		return
	Game.state.run.flags[NextRun.RUN_OVER] = 1
	save_now()


func _exit_tree() -> void:
	_writer.stop()
