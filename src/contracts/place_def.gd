class_name PlaceDef
extends Resource
## A place in the valley (architecture.md 10). Id prefix: poi_ plc_. Exported by a tool.

@export var id: StringName
@export var name_key: StringName
@export var chunk: Vector2i = Vector2i.ZERO
@export var position: Vector3 = Vector3.ZERO
@export var facing: float = 0.0                      # yaw, radians
@export var owner_id: StringName = &""
@export var trespass_from: float = -1.0              # hour; -1 = never trespass
@export var trespass_to: float = -1.0
