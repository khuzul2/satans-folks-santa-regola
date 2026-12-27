class_name TalkLine
extends RefCounted
## What a talk has on screen: a line of the person and what the player may answer (studio/talk/plan.md).

var npc_id: StringName = &""
var name_key: StringName = &""
var text_key: StringName = &""
var choice_keys: Array[StringName] = []              # empty = press to go on
var cede_sin: int = -1                               # Enums.Sin; -1 = no temptation here
var whisper_key: StringName = &""                    # Satan's line beside the red prompt
