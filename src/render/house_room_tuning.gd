class_name HouseRoomTuning
extends Resource
## GLASS-1 (content/light/house_rooms.tres): the light in the rooms one sees through the windows of the village houses (HouseRoom).

const PATH: String = "res://content/light/house_rooms.tres"

@export var seen_m: float = 18.0              # the panes are closed from here (window_glass.gdshader, clear_m.y)
@export var fade_m: float = 5.0               # the light goes over this much before that
@export var light_range_m: float = 7.5
@export var light_falloff: float = 0.8
@export_group("Day")
@export var day_energy: float = 3.2           # at a full sky, from the middle of the room
@export var day_color: Color = Color(0.84, 0.88, 0.95)
@export_group("Evening")
@export var candle_energy: float = 5.5
@export var hearth_energy: float = 10.0
@export var shadowed: float = 1.35            # times as strong where it casts shadows: they take away a good part of it
@export var candle_color: Color = Color(1.0, 0.62, 0.28)
@export var hearth_color: Color = Color(1.0, 0.52, 0.2)
@export var candle_size: Vector2 = Vector2(0.036, 0.085)
@export var hearth_size: Vector2 = Vector2(0.26, 0.46)
@export var candle_glow: float = 1.6
@export var hearth_glow: float = 1.5
