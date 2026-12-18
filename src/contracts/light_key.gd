class_name LightKey
extends Resource
## One key of the day's light curve (architecture.md 10, 8.3). Id prefix: lit_. M1-02 extends it.

@export var id: StringName
@export var hour: float = 12.0                       # in-game hour the key applies at
@export var sky_top_color: Color = Color(0.3, 0.45, 0.8)
@export var sky_horizon_color: Color = Color(0.7, 0.8, 0.9)
@export var fog_color: Color = Color(0.7, 0.75, 0.8)
@export var fog_density: float = 0.01
@export var sun_color: Color = Color(1.0, 0.95, 0.85)
@export var sun_energy: float = 1.0
@export var ambient_color: Color = Color(0.5, 0.55, 0.6)
@export var ambient_energy: float = 0.5
@export var visibility: float = 200.0                # metres
