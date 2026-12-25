class_name PaleDetailTuning
extends Resource
## LOOK-9: the numbers every pale detail shares (content/light/pale_detail_tuning.tres). Which part of which enemy, and how strongly, is on
## its ArchetypeDef.

@export var pale_color: Color = Color(0.23, 0.253, 0.282, 1.0)     # cold grey, unlit: the tone the part takes where it faces the sky
@export var form_floor: float = 0.3                             # share of it left on the side turned away
@export var dark_color: Color = Color(0.025, 0.028, 0.035, 1.0)  # what a body with `pale_body_dim` goes toward
@export var sky_up_share: float = 1.0                           # the light's direction: toward the moon plus this much straight up
@export var softness: float = 0.3                               # soft edge of the sphere mask, as a share of its radius
@export_group("Night")
@export var dusk_start_h: float = 18.6                          # nothing before this hour...
@export var dusk_full_h: float = 20.0                           # ...full from this one
@export var dawn_start_h: float = 4.8
@export var dawn_end_h: float = 6.0
@export_group("Lamp light")
@export var lamp_full_frac: float = 0.55                        # nearer a light than this share of its range: gone (the lamp shows the body)
@export var lamp_none_frac: float = 0.85                        # farther than this share: whole
@export var fade_per_s: float = 4.0                             # how fast the level follows (a lamp lit or doused)
@export var dim_per_s: float = 8.0                              # how fast a darkened body gets its look back when it winds up
