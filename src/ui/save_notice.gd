class_name SaveNotice
extends CanvasLayer
## What saving has to tell. UNREADABLE and NEWER: the saved valley cannot be loaded, the game stands still until the player
## answers, and nothing is begun over it without their word. WRITE_FAILED: a quiet line that goes by itself.

signal accepted

enum Kind { UNREADABLE, NEWER, WRITE_FAILED }

const LAYER_NOTICE: int = 125
const QUIET_S: float = 9.0
const QUIET_FADE_S: float = 1.5
const QUIET_MARGIN_PX: float = 60.0

var kind: Kind = Kind.UNREADABLE              # set before the notice enters the tree
var label: Label

var begin_button: Button
var quit_button: Button


func _ready() -> void:
	layer = LAYER_NOTICE
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root: Control = Control.new()
	UiTheme.fill(root)
	if kind == Kind.WRITE_FAILED:
		_quiet(root)
		return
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
	label = Label.new()
	label.text = tr(&"UI_SAVE_UNREADABLE" if kind == Kind.UNREADABLE else &"UI_SAVE_NEWER")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	begin_button = _button(box, &"UI_SAVE_BEGIN" if kind == Kind.UNREADABLE else &"UI_SAVE_UNSAVED", _on_begin)
	quit_button = _button(box, &"UI_QUIT", func() -> void: get_tree().quit())
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	begin_button.grab_focus()


func _quiet(root: Control) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	label = Label.new()
	label.text = tr(&"UI_SAVE_FAILED")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = QUIET_MARGIN_PX
	root.add_child(label)
	var fade: Tween = create_tween()
	fade.tween_interval(QUIET_S)
	fade.tween_property(root, ^"modulate:a", 0.0, QUIET_FADE_S)
	fade.tween_callback(queue_free)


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
