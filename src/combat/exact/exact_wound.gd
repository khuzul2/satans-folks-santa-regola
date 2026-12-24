class_name ExactWound
extends RefCounted
## One wound of the exact cuts, stored in the REST space of its body's mesh (mesh space before skinning), so that it stays
## on the skin however the body moves. Written by ExactBody, drawn by ExactWounds.
## GASH: `points` run along one line. STAB: each point is a puncture of its own (one per tine). CRUSH: one point, the middle.
## SEEP: no opening; blood soaks and runs from the points (round the rim of a stump).

## CRUSH: the first point is the middle of the blow, the others are the punctures of the club's spikes.

enum Kind { GASH, STAB, CRUSH, SEEP }
enum Shape { TORN, WEDGE, SLIT }          # how a gash is shaped: a blade's sweep, an axe's chop, a thrust's clean slit

var kind: Kind = Kind.GASH
var points: PackedVector3Array = PackedVector3Array()    # 1..8 points on the skin, metres
var normals: PackedVector3Array = PackedVector3Array()   # outward rest-space skin normal at each point
var half_width_m: float = 0.008                          # GASH: opening at its widest; STAB: radius; CRUSH: patch radius
var depth: float = 0.5                                   # 0..1: 0 a scratch, 1 to the bone
var soak_scale: float = 1.0                              # x the soaked margin and the runs (small on a face)
var bone: int = -1                                       # skeleton bone with the most weight at the middle: used for gravity
var age_s: float = 0.0
var force: float = 0.0                                   # CRUSH: 0 a light blow .. 1 the heaviest
var mark: bool = false                                   # CRUSH: the skin is split (bone under it); STAB: a fork's tine
var shape: Shape = Shape.TORN                            # GASH only
var on_gear: bool = false                                # gear lying on the body takes it too (straps, mantles)
var way: Vector3 = Vector3.ZERO                          # a tine's hole: the rest direction it was pulled; a skull: the eye
var stretch: float = 1.0                                 # ... and how far it is drawn out along it
var cave: Vector3 = Vector3.ZERO                         # CRUSH: a skull caved in: the rest direction out of the hollow
var face: Plane = Plane()                                # ... and below this (rest) nothing is pushed: the face stays whole
