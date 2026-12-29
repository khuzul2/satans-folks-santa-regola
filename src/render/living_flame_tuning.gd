class_name LivingFlameTuning
extends Resource
## MOOD-17 (content/light/living_flames.tres): which lamps move with a flame, and where the burning candles stand.

const PATH: String = "res://content/light/living_flames.tres"

## Lamp label (the `_NN` the village builder appends is left out) -> FlameMotion.Kind. Lamps RoomFlames owns move there.
@export var lamps: Dictionary[String, int] = {}
## Place scene path -> where a wick stands in the place's frame: a small flame card burns there.
@export var candles: Dictionary[String, PackedVector3Array] = {}
## Place scene path -> the lamp whose visibility the place's candles follow ("" = they always burn).
@export var candle_lamp: Dictionary[String, String] = {}
@export var candle_size: Vector2 = Vector2(0.03, 0.075)
@export var candle_intensity: float = 1.1
@export var candle_seen_m: float = 25.0         # beyond this a candle's card is not drawn
## The wax under each flame glows: the candle's triangles within `wax_radius_m` of its wick, fading over `wax_fade_m`.
@export var wax_radius_m: float = 0.085
@export var wax_fade_m: float = 0.038
@export var wax_strength: float = 0.16
@export var wax_color: Color = Color(1.0, 0.66, 0.34, 1.0)
## One small shadowless light per group of candles in these places, for the holder, the table and the nearest wall. It is
## look only: not a `lamp`, no rule reads it. Wicks nearer than `group_m` to a group's first are one group.
@export var candle_light_places: PackedStringArray = PackedStringArray()
@export var group_m: float = 0.7
@export var group_light_energy: float = 0.12
@export var group_light_range_m: float = 1.2
@export var group_light_attenuation: float = 0.6
@export var group_light_specular: float = 0.2
@export var group_light_height_m: float = 0.06      # above the wicks' middle
@export var group_light_color: Color = Color(1.0, 0.64, 0.3, 1.0)
## Only the nearest `group_lights` groups within `group_near_m` of the eye have theirs, faded over `group_fade_s`.
@export var group_lights: int = 3
@export var group_near_m: float = 10.0
@export var group_fade_s: float = 0.6
## Only lamps near the eye move their light (a moving lamp's shadow is drawn anew every frame): full within `move_near_m`,
## none beyond `move_far_m`, blended between.
@export var move_near_m: float = 8.0
@export var move_far_m: float = 13.0
## How often a shadow lamp's PLACE is updated, in Hz (0: every frame). Energy and colour keep every frame. The cheaper
## setting if the moving shadows cost too much.
@export var shadow_move_hz: float = 0.0
@export var forge_lamp: String = "forge_fire"   # where the smithy's sparks rise from, near it
@export var spark_offset: Vector3 = Vector3(0.0, -0.48, -0.42)
@export var sparks: int = 5
@export var spark_lifetime_s: float = 0.9
@export var spark_speed: Vector2 = Vector2(0.5, 1.3)      # least and most, upward
@export var spark_spread_deg: float = 25.0
@export var spark_fall: float = 0.6                       # downward pull, m/s2
@export var spark_bed_m: Vector3 = Vector3(0.3, 0.02, 0.14)   # half size of the bed they rise from
@export var spark_size_m: float = 0.012
@export var spark_color: Color = Color(1.6, 0.8, 0.2, 1.0)
## Beyond this from the camera a flame rests: nothing is computed or written for it.
@export var flame_far_m: float = 35.0
## The oil fire (FireArea): its light, and how deep it flickers below `oil_fire_energy`. Burn and damage are PlayerTuning's.
@export var oil_fire_energy: float = 3.0
@export var oil_fire_range_m: float = 5.0
@export var oil_fire_depth: float = 0.5
@export var oil_fire_color: Color = Color(1.0, 0.55, 0.18, 1.0)
