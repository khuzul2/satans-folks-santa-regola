extends Node
class_name BackgroundMode
## Background mode for automated windowed runs (captures, the playtest bot): `--sr-background` in the
## user args, added by `tools/gd.py capture` (default) and `gd.py play --background`. Rendering needs a
## real window, so the window stays, but it is moved off-screen, never takes focus and never captures
## the mouse: the person at the computer is not disturbed and their mouse cannot turn the bot's view.

const ARG: String = "--sr-background"
const OFFSCREEN: Vector2i = Vector2i(-20000, -20000)

static var _active: int = -1


static func active() -> bool:
	if _active < 0:
		_active = 1 if ARG in OS.get_cmdline_user_args() else 0
	return _active == 1


func _ready() -> void:
	if not active():
		return
	var window: Window = get_window()
	window.unfocusable = true
	window.position = OFFSCREEN
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
