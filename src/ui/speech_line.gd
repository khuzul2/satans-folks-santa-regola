class_name SpeechLine
extends Control
## A few words somebody says outside a talk (Bus.line_said), as a subtitle low on the screen with the speaker's name. One
## after the other. Small talk never piles up: one word or greeting waits at most, and a new one takes the place of the
## one that is showing. Who has had enough answers a press the same way. Last words cut in at once and are never dropped.
## Fallout is off with the subtitles setting, like the night's lines; small talk, rumours, `shut` words and last words always show.
## The three subtitles of a sentence that comes through a mouth (VOICE_) show whatever the setting, each for its own time,
## and nothing but last words cuts in between them.
## What is said in the Regola (REG_) shows whatever the setting, stands as long as it takes to read, and takes the place of
## what is showing.

const FONT_PX: float = 30.0                  # design px at 1080p
const FROM_BOTTOM_PER_HEIGHT: float = 0.14
const OUTLINE: int = 6

var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var voice_tuning: VoiceTuning = load(VoiceTuning.PATH) as VoiceTuning
var label: Label
var waiting: Array[Said] = []
var left_s: float = 0.0
var showing: Said = null


## One line, shown or waiting.
class Said:
	var npc_id: StringName
	var words: String
	var small: bool = false                # answers at once, and gives way to the next of its kind
	var last: bool = false                 # last words
	var seconds: float = 0.0               # how long it stands; 0 = the usual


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
	var last: bool = DialogueRules.is_last_words(text_key)
	var small: bool = SmallTalkRules.is_small_talk(text_key) or DialogueRules.is_shut_words(text_key) \
			or RumourRules.is_rumour(text_key)
	var voice: bool = VoiceRules.is_voice(text_key)
	var assembly: bool = RegolaRules.is_regola(text_key)
	var rite: bool = String(text_key).begins_with("RITE_SAY_")        # what the rite itself tells: it has no other form
	if not Settings.subtitles and not small and not last and not voice and not assembly and not rite:     # these have no other form: there is no voice
		return
	var words: String = tr(text_key)
	if Content.has_def(npc_id):
		words = "%s:  %s" % [tr(Content.actor(npc_id).name_key), words]
	var said: Said = Said.new()
	said.npc_id = npc_id
	said.words = words
	said.small = small
	said.last = last
	said.seconds = maxf(tuning.line_s, TalkVoice.seconds_of(npc_id, text_key))
	if assembly:
		said.seconds = Regola.seconds_for(npc_id, text_key)
		waiting = waiting.filter(func(w: Said) -> bool: return w.last)
		waiting.append(said)
		if showing == null or not showing.last:
			left_s = 0.0
		return
	if voice:
		# The next part comes to take this one's place: it stands a little longer, so that nothing waiting slips in between.
		said.seconds = SatanVoice.part_seconds(npc_id, text_key, voice_tuning)
		if not String(text_key).ends_with(VoiceRules.AFTER):
			said.seconds += voice_tuning.hold_s
		waiting.insert(_last_waiting(), said)
		if showing == null or not showing.last:
			left_s = 0.0
		return
	if last:
		var at: int = _last_waiting()
		waiting.insert(at, said)
		if showing == null or not showing.last:
			left_s = 0.0
		return
	if not said.small:
		waiting.append(said)
		return
	for i: int in range(waiting.size() - 1, -1, -1):
		if waiting[i].small:
			waiting.remove_at(i)
	if showing != null and showing.small:          # who is asked answers at once, not after the last one's five seconds
		waiting.insert(_last_waiting(), said)
		left_s = 0.0
	else:
		waiting.append(said)


## How many last words stand at the head of the queue.
func _last_waiting() -> int:
	var n: int = 0
	while n < waiting.size() and waiting[n].last:
		n += 1
	return n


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
	left_s = showing.seconds if showing.seconds > 0.0 else tuning.line_s
