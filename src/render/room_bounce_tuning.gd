class_name RoomBounceTuning
extends Resource
## How much of a room's baked bounced light is shown, by night and by day (content/light/room_bounce.tres, RoomBounce).

const PATH: String = "res://content/light/room_bounce.tres"

@export var gain: float = 2.0                  # of the lamps' energy, by day and night
@export var warmth: float = 0.5                # how much of a lamp's hue its bounce keeps; the rest is neutral
@export var ambient_kept_night: float = 0.35   # share of the flat ambient light that stays in the room
@export var ambient_kept_day: float = 0.40
@export var follow: float = 0.9                # how much of that share follows the baked openness
@export var sky_day: float = 7.0               # sky radiance through the windows at full day
@export var sky_color: Color = Color(0.84, 0.90, 1.0)
@export var reach_m: float = 12.0              # a room farther than this from the camera is not lit
@export var fade_m: float = 1.5                # it comes in over this much, before that and before the next room is as near
