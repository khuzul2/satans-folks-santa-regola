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
