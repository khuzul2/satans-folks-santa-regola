class_name CedeContext
extends RefCounted
## Why the Cede prompt is on screen (architecture.md 5.4).

var situation: Enums.CedeSituation = Enums.CedeSituation.EXPLORE
var position: Vector3 = Vector3.ZERO
var ward_blocked: bool = false    # inside the Inquisitor's ward
var target_id: StringName = &""   # npc, door or container; empty in combat
var choice_id: StringName = &""   # dialogue choice that is being forced
