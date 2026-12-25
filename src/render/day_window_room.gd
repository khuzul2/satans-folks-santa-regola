class_name DayWindowRoom
extends Resource
## What is particular to one room that a window lights by day (content/light/day_room_*.tres, DayWindow): its render
## layer, its box, where the eye stands for it, its window, shaft, dust and boards. Positions are from the inn's origin.
## A further room is a further file in PATHS; tools/world/build_inn.gd splits the shell and builds its DayWindow from it.

const PATHS: PackedStringArray = ["res://content/light/day_room_rented.tres", "res://content/light/day_room_loft.tres",
		"res://content/light/day_room_corridor.tres"]

@export var node_name: StringName = &"DayWindow"
@export var part: StringName = &"Room"          # the shell mesh that holds the room's faces
@export var layer: int = 0                      # one of RoomFlames' room layers
@export var box: AABB                           # its faces, things and people
@export var holes: Array[AABB] = []             # parts of the box that are not this room's
@export var zones: Array[AABB] = []             # where the eye stands for the window to be lit: upstairs, and the foot of the stair
@export var always_lit: bool = false            # the approved rented room: lit by day wherever the eye is

@export_group("Window")
@export var light_from: Vector3                 # just outside the open window ...
@export var light_to: Vector3                   # ... towards where its light falls
@export var light_scale: float = 1.0            # of DayWindowTuning.light_energy
@export var light_angle_deg: float = 0.0        # a wider or narrower cone than DayWindowTuning's; 0: that one
@export var dim: float = 1.0                    # how much of the tuning's loss of ambient light the room takes (1: all)
@export var shaft_from: Vector3
@export var shaft_to: Vector3
@export var dust_at: Vector3
@export var shaft_edge_fade: float = 0.35       # window_shaft's edge_fade; 0: none
@export var boards: PackedVector4Array = PackedVector4Array()    # x, y, z, yaw in degrees: boarded windows, seen from inside
@export var other_lamps: PackedStringArray = PackedStringArray()   # lamps of other places that skip the room by day

@export_group("Door")
## An open doorway: the room's ambient light there is that of what lies beyond, and sinks over `doorway_reach_m` into the room, so that from
## next door there is no edge at the threshold. 0: none.
@export var doorway: Vector3
@export var doorway_reach_m: float = 0.0
@export var doorway_dim: float = 0.0            # `dim` of what lies beyond, so that both sides meet at the same ambient light
@export var door_fill: bool = false             # a weak grey light on a closed door (DayWindowTuning.door_fill_*)
@export var door_fill_from: Vector3
@export var door_fill_at: Vector3


static func all() -> Array[DayWindowRoom]:
	var rooms: Array[DayWindowRoom] = []
	for path: String in PATHS:
		rooms.append(load(path) as DayWindowRoom)
	return rooms


## Whether `point` (from the inn's origin) is the room's.
func holds(point: Vector3, grow_m: float = 0.0) -> bool:
	if not box.grow(grow_m).has_point(point):
		return false
	for hole: AABB in holes:
		if hole.has_point(point):
			return false
	return true


func stands_in(point: Vector3) -> bool:
	for zone: AABB in zones:
		if zone.has_point(point):
			return true
	return false
