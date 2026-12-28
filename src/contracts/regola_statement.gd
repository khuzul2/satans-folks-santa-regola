class_name RegolaStatement
extends Resource
## What one person says in the Regola, and how they take an answer (studio/talk/plan.md step 7).

@export var id: StringName = &""
@export var who: StringName = &""                 # an npc id, or a class: &"man", &"woman", &"old"
@export var side: StringName = &"for"             # &"for" or &"against"
@export var weight: int = 0                       # the heavier goes first
@export var conditions: Array[Cond] = []
@export var text_key: StringName = &""
@export var line_key: StringName = &""            # what they ask when the player answers; &"" = no answer of their own
@export var true_key: StringName = &""
@export var true_reply_key: StringName = &""
@export var true_standing: int = 0                # hundredths
@export var deny_key: StringName = &""
@export var deny_reply_key: StringName = &""
@export var deny_standing: int = 0
