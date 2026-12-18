class_name InteractPrompt
extends Control
## The interact prompt (game-design.md 14): small text near the bottom centre, only while something
## is in reach. Listens to Bus.focus_changed; the text is tr(prompt_key) with the interact key before it.

const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8

var label: Label
var _tween: Tween = null


func _ready() -> void:
	UiTheme.fill(self)
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	label.offset_top = -190.0
	label.offset_bottom = -130.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.modulate.a = 0.0
	add_child(label)
	Bus.focus_changed.connect(_on_focus_changed)


func _exit_tree() -> void:
	if Bus.focus_changed.is_connected(_on_focus_changed):
		Bus.focus_changed.disconnect(_on_focus_changed)


func is_showing() -> bool:
	return label.modulate.a > 0.01 and not label.text.is_empty()


func _on_focus_changed(prompt_key: StringName) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	if prompt_key == &"":
		_tween.tween_property(label, "modulate:a", 0.0, FADE_OUT_S)
		return
	label.text = "[%s]  %s" % [key_name(), tr(prompt_key)]
	_tween.tween_property(label, "modulate:a", 1.0, FADE_IN_S)


## The keyboard key bound to interact, as the player would read it on the keycap.
static func key_name() -> String:
	for ev: InputEvent in InputMap.action_get_events(InputActions.INTERACT):
		var k: InputEventKey = ev as InputEventKey
		if k != null:
			var code: Key = k.physical_keycode
			if DisplayServer.get_name() != "headless":
				code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
			return OS.get_keycode_string(code)
	return "E"
