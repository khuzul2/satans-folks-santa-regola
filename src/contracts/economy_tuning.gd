class_name EconomyTuning
extends Resource
## Money (game-design.md 15). Values live in content/rules/economy.tres.

@export var start_pennies: int = 0
@export var rent_per_night: int = 0
@export var rent_prepaid_nights: int = 0
@export var heal_herbalist_price: int = 0
@export var heal_inn_s: float = 0.0
@export var heal_herbalist_s: float = 0.0
@export var errand_min: int = 0
@export var errand_max: int = 0
@export var pelt_min: int = 0
@export var pelt_max: int = 0
@export var avarice_trade_price_factor: float = 0.0
@export var status_price_factor: Dictionary[int, float] = {}   # Status -> what a list price is multiplied by (GD 6)
