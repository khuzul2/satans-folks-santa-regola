class_name DebugConsole
extends CanvasLayer
## Debug console (architecture.md 12.4): F1 (action `debug_console`) opens a line edit and a log.
## Debug builds only; in a release build the node frees itself. Commands live in DebugCommands.

const MAX_HISTORY: int = 50

var commands: DebugCommands

var _history: Array[String] = []
var _hist_idx: int = 0
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

@onready var _panel: Control = $Panel
@onready var _log: RichTextLabel = $Panel/Box/Log
@onready var _line: LineEdit = $Panel/Box/Line


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 100
	if commands == null:
		commands = DebugCommands.new(get_tree())
	_panel.visible = false
	_line.text_submitted.connect(_on_submit)
	print_line("Debug console. Type help.")


func is_open() -> bool:
	return _panel.visible


func print_line(text: String) -> void:
	_log.append_text(text + "\n")


func set_open(open: bool) -> void:
	if open == _panel.visible:
		return
	_panel.visible = open
	if open:
		_prev_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_line.grab_focus()
	else:
		_line.release_focus()
		Input.mouse_mode = _prev_mouse_mode


func submit(text: String) -> void:
	_on_submit(text)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.DEBUG_CONSOLE):
		set_open(not _panel.visible)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not _panel.visible:
		return
	if event is InputEventKey:
		var k: InputEventKey = event
		if k.pressed and (k.keycode == KEY_UP or k.keycode == KEY_DOWN) and not _history.is_empty():
			_hist_idx = clampi(_hist_idx + (-1 if k.keycode == KEY_UP else 1), 0, _history.size())
			_line.text = "" if _hist_idx >= _history.size() else _history[_hist_idx]
			_line.caret_column = _line.text.length()
			get_viewport().set_input_as_handled()


func _on_submit(text: String) -> void:
	var cmd: String = text.strip_edges()
	_line.clear()
	if cmd.is_empty():
		return
	_history.append(cmd)
	if _history.size() > MAX_HISTORY:
		_history.pop_front()
	_hist_idx = _history.size()
	print_line("> " + cmd)
	for l: String in commands.run_line(cmd):
		print_line(l)
	if is_inside_tree():
		_line.grab_focus()
