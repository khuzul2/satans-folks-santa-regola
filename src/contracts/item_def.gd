class_name ItemDef
extends Resource
## An item, ingredient or drink (architecture.md 10). Ids: itm_ ing_ alc_.

@export var id: StringName
@export var name_key: StringName
@export var desc_key: StringName
@export var stack: int = 1
@export var price: int = 0                           # pennies
@export var model: PackedScene
@export var trades: Array[StringName] = []           # merchant trades that buy it, e.g. &"smith"
@export var worn_slot: StringName = &""              # &"head", &"hands", &"feet" or empty
