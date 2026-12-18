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

# --- M1-02 additions (additions only; the fields above keep their meaning) ---
# One resource type serves three roles: a TIME KEY (lit_dawn ...), a WEATHER LAYER (lit_w_*) and a
# SHADOW GRADE (lit_s*). Keys use the absolute fields; layers and grades use the *_mul / *_tint fields
# (neutral by default: multipliers 1, tint mix 0). `fog_density` is 1/m for the classic fog and is
# authored as 4 / visibility (calibrated with tools/capture/timelapse.tscn --visibility=1), so it agrees with `visibility`.
@export var hold: float = 0.0                        # plateau half-width in hours: the key holds from hour-hold to hour+hold
@export var moon_color: Color = Color(0.5, 0.58, 0.68)
@export var moon_energy: float = 0.0                 # night key about 0.5% of the day sun
@export var sky_energy: float = 1.0
@export var fog_energy: float = 1.0                  # fog_light_energy
@export var volumetric_density: float = 0.0          # 1/m
@export var exposure: float = 1.0                    # tonemap exposure (AgX)
@export var saturation: float = 1.0                  # Environment adjustment saturation
@export var visibility_mul: float = 1.0              # layers: visibility and fog scale 1/visibility_mul
@export var sun_energy_mul: float = 1.0
@export var moon_energy_mul: float = 1.0
@export var ambient_mul: float = 1.0
@export var sky_energy_mul: float = 1.0
@export var volumetric_mul: float = 1.0
@export var wind_strength: float = 1.0               # layers: multiplier of the base wind
@export var fog_tint: Color = Color(1.0, 1.0, 1.0)
@export var fog_tint_mix: float = 0.0
@export var ambient_tint: Color = Color(1.0, 1.0, 1.0)
@export var ambient_tint_mix: float = 0.0
