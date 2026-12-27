class_name DialogueState
extends RefCounted
## Who the player is talking to (architecture.md 9). Both empty when not talking.

var npc_id: StringName = &""
var node_id: StringName = &""
var voice_key: StringName = &""          # what Satan said over that line, so that a load shows it again


func to_dict() -> Dictionary:
	var out: Dictionary = {"npc_id": String(npc_id), "node_id": String(node_id)}
	if voice_key != &"":
		out["voice_key"] = String(voice_key)
	return out


static func from_dict(d: Dictionary) -> DialogueState:
	var out: DialogueState = DialogueState.new()
	out.npc_id = JsonUtil.get_sname(d, "npc_id")
	out.node_id = JsonUtil.get_sname(d, "node_id")
	out.voice_key = JsonUtil.get_sname(d, "voice_key")
	return out
