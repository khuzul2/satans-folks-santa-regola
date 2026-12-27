class_name SpeechLine
extends Control
## A few words somebody says outside a talk (Bus.line_said), as a subtitle low on the screen with the speaker's name. One
## after the other. Small talk never piles up: one word or greeting waits at most, and a new one takes the place of the
## one that is showing. Fallout is off with the subtitles setting, like the night's lines; small talk always shows.

const FONT_PX: float = 30.0                  # design px at 1080p
const FROM_BOTTOM_PER_HEIGHT: float = 0.14
const OUTLINE: int = 6

var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var label: Label
var waiting: Array[Said] = []
var left_s: float = 0.0
var showing: Said = null


## One line, shown or waiting.
class Said:
	var npc_id: StringName
	var words: String
	var small: bool = false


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
	var small: bool = SmallTalkRules.is_small_talk(text_key)
	if not Settings.subtitles and not small:       # small talk has no other form: with no voice, a press would go unanswered
		return
	var words: String = tr(text_key)
	if Content.has_def(npc_id):
		words = "%s:  %s" % [tr(Content.actor(npc_id).name_key), words]
	var said: Said = Said.new()
	said.npc_id = npc_id
	said.words = words
	said.small = small
	if not said.small:
		waiting.append(said)
		return
	for i: int in range(waiting.size() - 1, -1, -1):
		if waiting[i].small:
			waiting.remove_at(i)
	if showing != null and showing.small:          # who is asked answers at once, not after the last one's five seconds
		waiting.push_front(said)
		left_s = 0.0
	else:
		waiting.append(said)


func _process(delta: float) -> void:
	left_s -= delta
	if left_s > 0.0:
		return
	if waiting.is_empty():
		label.visible = false
		showing = null
		return
	var h: float = size.y
	showing = waiting.pop_front()
	label.text = showing.words
	label.add_theme_font_size_override(&"font_size", roundi(FONT_PX * UiTheme.pixel_scale(h)))
	label.position = Vector2(size.x * 0.15, h * (1.0 - FROM_BOTTOM_PER_HEIGHT))
	label.size = Vector2(size.x * 0.7, 0.0)
	label.visible = true
	left_s = tuning.line_s
