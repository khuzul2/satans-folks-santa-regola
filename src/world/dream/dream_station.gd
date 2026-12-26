class_name DreamStation
extends Node3D
## One of the Dream's places: an Interactable that starts the speech `id` of `lines` lines
## (text keys DREAM_<id>_1..lines).

var interactable: Interactable
var id: StringName = &""
var lines: int = 0
var done: bool = false


func line_keys() -> Array[StringName]:
	return DreamSpeech.line_keys(id, lines)
