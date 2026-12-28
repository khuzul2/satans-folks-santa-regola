class_name RegolaLine
extends Resource
## A sentence of the caller of the Regola: who it is for (&"" = any caller), when it holds, and its words.

@export var who: StringName = &""
@export var conditions: Array[Cond] = []
@export var text_key: StringName = &""
