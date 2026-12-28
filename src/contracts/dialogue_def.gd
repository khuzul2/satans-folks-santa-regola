class_name DialogueDef
extends Resource
## A dialogue graph (architecture.md 10). Id prefix: dlg_. Compiled from content_src/dialogue/*.json.

const ROBBED: int = -1                               # key of `fallout`: a theft, no sin

@export var id: StringName
@export var npc_id: StringName
@export var start_id: StringName
@export var dream: bool = false                      # a talk in the dream village (studio/talk/plan.md)
@export var name_key: StringName = &""                # the speaker's name in this talk; &"" = the actor's
@export var nodes: Array[DialogueNode] = []
@export var fallout: Dictionary[int, StringName] = {}    # Enums.Sin or ROBBED -> what they say at the bell about it
@export var enough_key: StringName = &""             # the last line after a silence they will not bear
@export var shut_key: StringName = &""               # said to a press until the next bell
@export var last: Array[DialogueChoice] = []         # last words (text and conditions only): the first that holds
@export var box: StringName = &""                     # "priest", "unholy" or "guest": a voice in the confessional, no body
@export var assembly: bool = false                   # an answer to a speaker of the Regola: made as it is needed, never saved
