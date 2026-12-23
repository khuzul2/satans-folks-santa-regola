class_name ExactWound
extends RefCounted
## One wound of the exact cuts, stored in the REST space of its body's mesh (mesh space before skinning), so that it stays
## on the skin however the body moves. Written by ExactBody, drawn by ExactWounds.
## GASH: `points` run along one line. STAB: each point is a puncture of its own (one per tine). CRUSH: one point, the middle.
## SEEP: no opening; blood soaks and runs from the points (round the rim of a stump).

enum Kind { GASH, STAB, CRUSH, SEEP }

var kind: Kind = Kind.GASH
var points: PackedVector3Array = PackedVector3Array()    # 1..8 points on the skin, metres
var normals: PackedVector3Array = PackedVector3Array()   # outward rest-space skin normal at each point
var half_width_m: float = 0.008                          # GASH: opening at its widest; STAB: radius; CRUSH: patch radius
var depth: float = 0.5                                   # 0..1: 0 a scratch, 1 to the bone
var soak_scale: float = 1.0                              # x the soaked margin and the runs (small on a face)
var bone: int = -1                                       # skeleton bone with the most weight at the middle: used for gravity
var age_s: float = 0.0
