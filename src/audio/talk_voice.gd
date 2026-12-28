class_name TalkVoice
extends Node
## Speaks aloud what is said (studio/talk/reference.md, "Voices"). In a talk: the answer the player gave, then the person's line
## from where their head is, then what Satan says over it; the next line cuts short what is still being said, so a talk waits for
## no voice. Outside a talk: Bus.line_said, from the head of who says it. Who has no name has one of the voices of their kind. A recording is found by who speaks and by the words themselves (tools/audio/make_talk_voices.py): a line with no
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
const SQUARE_UNIT_SIZE: float = 10.0          # who speaks up in the Regola is heard across the square
const SQUARE_MAX_DISTANCE: float = 50.0
const NAMED: String = "npc_"
const BODIES: StringName = &"combat_actor"
## How many voices each kind has (as in tools/audio/make_talk_voices.py). Children have one for boys and one for girls of each age.
const KINDS: Dictionary[StringName, int] = {&"folk_m": 3, &"folk_f": 3, &"old_m": 1, &"old_f": 2, &"watch": 3}
## Closed for one of these, the talk still lets the player finish the words they left with.
const PARTINGS: Array[StringName] = [&"end", &"left", &"enough"]


class Said:
	var voice: StringName
	var stream: AudioStream
	var who: StringName = &""                 # the person whose mouth moves; nobody's for the player and Satan
	var body: Node3D = null                   # who says it, outside a talk
	var dying: bool = false                   # last words: said by the dead
	var square: bool = false                  # to everybody in the square

	func _init(v: StringName, s: AudioStream) -> void:
		voice = v
		stream = s


static var _current: TalkVoice = null
static var _dealt: Dictionary[StringName, StringName] = {}     # villager -> their voice, the same in every valley

var speaking: Said = null                     # what is being said now

var _queue: Array[Said] = []
var _answer: Said = null                      # given, and not yet said
var _last_key: StringName = &""               # the person's line on screen: shown again (a counter after a sale), it is not said again
var _talk: Talk = null
var _service: TalkService = null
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


## Whose voice this person speaks with: their own if they have a name, else one of their kind, or &"" (an infant).
static func voice_of(npc_id: StringName) -> StringName:
	if String(npc_id).begins_with(NAMED):
		return npc_id
	if _dealt.is_empty():
		_deal()
	return _dealt.get(StringName(String(npc_id).get_slice("#", 0)), &"")


## How long it takes this person to say it, in seconds; 0 where nothing is recorded.
static func seconds_of(npc_id: StringName, key: StringName) -> float:
	var said: Said = _recorded(voice_of(npc_id), key)
	return said.stream.get_length() if said != null else 0.0


## The voices of a kind go round among its people in the order of their ids, so that neighbours seldom share one.
static func _deal() -> void:
	var looks: VillageLooks = VillageLooks.load_default()
	var ids: Array[String] = []
	ids.assign(looks.people.keys())
	ids.sort()
	var next: Dictionary[StringName, int] = {}
	for id: String in ids:
		if id.begins_with(NAMED) or not Content.has_def(StringName(id)):
			continue
		var row: Dictionary = looks.people[id]
		var kind: StringName = _kind_of(SmallTalkRules.classes_of(Content.actor(StringName(id)),
				StringName(str(row.get("stage", ""))), StringName(str(row.get("sex", "")))))
		if kind == &"":
			continue
		var n: int = next.get(kind, 0)
		next[kind] = n + 1
		_dealt[StringName(id)] = StringName("%s_%d" % [kind, n % KINDS[kind] + 1])
	for id: String in looks.child_sex:
		if not Content.has_def(StringName(id)):
			continue
		for age: StringName in SmallTalkRules.classes_of(Content.actor(StringName(id)), &"", &""):       # an infant has no class
			if SmallTalkRules.CHILD_CLASSES.has(age):
				_dealt[StringName(id)] = StringName("%s_%s_1" % [age, looks.child_sex[id]])


static func _kind_of(classes: Array[StringName]) -> StringName:
	if classes.has(SmallTalkRules.WATCH):
		return &"watch"
	if not classes.has(SmallTalkRules.FOLK):
		return &""
	var old: bool = classes.has(SmallTalkRules.OLD)
	if classes.has(SmallTalkRules.WOMAN):
		return &"old_f" if old else &"folk_f"
	return &"old_m" if old else &"folk_m"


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


## Whose mouth moves now: null in a silence, and while the player or Satan speaks.
func speaker() -> Node3D:
	if speaking == null or speaking.who == &"" or not _placed.playing:
		return null
	if speaking.body != null:
		return speaking.body if is_instance_valid(speaking.body) else null
	return _body_of(speaking.who)


## How far into the recording the ear is, in seconds.
func heard_s() -> float:
	if _placed.playing:
		return _placed.get_playback_position() + AudioServer.get_time_since_last_mix()
	return _flat.get_playback_position() + AudioServer.get_time_since_last_mix() if _flat.playing else 0.0


func _process(delta: float) -> void:
	if speaking != null:
		if _cut_down(speaking):
			hush()
			return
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
	var said: Said = _recorded(voice_of(line.npc_id), line.text_key)
	if said != null:
		said.who = line.npc_id
	_add(said)
	if line.whisper_key != &"":
		_add(_recorded(SATAN, line.whisper_key))


func _on_closed(reason: StringName) -> void:
	hush()
	if PARTINGS.has(reason):
		_add(_answer)
	_answer = null
	_talk = null


## Words outside a talk. They take the place of what is being said, as their subtitle does (SpeechLine).
func _on_line_said(npc_id: StringName, key: StringName) -> void:
	if _talk != null:
		return
	var said: Said = _recorded(voice_of(npc_id), key)
	var body: Node3D = _body_of(npc_id)
	if body == null:
		return
	hush()                                        # also for a line without a recording
	if said == null:
		return
	said.who = npc_id
	said.body = body
	said.dying = DialogueRules.is_last_words(key)
	said.square = RegolaRules.is_regola(key) and Regola.is_on()
	_add(said)


func _body_of(npc_id: StringName) -> Node3D:
	var director: VillageDirector = VillageDirector.current()
	var body: CombatActor = director.body_of(npc_id) if director != null else null
	if body != null:
		return body
	for n: Node in get_tree().get_nodes_in_group(BODIES):       # the dead are no longer the director's
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == npc_id:
			return a
	return null


## Whoever is killed in the middle of a sentence does not finish it.
static func _cut_down(said: Said) -> bool:
	if said.dying or said.body == null:
		return false
	if not is_instance_valid(said.body):
		return true
	var actor: CombatActor = said.body as CombatActor
	return actor != null and not actor.is_alive()


static func _recorded(voice: StringName, key: StringName) -> Said:
	var path: String = path_of(voice, String(TranslationServer.translate(key)))
	if voice == &"" or not ResourceLoader.exists(path):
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
		_placed.unit_size = SQUARE_UNIT_SIZE if said.square else UNIT_SIZE
		_placed.max_distance = SQUARE_MAX_DISTANCE if said.square else MAX_DISTANCE
		_placed.global_position = _mouth()
		_placed.stream = said.stream
		_placed.play()


func _mouth() -> Vector3:
	if _talk != null and _service != null:
		var face: Vector3 = _service.speaker_face()
		if face.is_finite():
			return face
	if speaking != null and is_instance_valid(speaking.body) and speaking.body.is_inside_tree():
		return _service.face_of(speaking.body) if _service != null else speaking.body.global_position + Vector3.UP * HEAD_M
	return _placed.global_position
