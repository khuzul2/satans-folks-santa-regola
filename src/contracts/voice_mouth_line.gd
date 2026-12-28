class_name VoiceMouthLine
extends Resource
## A sentence of Satan's in somebody's mouth: what they say before it, his, and what they say after (studio/talk/plan.md step 2).

@export var who: Array[StringName] = []             # classes of SmallTalkRules, or npc ids
@export var conditions: Array[Cond] = []
@export var before_key: StringName
@export var say_key: StringName
@export var after_key: StringName
