class_name RagdollJoint
extends Resource
## One joint of the death ragdoll (content/rules/ragdoll.tres), measured from the REST pose of the bones, never from the pose at death.
## Flex is positive the natural way (knee back, elbow and everything else forward), side bends across it, twist turns about the bone.

@export var bone: StringName = &""
@export var parent: StringName = &""
@export var hinge: bool = false                 # a knee or an elbow: flex only
@export var flex_min_deg: float = 0.0
@export var flex_max_deg: float = 140.0
@export var side_min_deg: float = 0.0           # for a left upper arm: the right one is mirrored
@export var side_max_deg: float = 0.0
@export var twist_deg: float = 0.0              # +-
@export var muscle_nm: float = 10.0             # what holds the joint at the moment of death
@export var muscle_s: float = 0.4               # ...and how long it takes to give way
@export var slack_nm: float = 1.0               # the friction left afterwards
