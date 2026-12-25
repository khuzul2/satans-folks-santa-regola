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
## Only lamps near the eye move their light (a moving lamp's shadow is drawn anew every frame): full within `move_near_m`,
## none beyond `move_far_m`, blended between.
@export var move_near_m: float = 8.0
@export var move_far_m: float = 13.0
## How often a shadow lamp's PLACE is updated, in Hz (0: every frame). Energy and colour keep every frame. The cheaper
## setting if the moving shadows cost too much.
@export var shadow_move_hz: float = 0.0
@export var forge_lamp: String = "forge_fire"   # where the smithy's sparks rise from, near it
@export var spark_offset: Vector3 = Vector3(0.0, -0.95, -0.3)
@export var sparks: int = 5
@export var spark_lifetime_s: float = 0.9
@export var spark_speed: Vector2 = Vector2(0.5, 1.3)      # least and most, upward
@export var spark_spread_deg: float = 25.0
@export var spark_fall: float = 0.6                       # downward pull, m/s2
@export var spark_bed_m: Vector3 = Vector3(0.3, 0.02, 0.05)   # half size of the bed they rise from
@export var spark_size_m: float = 0.012
@export var spark_color: Color = Color(1.6, 0.8, 0.2, 1.0)
## Beyond this from the camera a flame rests: nothing is computed or written for it.
@export var flame_far_m: float = 35.0
## The oil fire (FireArea): its light, and how deep it flickers below `oil_fire_energy`. Burn and damage are PlayerTuning's.
@export var oil_fire_energy: float = 3.0
@export var oil_fire_range_m: float = 5.0
@export var oil_fire_depth: float = 0.5
@export var oil_fire_color: Color = Color(1.0, 0.55, 0.18, 1.0)
