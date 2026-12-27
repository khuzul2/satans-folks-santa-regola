class_name SmallTalkLine
extends Resource
## One thing somebody says who has no conversation of their own, or says in passing (studio/talk/plan.md "Small talk").

@export var who: Array[StringName] = []             # classes of SmallTalkRules, or npc ids
@export var greet: bool = false                     # said to whoever passes; else when spoken to
@export var first: bool = false                     # goes before every line without it
@export var conditions: Array[Cond] = []
@export var text_key: StringName
