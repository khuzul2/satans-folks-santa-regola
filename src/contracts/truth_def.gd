class_name TruthDef
extends Resource
## One of the seven Truths (architecture.md 10). Id prefix: tru_. Needs two sources.

@export var id: StringName
@export var witness_id: StringName                   # npc or place that gives the first source
@export var second_source_id: StringName             # item, place or npc: the second source
@export var journal_key: StringName
