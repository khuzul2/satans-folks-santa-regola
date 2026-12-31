class_name AmbushContext
extends RefCounted
## What AmbushRules is told about the player and the place (game-design.md 8.8). Plain values: the NightDirector fills them.

var xz: Vector2 = Vector2.ZERO
var region: StringName = &""          # AmbushRules.region_at(xz); empty = the rules work it out from xz
var last_type: StringName = &""       # the last wave of this night, never picked twice in a row
var bloody: bool = false              # blood on the player
var loud_s_ago: float = INF           # seconds since a noise heard beyond NightTuning.noise_loud_m
var cede_s_ago: float = INF           # seconds since a Cede or a ritual
var lit: bool = false                 # the player carries a lit light
var status: int = 0
var total_sin: int = 0
var sinned_here: bool = false         # a murder or a ritual within NightTuning.sin_place_m of the player
var trait_exposed: bool = false
var evidence_key: StringName = &""    # the body or murder that points to the player; empty = none
var cave_unsealed: bool = false
