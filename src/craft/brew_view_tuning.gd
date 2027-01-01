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
@export var mortar_at: Vector3 = Vector3(-0.05, 0.0, 0.08)       ## where the grinding is done
@export var mortar_back_at: Vector3 = Vector3(-0.135, 0.0, -0.15) ## out of the way once it is empty
@export var coals_at: Vector3 = Vector3(0.11, 0.0, -0.055)
@export var seat_height: float = 0.108                      ## the pan over the coals, if the dish names no PanSeat
@export var vial_at: Vector3 = Vector3(-0.19, 0.0, -0.045)
@export var pot_at: Vector3 = Vector3(-0.265, 0.0, -0.10)
@export var lid_at: Vector3 = Vector3(0.105, 0.0, 0.080)   ## the pot's lid before it, from the pot: where the right hand reaches it
@export var pour_at: Vector3 = Vector3(-0.02, 0.0, 0.10)    ## where the left hand holds the vessel to pour into it...
@export var pour_vial_up: float = 0.022                     ## ...the vial a little off the board, for the fingers under it
@export var pocket_at: Vector3 = Vector3(0.02, -0.14, 0.46) ## and where it takes it when it is full: out of the picture, to the coat
@export var pestle_lie_at: Vector3 = Vector3(0.125, 0.018, 0.19)  ## its foot when it is laid down...
@export var pestle_lie_along: Vector3 = Vector3(0.5, 0.03, -0.87) ## ...and which way its handle lies
@export var pot_outputs: Array[StringName] = []             ## what is poured into the pot and not into the vial
@export var tints: Dictionary[StringName, Color] = {}       ## output id -> the colour of what is in the mortar, pan and vessel
@export var brought: Dictionary[StringName, String] = {}    ## input id -> the scene of what the hand brings to the mortar
@export var brought_scale: Dictionary[StringName, float] = {}
@export var pan_base_fill: float = 0.52                     ## the water and wine that wait in the pan
@export var pan_base_tint: Color = Color(0.20, 0.17, 0.11)
@export var pan_value: float = 0.42                         ## how light the brew is in the pan, how much of its own colour it keeps
@export var pan_hue_keep: float = 0.85
@export var wine_tint: Color = Color(0.26, 0.05, 0.06)
@export var vial_value: float = 0.62                        ## of the liquid seen through the vial's glass: how light, how much of its own colour
@export var vial_hue_keep: float = 0.95
@export var stream_m: float = 0.0021                        ## radius of what runs from the lip
@export var stream_value: float = 0.55
@export var lip_runs_at: Vector3 = Vector3(-0.002, 0.0015, 0.0)  ## where it leaves the pan, from the pan's Lip
@export var steam_strength: float = 0.55
@export var glow_late_s: float = 0.32                       ## the coals answer the breath so much later...
@export var glow_sink_s: float = 0.7                        ## ...and lose it so slowly

@export_group("Hands")
@export var shoulders_at: Vector3 = Vector3(0.02, 0.27, 0.47)    ## between the shoulders once leant over: behind and below the eye
@export var reach_lean: Vector3 = Vector3(0.03, 0.02, -0.07)     ## the shoulders go so far over the board after a hand that reaches
@export var arm_scale: float = 0.92                          ## of CombatFeel.arms_scale: at true length the sleeves fill the picture
@export var pole_close: Vector3 = Vector3(0.45, -0.85, 0.30) ## ...when it closes the vessel before him: low, the forearm from below
@export var pole_right: Vector3 = Vector3(0.90, -0.40, 0.15) ## where the right elbow points, the shoulders' frame (the left mirrored): out, off the work
@export var pestle_back: Vector3 = Vector3(1.0, 0.0, -0.35)  ## out of the back of the fist on the pestle
@export var pestle_stand_lean: Vector3 = Vector3(0.10, 0.0, 0.14) ## the pestle never stands quite upright
@export var pestle_circle_m: float = 0.019                   ## of its foot in the bowl
@export var pestle_swing_m: float = 0.036                    ## of its top
@export var pestle_lift_m: float = 0.038
@export var pestle_follow: float = 9.0                       ## how fast it takes up the player's circles (per second, eased)
@export var pestle_full_speed: float = 6.0                   ## radians a second that are full circling
@export var bowl_rise: float = 16.0                          ## the bowl's wall: height per square metre of the way out
@export var mortar_hold_yaw_deg: float = -28.0               ## the hands on the mortar are so much farther round it, the arms from the sides
@export var rest_hand_at: Vector3 = Vector3(-0.19, 0.030, 0.15)      ## left hand resting on the board
@export var idle_hand_at: Vector3 = Vector3(0.19, 0.030, 0.16)       ## right hand resting
@export var pot_radius: float = 0.034
@export var vial_grip_at: Vector3 = Vector3(0.0, 0.030, 0.0)           ## low: the scratched line stays over the fingers
@export var cork_in_at: Vector3 = Vector3(0.0, 0.001, 0.0)           ## the cork when it is in, from the mouth
@export var lid_on_at: Vector3 = Vector3(0.0, 0.002, 0.0)
@export var lid_pinch_at: Vector3 = Vector3(0.030, 0.008, 0.012)     ## where the fingers take the lid, its own frame
@export var empty_at: Vector3 = Vector3(-0.060, 0.140, 0.020)        ## the mortar over the pan while it is emptied: its hold, from the pan's middle
@export var empty_yaw_deg: float = 12.0
@export var empty_tip_deg: float = 88.0
@export var pan_swirl_m: float = 0.003
@export var seat_yaw_deg: float = 16.0                       ## the pan on the coals: its handle turned to where the wrist is straight
@export var pinch_loose_deg: float = 80.0                    ## a pinch may turn so far round what it holds
@export var pour_ready_deg: float = 6.0                      ## the pan over the vessel before it runs
@export var pour_from_deg: float = 21.0                      ## a full pan runs at this...
@export var pour_tip_deg: float = 34.0                       ## ...and at this when the vessel is filled to its line
@export var pour_yaw_deg: float = 40.0                       ## its handle goes a little away from him who pours
@export var lip_over_mouth: Vector3 = Vector3(0.004, 0.030, 0.0)

@export_group("Eye")
@export var eye_at: Vector3 = Vector3(0.0, 0.47, 0.30)
@export var eye_look_at: Vector3 = Vector3(0.0, 0.03, -0.01)
@export var look_grind: Vector3 = Vector3(-0.025, 0.0, 0.05)        ## it looks a little to the step's own place...
@export var look_empty: Vector3 = Vector3(0.03, 0.115, -0.055)
@export var look_heat: Vector3 = Vector3(0.05, 0.03, -0.03)
@export var look_pour: Vector3 = Vector3(0.015, 0.045, 0.08)
@export var eye_grind: Vector3 = Vector3(0.0, -0.02, 0.0)           ## ...and goes there itself: down to the vial, to see the line
@export var eye_empty: Vector3 = Vector3(0.0, 0.0, 0.075)
@export var eye_heat: Vector3 = Vector3(0.02, -0.05, -0.02)
@export var eye_pour: Vector3 = Vector3(-0.02, -0.17, 0.0)
@export var eye_follow: float = 3.2
@export var blow_lean: Vector3 = Vector3(0.03, -0.075, -0.06)       ## it bends to the coals to blow
@export var breath_in_s: float = 0.45
@export var breath_out_s: float = 0.8
@export var lean_s: float = 0.9
@export var return_s: float = 0.45
@export var leave_s: float = 0.26                            ## the hands are gone from the bench before the weapon comes back

@export_group("Light")
@export var lamp_at: Vector3 = Vector3(-0.56, 0.0, -0.27)    ## the lantern set down on the board
@export var lamp_yaw_deg: float = 35.0
@export var torch_at: Vector3 = Vector3(-0.75, 0.45, -0.15)  ## a torch has nothing to stand in: its light, beside the bench
@export var fill_color: Color = Color(1.0, 0.66, 0.4)
@export var fill_energy: float = 0.14
@export var fill_at: Vector3 = Vector3(-0.3, 0.42, 0.25)
@export var coals_light_energy: float = 0.9
@export var coals_light_range: float = 0.9
@export var coals_light_at: Vector3 = Vector3(0.0, 0.098, 0.0)      ## from the dish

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
@export var coals_hush: float = 0.35                        ## the coals' loop with no glow, 0..1
@export var pour_simmer_level: float = 0.4                  ## the simmer while the pan is poured, as a share
@export var loop_unit_m: float = 1.5                        ## of the looping sounds
@export var fill_range: float = 1.6                         ## of the light over the board
@export var push_give: Vector3 = Vector3(0.0, -0.006, -0.004)   ## the shoulders with the weight on the pestle
@export var eye_give: float = 0.6                           ## ...and their share of the eye's bending


## The pestle laid down on the board, bench frame.
func pestle_lie() -> Transform3D:
	return Transform3D(Basis(Quaternion(Vector3.UP, pestle_lie_along.normalized())), pestle_lie_at)
