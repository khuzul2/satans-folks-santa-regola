extends SceneTree
## Writes the input map of architecture.md §5.5 into project.godot.
## Run: Godot --headless --path . --script res://tools/setup/write_input_map.gd

func _key(code: Key) -> InputEventKey:
	var e: InputEventKey = InputEventKey.new()
	e.device = -1
	e.physical_keycode = code
	return e

func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.device = -1
	e.button_index = button
	return e

func _joy(button: JoyButton) -> InputEventJoypadButton:
	var e: InputEventJoypadButton = InputEventJoypadButton.new()
	e.device = -1
	e.button_index = button
	return e

func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.device = -1
	e.axis = axis
	e.axis_value = value
	return e

func _add(action: String, events: Array[InputEvent], deadzone: float = 0.2) -> void:
	ProjectSettings.set_setting("input/" + action, {"deadzone": deadzone, "events": events})

func _init() -> void:
	_add("move_forward", [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add("move_back", [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add("move_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add("move_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add("look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add("look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add("look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add("look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add("attack", [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add("block", [_mouse(MOUSE_BUTTON_RIGHT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_add("shove", [_key(KEY_F), _joy(JOY_BUTTON_RIGHT_STICK)])
	_add("dodge", [_key(KEY_ALT), _joy(JOY_BUTTON_B)])
	_add("jump_mantle", [_key(KEY_SPACE), _joy(JOY_BUTTON_A)])
	_add("sprint", [_key(KEY_SHIFT), _joy(JOY_BUTTON_LEFT_STICK)])
	_add("crouch", [_key(KEY_CTRL), _joy(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("interact", [_key(KEY_E), _joy(JOY_BUTTON_X)])
	_add("cede", [_key(KEY_Q), _joy(JOY_BUTTON_Y)])
	_add("bandage", [_key(KEY_H)])
	_add("drop_light", [_key(KEY_G)])
	_add("toggle_light", [_key(KEY_L), _joy(JOY_BUTTON_LEFT_SHOULDER)])
	_add("quick_next", [_mouse(MOUSE_BUTTON_WHEEL_DOWN)])
	_add("quick_prev", [_mouse(MOUSE_BUTTON_WHEEL_UP)])
	_add("quick_1", [_key(KEY_1), _joy(JOY_BUTTON_DPAD_UP)])
	_add("quick_2", [_key(KEY_2), _joy(JOY_BUTTON_DPAD_RIGHT)])
	_add("quick_3", [_key(KEY_3), _joy(JOY_BUTTON_DPAD_DOWN)])
	_add("quick_4", [_key(KEY_4), _joy(JOY_BUTTON_DPAD_LEFT)])
	_add("journal", [_key(KEY_J), _joy(JOY_BUTTON_BACK)])
	_add("map", [_key(KEY_M)])
	_add("journal_next", [_mouse(MOUSE_BUTTON_WHEEL_DOWN), _key(KEY_RIGHT), _key(KEY_E), _joy(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("journal_prev", [_mouse(MOUSE_BUTTON_WHEEL_UP), _key(KEY_LEFT), _key(KEY_Q), _joy(JOY_BUTTON_LEFT_SHOULDER)])
	_add("pause", [_key(KEY_ESCAPE), _joy(JOY_BUTTON_START)])
	_add("debug_console", [_key(KEY_F1)])
	var err: Error = ProjectSettings.save()
	print("[SETUP] input map saved err=", err)
	quit(0 if err == OK else 1)
