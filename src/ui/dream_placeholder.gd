class_name DreamPlaceholder
extends CanvasLayer
## Stand-in for the Dream until scenes/world/poi/dream.tscn exists (M1-12): a black screen and three
## short lines, one per press of interact. Emits `finished` after the last.

signal finished

const LAYER_DREAM: int = 110     # above the fade overlay (100), below the pause menu (120)
const LINE_KEYS: Array[StringName] = [&"DREAM_PLACEHOLDER_1", &"DREAM_PLACEHOLDER_2", &"DREAM_PLACEHOLDER_3"]
const HINT_KEY: StringName = &"UI_CONTINUE_HINT"
const LINE_FADE_S: float = 0.6

var index: int = -1
var label: Label
var hint: Label
var _tween: Tween = null
var _done: bool = false


func _ready() -> void:
	layer = LAYER_DREAM
	process_mode = Node.PROCESS_MODE_ALWAYS
	var back: ColorRect = ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var ui: Control = Control.new()
	UiTheme.fill(ui)
	add_child(ui)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 360.0
	label.offset_right = -360.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", 44)
	label.modulate.a = 0.0
	ui.add_child(label)
	hint = Label.new()
	hint.text = "[%s]  %s" % [InteractPrompt.key_name(), tr(HINT_KEY)]
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -120.0
	hint.offset_bottom = -70.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate.a = 0.55
	ui.add_child(hint)
	advance()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.INTERACT) and not get_tree().paused:
		get_viewport().set_input_as_handled()
		advance()


## Shows the next line; after the last one, finishes.
func advance() -> void:
	if _done:
		return
	index += 1
	if index >= LINE_KEYS.size():
		_done = true
		finished.emit()
		return
	label.text = tr(LINE_KEYS[index])
	if _tween != null:
		_tween.kill()
	label.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(label, "modulate:a", 1.0, LINE_FADE_S)


func line_count() -> int:
	return LINE_KEYS.size()
