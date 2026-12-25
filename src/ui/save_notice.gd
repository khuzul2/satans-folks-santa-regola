class_name SaveNotice
extends CanvasLayer
## Shown when the saved valley cannot be read: nothing is begun over it without the player's word. The game stands still.

signal accepted

const LAYER_NOTICE: int = 125

var begin_button: Button
var quit_button: Button


func _ready() -> void:
	layer = LAYER_NOTICE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root: Control = Control.new()
	UiTheme.fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 18)
	panel.add_child(box)
	var label: Label = Label.new()
	label.text = tr(&"UI_SAVE_UNREADABLE")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	begin_button = _button(box, &"UI_SAVE_BEGIN", _on_begin)
	quit_button = _button(box, &"UI_QUIT", func() -> void: get_tree().quit())
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	begin_button.grab_focus()


func _button(parent: Control, key: StringName, action: Callable) -> Button:
	var b: Button = Button.new()
	b.text = tr(key)
	b.custom_minimum_size = Vector2(420.0, 0.0)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _on_begin() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	accepted.emit()
	queue_free()
