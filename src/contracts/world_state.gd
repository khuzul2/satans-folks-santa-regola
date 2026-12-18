class_name WorldState
extends RefCounted
## Changes to the world that must survive a save (architecture.md 9).

# Aliases of Enums.DoorState; prefer the enum.
const DOOR_CLOSED: int = Enums.DoorState.CLOSED
const DOOR_OPEN: int = Enums.DoorState.OPEN
const DOOR_LOCKED: int = Enums.DoorState.LOCKED
const DOOR_BROKEN: int = Enums.DoorState.BROKEN

var doors: Dictionary[StringName, int] = {}          # door id -> Enums.DoorState
var containers: Dictionary[StringName, Dictionary] = {}   # container id -> {item id (String): count (int)}
var evidence: Array[Evidence] = []
var dropped_lights: Array[Dictionary] = []           # [{"item_id": String, "position": [x,y,z], "lit": bool}]
var stuck_projectiles: Array[Dictionary] = []        # [{"item_id": String, "position": [x,y,z], "direction": [x,y,z]}]
var seal_chains_left: int = 0
var next_evidence_id: int = 1                        # counter for Evidence.id; never reused within a run


func to_dict() -> Dictionary:
	var ct: Dictionary = {}
	for k: StringName in containers:
		ct[String(k)] = containers[k].duplicate(true)
	var ev: Array = []
	for e: Evidence in evidence:
		ev.append(e.to_dict())
	var lights: Array = []
	for l: Dictionary in dropped_lights:
		lights.append(l.duplicate(true))
	var shots: Array = []
	for p: Dictionary in stuck_projectiles:
		shots.append(p.duplicate(true))
	return {
		"doors": JsonUtil.int_dict_to_json(doors),
		"containers": ct,
		"evidence": ev,
		"dropped_lights": lights,
		"stuck_projectiles": shots,
		"seal_chains_left": seal_chains_left,
		"next_evidence_id": next_evidence_id,
	}


static func from_dict(d: Dictionary) -> WorldState:
	var out: WorldState = WorldState.new()
	out.doors = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "doors"))
	var ct: Dictionary = JsonUtil.get_dict(d, "containers")
	for k: Variant in ct:
		var inner: Variant = ct[k]
		if inner is Dictionary:
			var inner_d: Dictionary = inner
			var counts: Dictionary = {}
			for item_id: Variant in inner_d:
				counts[str(item_id)] = JsonUtil.to_int(inner_d[item_id])
			out.containers[StringName(str(k))] = counts
	for v: Variant in JsonUtil.get_array(d, "evidence"):
		if v is Dictionary:
			var ed: Dictionary = v
			out.evidence.append(Evidence.from_dict(ed))
	for v: Variant in JsonUtil.get_array(d, "dropped_lights"):
		if v is Dictionary:
			var ld: Dictionary = v
			out.dropped_lights.append(ld.duplicate(true))
	for v: Variant in JsonUtil.get_array(d, "stuck_projectiles"):
		if v is Dictionary:
			var pd: Dictionary = v
			out.stuck_projectiles.append(pd.duplicate(true))
	out.seal_chains_left = JsonUtil.get_int(d, "seal_chains_left")
	out.next_evidence_id = JsonUtil.get_int(d, "next_evidence_id", 1)
	return out
