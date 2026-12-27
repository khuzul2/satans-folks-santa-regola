class_name VisitTuning
extends Resource
## The dream village: the bed for the dead, the visit and its candle (game-design.md 12.5). content/rules/dream_visit.tres.

const PATH: String = "res://content/rules/dream_visit.tres"

@export_group("The bed")
## The bed for the dead is made up from this hour ...
@export var from_hour: float = 20.0
## ... until this one.
@export var until_hour: float = 5.0
## At this Shadow and above nobody sleeps.
@export var shadow_refuses: int = 6
@export var refusal_line_s: float = 2.8

@export_group("The visit")
## Seconds the candle burns: the whole visit.
@export var length_s: float = 300.0
@export var fade_out_s: float = 1.6
@export var fade_in_s: float = 2.4
## Spent: the smoke is watched this long, the picture goes black, the dark lasts, the player wakes.
@export var smoke_s: float = 1.0
@export var out_fade_s: float = 0.6
@export var dark_s: float = 1.0

@export_group("The candle")
## The flame gutters in the last seconds.
@export var gutter_s: float = 20.0
@export var wax_full_m: float = 0.16
@export var wax_stub_m: float = 0.01
@export var wax_radius_m: float = 0.0125
## Grip of the holder, camera space (metres).
@export var hand_pos: Vector3 = Vector3(-0.19, -0.232, -0.39)
@export var hand_tilt_deg: Vector3 = Vector3(4.0, 0.0, -3.0)
@export var light_color: Color = Color(1.0, 0.64, 0.3)
@export var light_energy: float = 2.2
@export var light_range_m: float = 6.0
@export var light_attenuation: float = 1.5
## The arms and the holder are lit by a small light of their own (the flame is a hand's breadth from them).
@export var fill_energy: float = 0.13
@export var fill_range_m: float = 0.7
@export var flame_size_m: Vector2 = Vector2(0.024, 0.052)
