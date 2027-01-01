class_name KeyNames
extends RefCounted
## What the player reads on the key bound to an action: keycap or mouse button, or the pad's button while a pad is in the hand.

const PAD_BUTTONS: Dictionary[int, String] = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
}
const PAD_AXES: Dictionary[int, String] = {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}


static func of(action: StringName, pad: bool = false) -> String:
	if pad and InputMap.has_action(action):
		for ev: InputEvent in InputMap.action_get_events(action):
			var button: InputEventJoypadButton = ev as InputEventJoypadButton
			if button != null and PAD_BUTTONS.has(button.button_index):
				return PAD_BUTTONS[button.button_index]
			var axis: InputEventJoypadMotion = ev as InputEventJoypadMotion
			if axis != null and PAD_AXES.has(axis.axis):
				return PAD_AXES[axis.axis]
	return ControlsCard.key_text(action)
