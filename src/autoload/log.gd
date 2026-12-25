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
	var t0: int = Time.get_ticks_usec()
	last_line = format_line(system, event, fields, level)
	if level == "ERROR":
		printerr(last_line)
	else:
		print(last_line)
	ExactBody.record("LOG", Time.get_ticks_usec() - t0)
