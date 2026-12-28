class_name TalkVoice
extends Node
## Speaks the conversations aloud (studio/talk/reference.md, "Voices"): the answer the player gave, then the person's line from
## where their head is, then what Satan says over it. The next line cuts short what is still being said, so a talk waits for no
## voice. A recording is found by who speaks and by the words themselves (tools/audio/make_talk_voices.py): a line with no
## recording is silent, and one whose words have changed is never spoken with the old ones.

const DIR: String = "res://assets/audio/talk"
const SATAN: StringName = &"satan"
const PLAYER: Array[StringName] = [&"player_man", &"player_woman"]     # by Settings.player_voice
const BUS: StringName = &"Voice"
const NAME_LENGTH: int = 12
const PAUSE_S: float = 0.25                   # between two voices
const UNIT_SIZE: float = 4.0                  # m: at full level within a talk's reach
const MAX_DISTANCE: float = 25.0
const HEAD_M: float = 1.6
## Closed for one of these, the talk still lets the player finish the words they left with.
const PARTINGS: Array[StringName] = [&"end", &"left", &"enough"]


class Said:
	var voice: StringName
	var stream: AudioStream

	func _init(v: StringName, s: AudioStream) -> void:
		voice = v
		stream = s


static var _current: TalkVoice = null

var speaking: Said = null                     # what is being said now

var _queue: Array[Said] = []
var _answer: Said = null                      # given, and not yet said
var _last_key: StringName = &""               # the person's line on screen: shown again (a counter after a sale), it is not said again
var _talk: Talk = null
var _service: TalkService = null
var _body: Node3D = null                      # who speaks outside a talk
var _pause_s: float = 0.0
var _flat: AudioStreamPlayer
var _placed: AudioStreamPlayer3D


static func current() -> TalkVoice:
	return _current if is_instance_valid(_current) else null


## Where the recording of these words lies, whether it is there or not.
static func path_of(voice: StringName, words: String) -> String:
	return "%s/%s/%s.ogg" % [DIR, voice, words.md5_text().left(NAME_LENGTH)]


static func player_voice() -> StringName:
	return PLAYER[clampi(Settings.player_voice, 0, PLAYER.size() - 1)]


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


func _ready() -> void:
	_flat = AudioStreamPlayer.new()
	_flat.bus = BUS
	add_child(_flat)
	_placed = AudioStreamPlayer3D.new()
	_placed.bus = BUS
	_placed.unit_size = UNIT_SIZE
	_placed.max_distance = MAX_DISTANCE
	_placed.max_db = 0.0
	add_child(_placed)
	Bus.line_said.connect(_on_line_said)


func watch(service: TalkService) -> void:
	_service = service
	service.opened.connect(_on_opened)


func hush() -> void:
	_queue.clear()
	speaking = null
	_pause_s = 0.0
	_flat.stop()
	_placed.stop()


func _process(delta: float) -> void:
	if speaking != null:
		if _placed.playing:
			_placed.global_position = _mouth()
			return
		if _flat.playing:
			return
		speaking = null
		_pause_s = PAUSE_S
	if _queue.is_empty():
		return
	_pause_s -= delta
	if _pause_s <= 0.0:
		var next: Said = _queue[0]
		_queue.remove_at(0)
		_say(next)


func _on_opened(talk: Talk) -> void:
	hush()
	_talk = talk
	_answer = null
	_last_key = &""
	_body = null
	talk.answered.connect(_on_answered)
	talk.line_shown.connect(_on_line)
	talk.closed.connect(_on_closed, CONNECT_ONE_SHOT)


func _on_answered(key: StringName) -> void:
	_answer = _recorded(player_voice(), key)


func _on_line(line: TalkLine) -> void:
	if line.text_key == _last_key and _answer == null:
		return
	_last_key = line.text_key
	hush()
	_add(_answer)
	_answer = null
	_add(_recorded(line.npc_id, line.text_key))
	if line.whisper_key != &"":
		_add(_recorded(SATAN, line.whisper_key))


func _on_closed(reason: StringName) -> void:
	hush()
	if PARTINGS.has(reason):
		_add(_answer)
	_answer = null
	_talk = null


## A few words outside a talk (somebody who has had enough of the player).
func _on_line_said(npc_id: StringName, key: StringName) -> void:
	if _talk != null:
		return
	var said: Said = _recorded(npc_id, key)
	var director: VillageDirector = VillageDirector.current()
	if said == null or director == null or director.body_of(npc_id) == null:
		return
	hush()
	_body = director.body_of(npc_id)
	_add(said)


func _recorded(voice: StringName, key: StringName) -> Said:
	var path: String = path_of(voice, tr(key))
	if not ResourceLoader.exists(path):
		return null
	return Said.new(voice, load(path) as AudioStream)


func _add(said: Said) -> void:
	if said != null:
		_queue.append(said)


func _say(said: Said) -> void:
	speaking = said
	if said.voice == SATAN or PLAYER.has(said.voice):
		_flat.stream = said.stream
		_flat.play()
	else:
		_placed.global_position = _mouth()
		_placed.stream = said.stream
		_placed.play()


func _mouth() -> Vector3:
	if _talk != null and _service != null:
		var face: Vector3 = _service.speaker_face()
		if face.is_finite():
			return face
	if is_instance_valid(_body) and _body.is_inside_tree():
		return _body.global_position + Vector3.UP * HEAD_M
	return _placed.global_position
