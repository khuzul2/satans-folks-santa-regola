class_name DreamMestemaTalk
extends Node
## Mestema's talk in the dream village (content_src/dialogue/dream_mestema.json), opened and closed through TalkService.
## His hands go with each new line of his for as long as it takes to read. A child of DreamTown.

const DIALOGUE: StringName = &"dlg_dream_mestema"

var sitter: DreamSleeper = null
var _talk: Talk = null
var _hands_s: float = 0.0


func is_open() -> bool:
	return _talk != null


## False when there is no TalkService or it refuses; nothing happens then.
func open() -> bool:
	var talks: TalkService = TalkService.current()
	if _talk != null or talks == null:
		return false
	var opened: Talk = talks.open(DIALOGUE, sitter)
	if opened == null or not opened.is_open():
		return false
	_talk = opened
	_on_line(opened.line)                    # the first line came up inside `open`
	opened.line_shown.connect(_on_line)
	opened.closed.connect(_on_closed)
	return true


func close() -> void:
	if _talk != null:
		_talk.close(&"forced")


func _on_line(line: TalkLine) -> void:
	_hands_s = DreamSpeech.hold_s(tr(line.text_key))


func _on_closed(_reason: StringName) -> void:
	_talk = null
	_hands_s = 0.0
	sitter.set_talking(false)


func _process(delta: float) -> void:
	if _talk == null:
		return
	_hands_s = maxf(_hands_s - delta, 0.0)
	sitter.set_talking(_hands_s > 0.0)
