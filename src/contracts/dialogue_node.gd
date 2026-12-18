class_name DialogueNode
extends Resource
## One node of a dialogue graph.

@export var id: StringName
@export var text_key: StringName
@export var conditions: Array[Cond] = []
@export var effects: Array[Eff] = []
@export var choices: Array[DialogueChoice] = []
@export var bark_ids: Array[StringName] = []
@export var next_id: StringName = &""                # used when there are no choices
