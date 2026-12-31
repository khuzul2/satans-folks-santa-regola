class_name PlayerInput
extends Node
## The only place that reads `Input` (architecture.md 6.3). Turns devices into a PlayerCommand per
## physics frame and keeps the 150 ms press buffer. Tests skip `poll()` and call `ingest()` directly.

const ACTIONS: Array[StringName] = [
	InputActions.ATTACK, InputActions.BLOCK, InputActions.SHOVE, InputActions.DODGE,
	InputActions.JUMP_MANTLE, InputActions.SPRINT, InputActions.CROUCH, InputActions.INTERACT,
	InputActions.CEDE, InputActions.BANDAGE, InputActions.DROP_LIGHT, InputActions.TOGGLE_LIGHT,
	InputActions.QUICK_NEXT, InputActions.QUICK_PREV,
	InputActions.QUICK_1, InputActions.QUICK_2, InputActions.QUICK_3, InputActions.QUICK_4,
	OffHand.ACTION_CYCLE, PlayerExecution.ACTION,
	InputActions.JOURNAL, InputActions.MAP, InputActions.JOURNAL_NEXT, InputActions.JOURNAL_PREV,
]

const SLOT_ACTIONS: Array[StringName] = [InputActions.QUICK_1, InputActions.QUICK_2, InputActions.QUICK_3, InputActions.QUICK_4]

var buffer: InputBuffer = InputBuffer.new()
var tuning: PlayerTuning
var _mouse_motion: Vector2 = Vector2.ZERO
var _key_slot: int = 0                    # number keys 5-9 (the actions cover 1-4)
var _nav: int = 0                         # pad d-pad up or down since the last poll
var _dpad: bool = false                   # any d-pad press since the last poll


func setup(t: PlayerTuning) -> void:
	tuning = t
	if not InputMap.has_action(OffHand.ACTION_CYCLE):      # M2-10: cycles lantern, torch, ward and shield; the director may bind it in project.godot
		InputMap.add_action(OffHand.ACTION_CYCLE)
		var key: InputEventKey = InputEventKey.new()
		key.physical_keycode = KEY_X
		InputMap.action_add_event(OffHand.ACTION_CYCLE, key)
	if not InputMap.has_action(PlayerExecution.ACTION):    # M2-K: the execution during Ire; also bound in project.godot
		InputMap.add_action(PlayerExecution.ACTION)
		var exe: InputEventKey = InputEventKey.new()
		exe.physical_keycode = KEY_R
		InputMap.action_add_event(PlayerExecution.ACTION, exe)
	buffer.window_s = t.input_buffer_s
	buffer.set_window(PlayerExecution.ACTION, t.execute_buffer_s)


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode >= KEY_5 and key.physical_keycode <= KEY_9:
		_key_slot = key.physical_keycode - KEY_0
	var pad_button: InputEventJoypadButton = event as InputEventJoypadButton
	if pad_button != null and pad_button.pressed and pad_button.button_index >= JOY_BUTTON_DPAD_UP \
			and pad_button.button_index <= JOY_BUTTON_DPAD_RIGHT:
		_dpad = true
		if pad_button.button_index == JOY_BUTTON_DPAD_UP:
			_nav = -1
		elif pad_button.button_index == JOY_BUTTON_DPAD_DOWN:
			_nav = 1
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not BackgroundMode.active():
		_mouse_motion += motion.relative


func capture_mouse(captured: bool) -> void:
	if BackgroundMode.active():
		return  # bot runs never take the person's mouse
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


## Reads devices. Called once per physics frame by the player unless a test feeds commands.
func poll(delta: float) -> PlayerCommand:
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.move = Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.MOVE_BACK, InputActions.MOVE_FORWARD)
	var sign_y: float = -1.0 if Settings.invert_y else 1.0
	var mouse: Vector2 = _mouse_motion * tuning.mouse_radians_per_pixel * Settings.mouse_sensitivity
	_mouse_motion = Vector2.ZERO
	var pad: Vector2 = Input.get_vector(InputActions.LOOK_LEFT, InputActions.LOOK_RIGHT, InputActions.LOOK_DOWN, InputActions.LOOK_UP)
	pad = pad * tuning.pad_look_rad_per_s * Settings.mouse_sensitivity * delta
	cmd.look = Vector2(-(mouse.x + pad.x), sign_y * (-mouse.y + pad.y))
	for a: StringName in ACTIONS:
		if Input.is_action_just_pressed(a):
			cmd.pressed[a] = true
		if Input.is_action_pressed(a):
			cmd.held[a] = true
		if Input.is_action_just_released(a):
			cmd.released[a] = true
	cmd.slot = _key_slot
	_key_slot = 0
	cmd.nav = _nav
	cmd.from_pad = _dpad
	_nav = 0
	_dpad = false
	for i: int in range(SLOT_ACTIONS.size()):
		if cmd.is_pressed(SLOT_ACTIONS[i]):
			cmd.slot = i + 1
	if cmd.is_pressed(InputActions.QUICK_NEXT):
		cmd.cycle = 1
	elif cmd.is_pressed(InputActions.QUICK_PREV):
		cmd.cycle = -1
	return cmd


## Puts a command (real or fed) into the buffer. Returns it for chaining.
func ingest(cmd: PlayerCommand, delta: float) -> PlayerCommand:
	buffer.ingest(cmd, delta)
	return cmd
