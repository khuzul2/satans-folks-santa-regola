class_name SaveStore
extends RefCounted
## The files of the valleys in one folder (architecture.md 9, game-design.md 11): `<slot>.json`, with `.tmp` (being written)
## and `.bak` (the one before), and `current.json`, which names the valley played last. Nothing here ever deletes a valley:
## a file that cannot be read and a valley that makes room for a new one are renamed. Removed is only a `.tmp` this game has
## just written and found incomplete.

## NEWER: a newer version of the game wrote one of the files; none of them is read, renamed or written over.
enum Status { NONE, OK, UNREADABLE, NEWER }

const DEFAULT_DIR: String = "user://valleys"
const SLOTS: Array[StringName] = [&"valley_1", &"valley_2", &"valley_3"]
const CURRENT_FILE: String = "current.json"
const TMP: String = ".tmp"
const BAK: String = ".bak"
const REQUIRED_PARTS: Array[String] = ["valley", "run", "player", "time", "world"]
## A rename that fails is tried again: a virus scanner holds a new file for a moment.
const RENAME_TRIES: int = 5
const RENAME_WAIT_MS: int = 20

## Tests: a full disk. A write keeps only this many bytes and reports nothing, as Godot's FileAccess does. -1: off.
static var disk_room_bytes: int = -1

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


static func is_newer(text: String) -> bool:
	var json: JSON = JSON.new()
	if text.is_empty() or json.parse(text) != OK or not json.data is Dictionary:
		return false
	var d: Dictionary = json.data
	return JsonUtil.get_int(d, "version", 0) > GameState.CURRENT_VERSION


## A complete file: a save for a valley's file, any JSON object for the pointer. A file cut short is neither.
static func _is_whole(p: String) -> bool:
	if not FileAccess.file_exists(p):
		return false
	var text: String = FileAccess.get_file_as_string(p)
	if not p.get_file().begins_with(CURRENT_FILE):
		return not parse(text).is_empty()
	var json: JSON = JSON.new()
	return not text.is_empty() and json.parse(text) == OK and json.data is Dictionary


## A complete `.tmp` not older than the file it was to replace: its renaming failed or the process died in between.
static func _tmp_is_newer(file: String) -> bool:
	return _is_whole(file + TMP) and (not _is_whole(file) or int_time(file + TMP) >= int_time(file))


## `.tmp` into place, the old file to `.bak` (to `.broken<N>` when it cannot be read).
static func _promote(file: String) -> Error:
	var error: Error = FAILED
	for i: int in RENAME_TRIES:
		if i > 0:
			OS.delay_msec(RENAME_WAIT_MS)
		if _is_whole(file):
			DirAccess.rename_absolute(file, file + BAK)
		elif FileAccess.file_exists(file) and FileAccess.open(file, FileAccess.READ) != null:
			DirAccess.rename_absolute(file, _unused("%s.broken" % file))
		error = DirAccess.rename_absolute(file + TMP, file)
		if error == OK:
			break
	return error


## Reads a valley. A good file after a bad one: the bad ones are renamed and kept. Nothing good: nothing is touched
## (the status says so; call `keep_aside` once the player has been told).
func read(slot: StringName) -> Result:
	var out: Result = Result.new()
	var main: String = path(slot)
	var order: Array[String] = candidates(slot)
	for p: String in order:
		if FileAccess.file_exists(p) and is_newer(FileAccess.get_file_as_string(p)):
			out.status = Status.NEWER
			return out
	if _is_whole(main) and _tmp_is_newer(main):
		order = [main + TMP, main, main + BAK]
	for p: String in order:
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
	if out.source == main + TMP and _promote(main) == OK:    # if not, the next write puts it in place before it opens .tmp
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


## `.tmp`, read back, the old file to `.bak`, `.tmp` into place. Safe to call from the writer thread. On an error the file
## and `.bak` hold what they held, and a complete `.tmp` is never opened for writing before it is in place.
static func write_atomic(file: String, text: String) -> Error:
	var made: Error = DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	if made != OK and made != ERR_ALREADY_EXISTS:
		return made
	if FileAccess.file_exists(file) and is_newer(FileAccess.get_file_as_string(file)):
		return ERR_FILE_UNRECOGNIZED
	if _tmp_is_newer(file):
		var put: Error = _promote(file)
		if put != OK:
			return put
	var bytes: PackedByteArray = text.to_utf8_buffer()
	var f: FileAccess = FileAccess.open(file + TMP, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes if disk_room_bytes < 0 else bytes.slice(0, disk_room_bytes))
	f.close()
	# Neither flush() nor get_error() tells that the disk was full: only the file itself does.
	if FileAccess.get_file_as_bytes(file + TMP) != bytes:
		DirAccess.remove_absolute(file + TMP)
		return ERR_FILE_CANT_WRITE
	return _promote(file)


## {"slot": StringName, "seed": int} of the valley played last; the newest valley when the pointer is lost; {} for none.
func current() -> Dictionary:
	var json: JSON = JSON.new()
	var file: String = dir.path_join(CURRENT_FILE)
	var order: Array[String] = [file, file + TMP, file + BAK]
	if _is_whole(file) and _tmp_is_newer(file):
		order = [file + TMP, file, file + BAK]
	for p: String in order:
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
