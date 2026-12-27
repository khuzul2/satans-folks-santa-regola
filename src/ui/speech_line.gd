class_name SpeechLine
extends Control
## A few words somebody says outside a talk (Bus.line_said), as a subtitle low on the screen with the speaker's name. One
## after the other. Off with the subtitles setting, like the night's lines.

const FONT_PX: float = 30.0                  # design px at 1080p
const FROM_BOTTOM_PER_HEIGHT: float = 0.14
const OUTLINE: int = 6

var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var label: Label
var waiting: Array[String] = []
var left_s: float = 0.0


func _ready() -> void:
	UiTheme.fill(self)
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override(&"font_color", WoodcutDraw.BONE)
	label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override(&"outline_size", OUTLINE)
	label.visible = false
	add_child(label)
	Bus.line_said.connect(_on_line)


func _exit_tree() -> void:
	if Bus.line_said.is_connected(_on_line):
		Bus.line_said.disconnect(_on_line)


func _on_line(npc_id: StringName, text_key: StringName) -> void:
	if not Settings.subtitles:
		return
	var words: String = tr(text_key)
	if Content.has_def(npc_id):
		words = "%s:  %s" % [tr(Content.actor(npc_id).name_key), words]
	waiting.append(words)


func _process(delta: float) -> void:
	left_s -= delta
	if left_s > 0.0:
		return
	if waiting.is_empty():
		label.visible = false
		return
	var h: float = size.y
	label.text = waiting.pop_front()
	label.add_theme_font_size_override(&"font_size", roundi(FONT_PX * UiTheme.pixel_scale(h)))
	label.position = Vector2(size.x * 0.15, h * (1.0 - FROM_BOTTOM_PER_HEIGHT))
	label.size = Vector2(size.x * 0.7, 0.0)
	label.visible = true
	left_s = tuning.line_s
