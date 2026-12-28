class_name SatanVoice
extends Node
## Satan as company (studio/talk/plan.md step 2): he owns the budget of his sentences (RunState.voice_*, the rules are
## VoiceRules), the three subtitles of a sentence that comes through a mouth, and his sign (VoiceSign). A talk asks him for
## a line's voice, small talk whether a mouth is his. A child of GameMain. Nothing here harms anybody or changes anything of
## theirs.

const STREAM: StringName = &"voice"

static var _current: SatanVoice = null

var tuning: VoiceTuning = load(VoiceTuning.PATH) as VoiceTuning
var sign_now: VoiceSign = null                              # the sign that is running, if one is

var _since_s: float = INF                                   # real time since his last sentence
var _now_s: float = 0.0
var _run: RunState = null
var _speaker: CombatActor = null                            # who has the three subtitles
var _npc: StringName = &""
var _parts: Array[Dictionary] = []                          # still to come: {"at": seconds, "key": text key, "sign": bool}
var _part_t: float = 0.0
var _length_s: float = 0.0
var _mouths: Dictionary[StringName, VoiceMouthLine] = {}    # who he last spoke through, and what
var _mouth_at: Dictionary[StringName, float] = {}           # ...and when


static func current() -> SatanVoice:
	return _current if is_instance_valid(_current) else null


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


func _physics_process(delta: float) -> void:
	_new_run()
	_now_s += delta
	_since_s += delta
	if _npc == &"":
		return
	if not is_instance_valid(_speaker) or not _speaker.is_inside_tree() or not _speaker.is_alive():
		_hush()
		return
	_part_t += delta
	_say_due()
	if _part_t >= _length_s:
		_npc = &""
		_speaker = null


## Whether this person is in the middle of his three: nothing else is got out of them until it is over.
func is_speaking(npc_id: StringName) -> bool:
	return _npc != &"" and _npc == npc_id


## The text key of what he says over a line of a talk, or &"": the first entry whose conditions hold, that was not heard yet
## and that the budget allows. Asking spends it.
func for_line(entries: Array[VoiceLine], facts: TalkFacts) -> StringName:
	_new_run()
	var run: RunState = Game.state.run
	for entry: VoiceLine in entries:
		if run.voice_said.has(entry.text_key) or not DialogueRules.all_hold(entry.conditions, facts) or not _allows(entry.kind):
			continue
		_spend(entry.kind, entry.text_key)
		return entry.text_key
	return &""


## Somebody is spoken to for small talk. Returns how long he has their mouth, in seconds; 0 = it is their own, and the small
## talk goes on as it would.
func through(speaker: CombatActor, classes: Array[StringName]) -> float:
	_new_run()
	var id: StringName = speaker.actor_id
	if _npc != &"":
		return 0.0
	if _mouths.has(id) and _now_s - _mouth_at[id] < tuning.repeat_s:     # they do not know it happened
		var told: VoiceMouthLine = _mouths[id]
		_begin(speaker, [told.before_key, told.after_key])
		return _length_s
	if Soul.shadow() < tuning.mouth_shadow or not Content.has_def(VoiceDef.ID) or not _allows(VoiceRules.MOUTH):
		return 0.0
	var open: Array[VoiceMouthLine] = VoiceRules.mouth_lines((Content.get_def(VoiceDef.ID) as VoiceDef).lines, classes,
			TalkFacts.gather(id), Game.state.run.voice_said)
	if open.is_empty():
		return 0.0
	var dice: RandomNumberGenerator = Rng.stream(STREAM)
	if dice.randf() >= tuning.mouth_chance:
		return 0.0
	var line: VoiceMouthLine = open[dice.randi_range(0, open.size() - 1)]
	_spend(VoiceRules.MOUTH, line.say_key)
	_mouths[id] = line
	_mouth_at[id] = _now_s
	_begin(speaker, [line.before_key, line.say_key, line.after_key])
	return _length_s


## How long a part stands: long enough to be read, and to be said aloud.
static func part_seconds(npc_id: StringName, key: StringName, t: VoiceTuning) -> float:
	return maxf(VoiceRules.part_seconds(key, t), TalkVoice.seconds_of(npc_id, key))


## His sign on this person for `seconds`: the eyes, and the flames round them.
func start_sign(speaker: CombatActor, seconds: float) -> VoiceSign:
	_end_sign()
	_keep_lids_open(speaker, seconds)
	sign_now = VoiceSign.new()
	sign_now.setup(speaker, seconds, tuning)
	add_child(sign_now)
	return sign_now


## One part after the other, each for as long as it stands. The one that is his has the sign.
func _begin(speaker: CombatActor, keys: Array[StringName]) -> void:
	_speaker = speaker
	_npc = speaker.actor_id
	_parts.clear()
	_part_t = 0.0
	_length_s = 0.0
	for key: StringName in keys:
		var seconds: float = part_seconds(_npc, key, tuning)
		_parts.append({"at": _length_s, "key": key, "sign": String(key).ends_with(VoiceRules.SAY), "s": seconds})
		_length_s += seconds
	if keys.size() > 2:
		_keep_lids_open(speaker, _length_s)          # from the first word on: open before the eyes give back light
	_say_due()


func _keep_lids_open(speaker: CombatActor, seconds: float) -> void:
	var face: FaceMoves = FaceMoves.of(speaker)
	if face != null:
		face.keep_open(seconds)


func _say_due() -> void:
	while not _parts.is_empty():
		var at: float = _parts[0]["at"]
		if _part_t < at - 0.0001:
			return
		var part: Dictionary = _parts.pop_front()
		var key: StringName = part["key"]
		var shows_sign: bool = part["sign"]
		Bus.line_said.emit(_npc, key)
		if shows_sign:
			var seconds: float = part["s"]
			start_sign(_speaker, seconds)


func _allows(kind: StringName) -> bool:
	var run: RunState = Game.state.run
	if run.voice_day != Clock.day():                    # a new day: the budget is whole again
		run.voice_day = Clock.day()
		run.voice_count = 0
		run.voice_ear = false
	return VoiceRules.allows(kind, run.voice_count, run.voice_ear, _since_s, tuning)


func _spend(kind: StringName, text_key: StringName) -> void:
	var run: RunState = Game.state.run
	run.voice_count += 1
	run.voice_ear = run.voice_ear or kind == VoiceLine.EAR
	run.voice_said.append(text_key)
	_since_s = 0.0


func _hush() -> void:
	_npc = &""
	_speaker = null
	_parts.clear()
	_end_sign()


func _end_sign() -> void:
	if is_instance_valid(sign_now):
		sign_now.end()
	sign_now = null


func _new_run() -> void:
	if _run != Game.state.run:                   # another valley or a load
		_run = Game.state.run
		_since_s = INF
		_mouths.clear()
		_mouth_at.clear()
		_hush()
