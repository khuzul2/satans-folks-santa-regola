class_name MarkStage
extends Resource
## One stage of a Satanic Trait: its modifiers (architecture.md 10).

@export var stage: int = 1
@export var desc_key: StringName
@export var modifiers: Dictionary[StringName, float] = {}   # e.g. &"night_sight": 1.5
