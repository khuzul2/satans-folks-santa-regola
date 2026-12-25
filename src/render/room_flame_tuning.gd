class_name RoomFlameTuning
extends Resource
## MOOD-3, one main flame per room (content/light/room_flames.tres). Lamps are named "<place scene>/<lamp name>" (the `_NN` the
## village builder appends is left out). Energies are what the lamp burns at night; by day every lamp keeps its authored value.

const PATH: String = "res://content/light/room_flames.tres"

@export var main: Dictionary[String, float] = {}     # the room's one flame: its night energy, with a slow flicker
@export var faint: Dictionary[String, float] = {}    # the others: a faint point. Never at or under `rule_energy`
## MOOD-12: lamps that are a faint point by day too, in a room whose one window lights it (never at or under `rule_energy`).
@export var day: Dictionary[String, float] = {}
@export var window_dusk_from: float = 18.0    # the hours over which those rooms go over to their night lamps
@export var window_dusk_full: float = 19.0
@export var day_color: Color = Color(0.75, 0.77, 0.8)   # ... and grey: that faint an amber reads red, which only blood may
## At night the fireplace's shadowless fill burns this share of the hearth's own energy: without shadows it would be
## brighter than the fireplace is by day.
@export var fireplace_night: float = 0.75
## A main lamp's night colour, where the authored one turns dull cloth and dim wood the red that only blood may have.
@export var color: Dictionary[String, Color] = {}
## A lamp above this energy counts as burning for the rules that read the lamps (AmbushLight): no lamp that did may go under it.
@export var rule_energy: float = 0.05
@export var faint_min_energy: float = 0.06
## The most a main flame's energy leaves its night value by (FlameMotion, MOOD-17).
@export var flicker_amount: float = 0.4
@export var fill_flicker_amount: float = 0.16  # the shadowless fills keep the shallow flicker: they light the whole room
## Small flame cards where a main flame has no fire of its own: "<place scene>/<lamp name>" -> position in the place's frame.
@export var flame_cards: Dictionary[String, Vector3] = {}
## A card's candle where the built holder is empty: the lamp's key -> the floor of the cup (CandleStub), place frame.
@export var stubs: Dictionary[String, Vector3] = {}
@export var stub_scale: float = 1.15
@export var flame_card_size: Vector2 = Vector2(0.035, 0.09)
@export var flame_card_intensity: float = 1.2
