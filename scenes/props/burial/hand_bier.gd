class_name HandBier
extends Node3D
## A hand bier: two poles and slats on four short feet. Origin on the ground under its middle, along Z. Up to four wrapped dead lie on it, two
## by two; `place_of(i)` says where the i-th (from 0, the lowest first) lies: lift them off in the other order.

const ROOM: int = 4


func place_of(i: int) -> Transform3D:
	return (get_node("Dead%d" % (clampi(i, 0, ROOM - 1) + 1)) as Marker3D).transform
