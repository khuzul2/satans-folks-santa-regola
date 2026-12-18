class_name StandingTuning
extends Resource
## Standing and Status (game-design.md 6). Values live in content/rules/standing.tres.

@export var min_hundredths: int = 0
@export var max_hundredths: int = 0
@export var scapegoat_reset_hundredths: int = 0
@export var pillory_s: float = 0.0
@export var blood_wash_rain_s: float = 0.0
@export var price_modifier_percent: Dictionary[int, int] = {}   # Status -> price change in percent
@export var watchman_fine: int = 0
@export var wary_sin_total: int = 0
@export var hostile_sin_total: int = 0
@export var holy_stamina_regen_multiplier: float = 0.0
@export var priest_sense_sin_total: int = 0
@export var priest_sense_range: float = 0.0
# Added in M0-06 (fields only)
@export var refuse_trade_status: int = 0             # at or below: refused outside the inn
@export var locked_doors_status: int = 0             # at or below: doors locked by day, watchmen follow
@export var attack_on_sight_status: int = 0
@export var friendly_status: int = 0                 # at or above: warnings before patrols
@export var lie_status: int = 0                      # at or above: villagers lie to the Inquisition
