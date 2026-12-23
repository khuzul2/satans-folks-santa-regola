class_name ExactWound
extends RefCounted
## One gash of the exact-cuts trial: a line along the skin of a body, stored in the REST space of its mesh (mesh space before
## skinning), so that it stays on the skin however the body moves. Written by ExactBody, drawn by ExactWounds.

var points: PackedVector3Array = PackedVector3Array()    # 2..8 points of the gash along the skin, metres
var normals: PackedVector3Array = PackedVector3Array()   # outward rest-space skin normal at each point
var half_width_m: float = 0.008                          # opening at its widest, 0.004..0.02; tapers to 0 at both ends
var depth: float = 0.5                                   # 0..1: 0 a scratch, 1 to the bone
var bone: int = -1                                       # skeleton bone with the most weight at the middle: used for gravity
var age_s: float = 0.0
