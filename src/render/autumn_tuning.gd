class_name AutumnTuning
extends Resource
## LORE-5: the numbers of the autumn's frost and of the candles for the dead (content/light/autumn_tuning.tres).

const PATH: String = "res://content/light/autumn_tuning.tres"

@export_group("Frost")
@export var frost_from_hour: float = 1.5       # it starts to settle
@export var frost_full_hour: float = 4.0
@export var frost_melt_hour: float = 5.35      # first light: it goes patch by patch
@export var frost_gone_hour: float = 7.0       # Prime: nothing from here to the next night
@export var frost_wet_from: float = 0.02       # wet ground takes less frost ...
@export var frost_wet_to: float = 0.12         # ... and from here none

@export_group("Candles for the dead")
@export var candle_grave_share: float = 0.65   # of the graves, chosen by the valley's seed
@export var candle_second_share: float = 0.3   # of those, with a second stub
@export var candle_height_m: Vector2 = Vector2(0.05, 0.12)
@export var candle_radius_m: float = 0.017
@export var candle_wax_color: Color = Color(0.46, 0.39, 0.27)
@export var candle_flame_size_m: Vector2 = Vector2(0.038, 0.078)
@export var candle_pool_radius_m: float = 0.6   # the faint light on the earth round it
@export var candle_pool_strength: float = 0.09
@export var candle_halo_size_m: float = 0.26
@export var candle_halo_strength: float = 0.16
@export var candle_color: Color = Color(1.0, 0.56, 0.22)
@export var candle_far_m: float = 70.0
