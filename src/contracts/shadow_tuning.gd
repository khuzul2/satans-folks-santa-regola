class_name ShadowTuning
extends Resource
## Shadow thresholds and consequences (game-design.md 10). Values live in content/rules/shadow.tres.

@export var thresholds: Array[int] = []              # points needed for Shadow 2, 3, 4, 5
@export var start_level: int = 1
@export var priest_letter_shadow: int = 0
@export var inquisitor_arrival_shadow: int = 0
@export var pairs_normal: int = 0
@export var pairs_delayed: int = 0
@export var delayed_arrival_days: int = 0
@export var curfew_shadow: int = 0
@export var room_break_in_min_shadow: int = 0
@export var room_break_in_after_s: float = 0.0
@export var room_break_in_chance: Array[float] = []  # per Shadow from room_break_in_min_shadow
@export var room_break_in_major_bonus: float = 0.0
