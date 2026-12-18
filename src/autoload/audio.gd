extends Node
## Autoload Audio (architecture.md 5). Stub: the API of 5.2, no sound yet (M1-14).

var last_cue: StringName = &""       # for tests
var last_bark: StringName = &""


func play_at(cue_id: StringName, position: Vector3) -> void:
	last_cue = cue_id
	Log.info(&"audio", &"play_at", {"cue": cue_id, "pos": position})   # M1-14


func bark(actor_id: StringName, bark_id: StringName) -> void:
	last_bark = bark_id
	Log.info(&"audio", &"bark", {"actor": actor_id, "bark": bark_id})   # M1-14
