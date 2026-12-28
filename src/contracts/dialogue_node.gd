class_name DialogueNode
extends Resource
## One node of a dialogue graph.

@export var id: StringName
@export var text_key: StringName
@export var conditions: Array[Cond] = []
@export var effects: Array[Eff] = []
@export var choices: Array[DialogueChoice] = []
@export var bark_ids: Array[StringName] = []
@export var next_id: StringName = &""                # used when there are no choices; at a counter, where its last row leads
@export var silence_id: StringName = &""             # where "Say nothing..." leads; empty: the person has had enough
@export var shop_id: StringName = &""                # not empty: this node is a counter
@export var poor_id: StringName = &""                # the node for an offer the player cannot pay
@export var voice: Array[VoiceLine] = []             # what Satan may say while this line stands: the first that may
