class_name DialogueState
extends RefCounted
## Who the player is talking to (architecture.md 9). Both empty when not talking.

var npc_id: StringName = &""
var node_id: StringName = &""


func to_dict() -> Dictionary:
	return {"npc_id": String(npc_id), "node_id": String(node_id)}


static func from_dict(d: Dictionary) -> DialogueState:
	var out: DialogueState = DialogueState.new()
	out.npc_id = JsonUtil.get_sname(d, "npc_id")
	out.node_id = JsonUtil.get_sname(d, "node_id")
	return out
