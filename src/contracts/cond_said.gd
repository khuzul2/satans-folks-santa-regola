class_name CondSaid
extends Cond
## True when an answer was given in a talk of this run (RunState.said); with `passed_over`, when it was on screen at least once,
## left there, and never given. Any wording of the answer by a sin counts as the answer (studio/talk/plan.md step 2).

@export var npc_id: StringName = &""
@export var node_id: StringName = &""          # the line it was given on; empty = any (the key already names the answer)
@export var text_key: StringName = &""         # the answer's plain key; empty = any answer
@export var passed_over: bool = false
