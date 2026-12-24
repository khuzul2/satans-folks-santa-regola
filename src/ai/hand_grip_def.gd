class_name HandGripDef
extends Resource
## How an actor's hand holds a shaft (P3-44 the torch, P3-50 a weapon): the joints of a closed hand, the place of the thing in it, and how far
## the arm goes to keep it upright (a weapon: not at all, the arm and its blows are the clip's). Only bone names and rest poses are used, never a mesh: every body on the 65-bone rig closes its hand the same way.

@export var id: StringName
@export var hand_bone: StringName = &"hand_l"
@export var fore_bone: StringName = &"lowerarm_l"
@export var upper_bone: StringName = &"upperarm_l"
@export var finger_deg: Dictionary[StringName, Vector3] = {}   ## finger bone -> degrees turned from its rest pose, about its own axes (+X closes a finger)
@export var hand_shift: Vector3 = Vector3.ZERO                  ## the hand that is seen lies this far off its bones, in the frame of the hand bone (the struck elite's arm is longer than its skeleton): the fingers close about the knuckles there. `offset` counts from the bone all the same
@export var offset: Vector3 = Vector3.ZERO                      ## of the held thing, in the frame of the hand bone (Y to the fingers, X out of a left palm and -X out of a right one, Z to the thumb)
@export var rotation_deg: Vector3 = Vector3.ZERO
@export var scale: float = 1.0
@export var shaft_axis: Vector3 = Vector3(0.0, 0.0, 1.0)        ## the shaft in the frame of the hand bone, toward its burning end
@export var wrist_deg: Vector3 = Vector3.ZERO                   ## the hand is turned this far from the clip's wrist, about its own axes, while it holds the thing (-X toward the little finger)
@export_group("Held upright")
@export var raises_arm: bool = true                             ## false: nothing of the below, only the hand is posed
@export var lean_deg: float = 12.0                              ## the shaft is wanted this far off the vertical, away from the carrier's face
@export var lean_out_deg: float = 18.0                          ## ...and this far to the side of the hand
@export var elbow_max_deg: float = 80.0                        ## the elbow is never bent further than this (a clip that bends it more is opened: the flame stays under a hat's brim)...
@export var elbow_min_deg: float = 15.0                         ## ...nor opened further than this
@export var twist_max_deg: float = 80.0                         ## then the forearm turns the palm, up to this
@export var wrist_max_deg: float = 30.0                         ## what is left over is taken by the wrist, up to this
@export var flame_m: float = 0.38                               ## from the hand bone to the flame, along the shaft
@export var face_clear_m: float = 0.42                          ## the flame is wanted no nearer than this to the head's bone: the forearm swings out, the shaft leans away
@export var open_max_deg: float = 60.0                          ## the forearm swings out for that by this much at most
@export var turn_rate_deg: float = 420.0                        ## the arm follows no faster than this
