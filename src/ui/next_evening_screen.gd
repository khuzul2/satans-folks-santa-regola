class_name NextEveningScreen
extends CanvasLayer
## What stands on the black picture after a run has ended: one line and two buttons. It answers once.

signal next_chosen
signal quit_chosen

const LAYER_END: int = 115       # above the fade (100) and the Dream (110), below the pause menu and the save notice

var label: Label
var next_button: Button
var quit_button: Button


func _ready() -> void:
	layer = LAYER_END
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root: Control = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 18)
	center.add_child(box)
	label = Label.new()
	label.text = tr(&"UI_NEXT_EVENING_LINE")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	# M3-14: the Fate Roll's die goes here, between the line and the buttons.
	next_button = _button(box, &"UI_NEXT_EVENING", next_chosen)
	quit_button = _button(box, &"UI_QUIT", quit_chosen)
	_wrap(next_button, quit_button)
	_wrap(quit_button, next_button)
	if not BackgroundMode.active():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	next_button.grab_focus()


## Godot's `ui_accept` has no pad button of its own (keys only); up and down do.
func _input(event: InputEvent) -> void:
	var pad: InputEventJoypadButton = event as InputEventJoypadButton
	if pad == null or not pad.pressed or pad.button_index != JOY_BUTTON_A:
		return
	var at: Button = get_viewport().gui_get_focus_owner() as Button
	if at != null and (at == next_button or at == quit_button) and not at.disabled:
		get_viewport().set_input_as_handled()
		at.pressed.emit()


## Up, down and tab go from one button to the other.
func _wrap(here: Button, other: Button) -> void:
	var path: NodePath = here.get_path_to(other)
	here.focus_neighbor_top = path
	here.focus_neighbor_bottom = path
	here.focus_previous = path
	here.focus_next = path


func _button(parent: Control, key: StringName, answer: Signal) -> Button:
	var b: Button = Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(420.0, 0.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void:
		if next_button.disabled:
			return
		next_button.disabled = true
		quit_button.disabled = true
		answer.emit())
	parent.add_child(b)
	return b
