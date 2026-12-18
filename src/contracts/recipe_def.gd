class_name RecipeDef
extends Resource
## An alchemy recipe (architecture.md 10). Id prefix: rec_.

@export var id: StringName
@export var name_key: StringName
@export var inputs: Dictionary[StringName, int] = {}  # ingredient id -> count
@export var steps: Array[StringName] = []             # station steps in order, e.g. &"grind", &"boil"
@export var output_id: StringName
@export var yield_count: int = 1
