class_name NpcState
extends RefCounted
## One villager's saved state (architecture.md 9).

var disposition: float = 0.0                         # attitude to the player, -1 to 1
var obsessed_stage: int = 0                          # 0 none, 1 gossips, 2 follows, 3 at the door
var alive: bool = true
var died_day: int = -1
var health: float = -1.0                              # a wound carried while they have no body; -1 unhurt
var suspicion: float = 0.0                           # 0 to 100
var knows: Array[StringName] = []                    # truth ids and fact ids this NPC knows about the player
var inventory: Dictionary[StringName, int] = {}


func to_dict() -> Dictionary:
	var out: Dictionary = {
		"disposition": disposition,
		"obsessed_stage": obsessed_stage,
		"alive": alive,
		"died_day": died_day,
		"suspicion": suspicion,
		"knows": JsonUtil.names_to_array(knows),
		"inventory": JsonUtil.int_dict_to_json(inventory),
	}
	if health >= 0.0:
		out["health"] = health                        # only when there is one: saves stay as they were
	return out


static func from_dict(d: Dictionary) -> NpcState:
	var out: NpcState = NpcState.new()
	out.disposition = JsonUtil.get_float(d, "disposition")
	out.obsessed_stage = JsonUtil.get_int(d, "obsessed_stage")
	out.alive = JsonUtil.get_bool(d, "alive", true)
	out.died_day = JsonUtil.get_int(d, "died_day", -1)
	out.health = JsonUtil.get_float(d, "health", -1.0)
	out.suspicion = JsonUtil.get_float(d, "suspicion")
	out.knows = JsonUtil.names_from_array(JsonUtil.get_array(d, "knows"))
	out.inventory = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "inventory"))
	return out
