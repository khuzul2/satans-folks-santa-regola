extends Node
## Autoload Log (architecture.md 5). Structured lines: `[SYSTEM] event key=value ...`.
## Tests and tools parse these lines, so the format is part of the contract.

var last_line: String = ""        # the most recent line, for tests
var error_count: int = 0
var warn_count: int = 0


func info(system: StringName, event: StringName, fields: Dictionary = {}) -> void:
	_emit("INFO", system, event, fields)


func warn(system: StringName, event: StringName, fields: Dictionary = {}) -> void:
	warn_count += 1
	_emit("WARN", system, event, fields)


func error(system: StringName, event: StringName, fields: Dictionary = {}) -> void:
	error_count += 1
	_emit("ERROR", system, event, fields)


## Builds the line without printing it.
static func format_line(system: StringName, event: StringName, fields: Dictionary, level: String = "INFO") -> String:
	var line: String = "[%s] %s" % [String(system).to_upper(), String(event)]
	for k: Variant in fields:
		line += " %s=%s" % [str(k), _fmt(fields[k])]
	if level != "INFO":
		line += " level=%s" % level.to_lower()
	return line


static func _fmt(v: Variant) -> String:
	if v is float:
		var f: float = v
		return "%.3f" % f
	if v is Vector3:
		var p: Vector3 = v
		return "(%.2f,%.2f,%.2f)" % [p.x, p.y, p.z]
	var s: String = str(v)
	if s.contains(" "):
		return "\"%s\"" % s
	return s


func _emit(level: String, system: StringName, event: StringName, fields: Dictionary) -> void:
	last_line = format_line(system, event, fields, level)
	if level == "ERROR":
		flush()                               # in its place among the lines before it, and out at once
		printerr(last_line)
	elif not aside:
		print(last_line)
	else:
		_lock.lock()
		_waiting.append(last_line)
		_lock.unlock()


# --- printed aside -----------------------------------------------------------------------------------------------
# print() takes 3 to 17 ms on Windows when something (a launcher, a shell) sends the game's output to a file: with a line or two a
# blow that was a stutter. In a game with a picture a worker prints the lines, in their order, once a frame.

var aside: bool = false

var _waiting: PackedStringArray = PackedStringArray()
var _lock: Mutex = Mutex.new()
var _task: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	aside = DisplayServer.get_name() != "headless"


func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if not _waiting.is_empty():               # (only this thread adds to it or starts the worker, unless a worker logs)
		_task = WorkerThreadPool.add_task(_print_waiting, false, "log lines")


func _exit_tree() -> void:
	flush()


## Prints what still waits, now.
func flush() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_print_waiting()


func _print_waiting() -> void:
	_lock.lock()
	var lines: PackedStringArray = _waiting
	_waiting = PackedStringArray()
	_lock.unlock()
	for line: String in lines:
		print(line)
