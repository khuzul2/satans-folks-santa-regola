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
# Added for the living village (M3-06, studio/village/plan.md)
@export var indoors: bool = false                    # whoever is here is behind `door_id` and has no body in the world
@export var door_id: StringName = &""                # the door that leads in, "" = open ground
@export var outside: Vector3 = Vector3.ZERO          # where one stands in front of that door (world, on the ground)
@export var room_for: int = 1                        # how many people may use the place at once
