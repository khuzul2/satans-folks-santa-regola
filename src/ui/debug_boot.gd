class_name DebugBoot
extends Node
## Add this node to any scene to get the debug tools (architecture.md 12.4, 14) in debug builds:
## the F1 console, the PerfProbe, and the `--cmd="a; b"` command-line hook (user args after `--`).
## Commands run once, one frame after the scene is ready; their output goes to the Log as
## `[DEBUG] cmd ...` lines, followed by a `[DEBUG] state ...` line and `[DEBUG] cmd_done errors=N`.

const CONSOLE_SCENE: String = "res://scenes/ui/debug_console.tscn"

var commands: DebugCommands


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	commands = DebugCommands.new(get_tree())
	var console: DebugConsole = (load(CONSOLE_SCENE) as PackedScene).instantiate() as DebugConsole
	console.commands = commands
	add_child(console)
	add_child(PerfProbe.new())
	var line: String = cmd_from_args(OS.get_cmdline_user_args())
	if not line.is_empty():
		_run_cmd.call_deferred(line)


## The value of `--cmd=...` in a user-arg list, or "".
static func cmd_from_args(args: PackedStringArray) -> String:
	for a: String in args:
		if a.begins_with("--cmd="):
			return a.substr(6).strip_edges().trim_prefix("\"").trim_suffix("\"")
	return ""


func _run_cmd(line: String) -> void:
	await get_tree().process_frame     # let the main scene finish its own _ready first
	for out: String in commands.run_line(line):
		Log.info(&"DEBUG", &"cmd", {"out": out})
	for out: String in commands.state_lines():
		Log.info(&"DEBUG", &"state", {"line": out})
	Log.info(&"DEBUG", &"cmd_done", {"errors": commands.errors})
	if commands.quit_requested:
		get_tree().quit()
