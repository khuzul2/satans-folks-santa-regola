class_name MusicScore
extends RefCounted
## One piece of music as the director arbitrates it: one track or a group of layers that start together and
## stay sample-synchronous (they are never paused while looping; silence is volume).

var key: StringName
var priority: MusicRules.Priority = MusicRules.Priority.CUE
var looping: bool = false
var voices: Array[MusicVoice] = []
var fade_in_s: float = 3.0
var fade_out_s: float = 3.0
var started: bool = false
var stopping: bool = false          # fading out for good
var order: int = 0                  # of equal priority the newest wins


func voice(id: StringName) -> MusicVoice:
	for v: MusicVoice in voices:
		if v.id == id:
			return v
	return null


func silent() -> bool:
	for v: MusicVoice in voices:
		if v.gate > 0.0 and v.hush > 0.0:
			return false
	return true


func finished() -> bool:
	if not started or looping:
		return false
	for v: MusicVoice in voices:
		if not v.finished():
			return false
	return true


func free_voices() -> void:
	for v: MusicVoice in voices:
		v.free_player()
