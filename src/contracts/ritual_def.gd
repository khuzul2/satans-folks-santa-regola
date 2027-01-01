class_name RitualDef
extends Resource
## A ritual (architecture.md 10). Id prefix: rit_.

@export var id: StringName
@export var name_key: StringName
@export var order: int = 1                           # R1, R2 ...
@export var min_shadow: int = 1
@export var chant_s: float = 30.0
@export var ingredients: Dictionary[StringName, int] = {}
@export var lay_order: Array[StringName] = []        # the ingredients in the order they are laid on the circle
@export var effect_id: StringName
@export var botch_id: StringName
@export var formula_halves: Array[StringName] = []   # halves of the formula it needs or reveals
