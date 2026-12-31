class_name BrewViewTuning
extends Resource
## The look and feel of the bench (CR-2): content/rules/brew_view.tres. Places are metres in the bench's own frame (origin on the
## table's top at the middle of the work, +Z to whoever brews, +X to their right) unless said otherwise.

const PATH: String = "res://content/rules/brew_view.tres"

@export_group("Where the benches stand")
@export var inn_at: Vector3 = Vector3.ZERO          ## the rented room's bench, in poi_inn
@export var inn_yaw_deg: float = 180.0
@export var herbalist_at: Vector3 = Vector3.ZERO    ## the table of the herbalist's house, in poi_herbalist
@export var herbalist_yaw_deg: float = 90.0
@export var reach_size: Vector3 = Vector3(0.66, 0.34, 0.34)   ## what the eye's ray meets
@export var leaf_at: Vector3 = Vector3.ZERO         ## the stained leaf, in the inn bench's frame
@export var leaf_yaw_deg: float = 0.0
@export var leaf_reach_size: Vector3 = Vector3(0.22, 0.12, 0.28)

@export_group("The things")
@export var mortar_at: Vector3 = Vector3(0.14, 0.0, 0.02)
@export var coals_at: Vector3 = Vector3(-0.06, 0.0, -0.02)
@export var pan_yaw_deg: float = 40.0                        ## the pan's handle is turned to the right hand
@export var seat_height: float = 0.108                      ## the pan over the coals, if the dish names no PanSeat
@export var vial_at: Vector3 = Vector3(-0.23, 0.0, 0.05)
@export var pot_at: Vector3 = Vector3(-0.23, 0.0, -0.07)
@export var pour_at: Vector3 = Vector3(-0.1, 0.05, 0.11)    ## where the left hand brings the vessel to pour into it
@export var pot_outputs: Array[StringName] = []             ## what is poured into the pot and not into the vial
@export var tints: Dictionary[StringName, Color] = {}       ## output id -> the colour of what is in the mortar, pan and vessel

@export_group("Hands")
@export var shoulders_at: Vector3 = Vector3(0.03, 0.22, 0.54)    ## between the shoulders once leant over: behind and below the eye
@export var arm_scale: float = 0.86                          ## of CombatFeel.arms_scale: at true length the sleeves fill the picture
@export var pestle_grip_at: Vector3 = Vector3(0.04, 0.14, -0.03)   ## the fist on the pestle, from the mortar, if it names no Grip
@export var pestle_circle_m: float = 0.022
@export var pestle_lift_m: float = 0.045
@export var pestle_lean_deg: float = 14.0
@export var rim_hand_at: Vector3 = Vector3(-0.095, 0.075, 0.02)      ## left hand on the mortar, from the mortar
@export var rest_hand_at: Vector3 = Vector3(-0.16, 0.035, 0.16)      ## left hand resting on the board
@export var idle_hand_at: Vector3 = Vector3(0.18, 0.045, 0.17)       ## right hand resting
@export var handle_at: Vector3 = Vector3(0.0, 0.065, 0.215)          ## the fist on the pan's handle, from the pan, if it names no Handle
@export var lip_at: Vector3 = Vector3(-0.073, 0.045, 0.0)           ## the pan's lip on its left, from the pan, if it names no Lip
@export var mouth_at: Vector3 = Vector3(0.0, 0.096, 0.0)             ## the vessel's mouth, from the vessel, if it names no Mouth
@export var pour_tip_deg: float = 52.0
@export var vial_grip_at: Vector3 = Vector3(-0.022, 0.045, 0.0)
@export var hand_follow: float = 11.0                       ## how fast a hand goes to where it is wanted (per second, eased)
@export var off_hand_follow: float = 6.5                    ## the other one lags: the two never move as one

@export_group("Eye")
@export var eye_at: Vector3 = Vector3(0.0, 0.5, 0.42)
@export var eye_look_at: Vector3 = Vector3(0.02, 0.04, -0.02)
@export var lean_s: float = 0.9
@export var return_s: float = 0.45
@export var fill_color: Color = Color(1.0, 0.66, 0.4)
@export var fill_energy: float = 0.14
@export var fill_at: Vector3 = Vector3(-0.3, 0.42, 0.25)
@export var coals_light_energy: float = 0.35

@export_group("Input")
@export var stir_min_look: float = 0.004                    ## a smaller movement of mouse or stick is no part of a circle
@export var stir_max_turn: float = 2.2                      ## a sharper change of direction is a wiggle, not a circle
@export var step_back: float = 0.5                          ## the walking input backwards that leaves the bench
@export var far_m: float = 2.4                              ## moved this far from the bench by anything: it is over

@export_group("Words and sound")
@export var hint_s: float = 4.5
@export var made_s: float = 3.0
@export var grind_sound_turn: float = 2.6                   ## one scrape for so much of a circle
@export var grind_fine_from: float = 0.55                   ## the grist sounds fine from here
@export var simmer_from: float = 0.5                        ## the pan begins to be heard and to steam
