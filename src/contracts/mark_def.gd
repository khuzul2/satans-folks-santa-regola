class_name MarkDef
extends Resource
## A Satanic Trait (architecture.md 10). Id prefix: mrk_. In code "mark", never "trait".

@export var id: StringName
@export var name_key: StringName
@export var sin_id: Enums.Sin = Enums.Sin.IRE
@export var stages: Array[MarkStage] = []
@export var exposure_distance: float = 3.0           # metres at which others see it
@export_range(0.0, 1.0) var light_needed: float = 0.3
@export var hidden_by_slot: StringName = &""         # worn slot that hides it
