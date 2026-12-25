class_name SaveStore
extends RefCounted
## The files of the valleys in one folder (architecture.md 9, game-design.md 11): `<slot>.json`, with `.tmp` (being written)
## and `.bak` (the one before), and `current.json`, which names the valley played last. Nothing here ever deletes a valley:
## a file that cannot be read and a valley that makes room for a new one are renamed.

enum Status { NONE, OK, UNREADABLE }

const DEFAULT_DIR: String = "user://valleys"
const SLOTS: Array[StringName] = [&"valley_1", &"valley_2", &"valley_3"]
const CURRENT_FILE: String = "current.json"
const TMP: String = ".tmp"
const BAK: String = ".bak"
const REQUIRED_PARTS: Array[String] = ["valley", "run", "player", "time", "world"]

var dir: String


class Result:
	extends RefCounted
	var status: int = Status.NONE
	var data: Dictionary = {}                 # migrated to today's version
	var source: String = ""                   # the file it was read from
	var unreadable: Array[String] = []        # files that exist and are not a save this game can read
	var kept: Array[String] = []              # ... under the names they were renamed to


func _init(p_dir: String = DEFAULT_DIR) -> void:
	dir = p_dir


func path(slot: StringName) -> String:
	return dir.path_join("%s.json" % slot)


func candidates(slot: StringName) -> Array[String]:
	var main: String = path(slot)
	return [main, main + TMP, main + BAK]                   # the load order of architecture.md 9


func has_files(slot: StringName) -> bool:
	for p: String in candidates(slot):
		if FileAccess.file_exists(p):
			return true
	return false


## The save data of a text, brought up to date; {} when it is rubbish, cut short or from a newer game.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if text.is_empty() or json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	for part: String in REQUIRED_PARTS:
		if not d.get(part) is Dictionary:
			return {}
	return SaveMigrations.migrate(d)


## Reads a valley. A good file after a bad one: the bad ones are renamed and kept. Nothing good: nothing is touched
## (the status says so; call `keep_aside` once the player has been told).
func read(slot: StringName) -> Result:
	var out: Result = Result.new()
	var main: String = path(slot)
	for p: String in candidates(slot):
		if not FileAccess.file_exists(p):
			continue
		var d: Dictionary = parse(FileAccess.get_file_as_string(p))
		if d.is_empty():
			out.unreadable.append(p)
			continue
		out.status = Status.OK
		out.data = d
		out.source = p
		break
	if out.status != Status.OK:
		out.status = Status.UNREADABLE if not out.unreadable.is_empty() else Status.NONE
		return out
	out.kept = keep_aside(out.unreadable)
	if out.source == main + TMP:
		DirAccess.rename_absolute(out.source, main)          # the next write starts by truncating .tmp: this state must not live there
		out.source = main
	return out


## Renames each file to `<name>.broken<N>`.
func keep_aside(paths: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for p: String in paths:
		var to: String = _unused("%s.broken" % p)
		if DirAccess.rename_absolute(p, to) == OK:
			out.append(to)
			Log.warn(&"saves", &"unreadable_kept", {"file": to.get_file()})
	return out


static func _unused(stem: String) -> String:
	var n: int = 1
	while FileAccess.file_exists("%s%d" % [stem, n]):
		n += 1
	return "%s%d" % [stem, n]


## `.tmp`, flush, the old file to `.bak`, `.tmp` into place. Safe to call from the writer thread.
static func write_atomic(file: String, text: String) -> Error:
	var made: Error = DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	if made != OK and made != ERR_ALREADY_EXISTS:
		return made
	var f: FileAccess = FileAccess.open(file + TMP, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	var wrote: Error = f.get_error()
	f.close()
	if wrote != OK:
		return wrote                                         # a full disk: the file in place stays as it is
	if FileAccess.file_exists(file):
		DirAccess.rename_absolute(file, file + BAK)
	return DirAccess.rename_absolute(file + TMP, file)


## {"slot": StringName, "seed": int} of the valley played last; the newest valley when the pointer is lost; {} for none.
func current() -> Dictionary:
	var json: JSON = JSON.new()
	var file: String = dir.path_join(CURRENT_FILE)
	for p: String in [file, file + TMP, file + BAK]:
		if FileAccess.file_exists(p) and json.parse(FileAccess.get_file_as_string(p)) == OK and json.data is Dictionary:
			var d: Dictionary = json.data
			var slot: StringName = JsonUtil.get_sname(d, "slot")
			if SLOTS.has(slot):
				return {"slot": slot, "seed": JsonUtil.big_from_json(d.get("seed", "0"))}
	var newest: StringName = &""
	var at: int = -1
	for slot: StringName in SLOTS:
		for p: String in candidates(slot):
			if FileAccess.file_exists(p) and int_time(p) > at:
				at = int_time(p)
				newest = slot
	return {} if newest == &"" else {"slot": newest, "seed": 0}


static func int_time(file: String) -> int:
	var t: int = FileAccess.get_modified_time(file)
	return t


func set_current(slot: StringName, valley_seed: int) -> void:
	write_atomic(dir.path_join(CURRENT_FILE), JSON.stringify({"slot": String(slot), "seed": JsonUtil.big_to_json(valley_seed)}))


## An empty slot for a new valley. With all three taken, the one played longest ago (never `keep`) is renamed to
## `<slot>.json...retired<N>` and its slot is free.
func free_slot(keep: StringName = &"") -> StringName:
	for slot: StringName in SLOTS:
		if slot != keep and not has_files(slot):
			return slot
	var oldest: StringName = &""
	var at: int = 0
	for slot: StringName in SLOTS:
		if slot == keep:
			continue
		var newest: int = 0
		for p: String in candidates(slot):
			if FileAccess.file_exists(p):
				newest = maxi(newest, int_time(p))
		if oldest == &"" or newest < at:
			oldest = slot
			at = newest
	for p: String in candidates(oldest):
		if FileAccess.file_exists(p):
			DirAccess.rename_absolute(p, _unused("%s.retired" % p))
	Log.info(&"saves", &"valley_retired", {"slot": oldest})
	return oldest
