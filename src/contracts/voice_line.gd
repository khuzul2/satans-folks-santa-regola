class_name VoiceLine
extends Resource
## Something Satan says about a line of a talk (studio/talk/plan.md step 2): in the player's ear, or out of what they chose before.

const EAR: StringName = &"ear"
const MEMORY: StringName = &"memory"

@export var kind: StringName = EAR
@export var text_key: StringName
@export var conditions: Array[Cond] = []
