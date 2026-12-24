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
@export var forge_lamp: String = "forge_fire"   # where the smithy's sparks rise from, near it
@export var spark_offset: Vector3 = Vector3(0.0, -0.95, -0.3)
@export var sparks: int = 5
