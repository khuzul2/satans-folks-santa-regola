class_name BurialPair
extends Node3D
## Two villagers who carry one wrapped dead between them. Give it the bearer at the head, the one at the feet and the dead (`take`): from then on
## the dead goes where the bearers' clips have it (Lift, Carry, Lower, Swing of villager_burial.json, each as <act>_Head and <act>_Feet, played by
## you on both at the same moment) and their hands hold the linen. At the `release` of a swing it lets go and says so.
##
## Where the two stand is the business of whoever sets them: `place(act, end, frame)`. The frame of a pair: on the ground under the middle of the
## dead, -Z toward its head; the grave of a swing lies on +X; the frame of a lowering is that of the grave itself (GravePit's own).

signal released(dead: WrappedDead)

enum End { HEAD, FEET }

const ACTS: Array[StringName] = [&"Lift", &"Carry", &"Lower", &"Swing"]
## Where the bearer at the head and the one at the feet stand in the pair's frame...
const HEAD_AT: Dictionary[StringName, Vector3] = {&"Lift": Vector3(0.0, 0.0, -0.95), &"Carry": Vector3(0.0, 0.0, -0.95), &"Swing": Vector3(0.0, 0.0, -0.95), &"Lower": Vector3(-0.5, 0.0, -1.45)}
const FEET_AT: Dictionary[StringName, Vector3] = {&"Lift": Vector3(0.0, 0.0, 1.02), &"Carry": Vector3(0.0, 0.0, 1.02), &"Swing": Vector3(0.0, 0.0, 1.02), &"Lower": Vector3(-0.5, 0.0, 1.45)}
## ...and whether the one at the feet looks at the other (true) or goes ahead with his back to him.
const FACING: Dictionary[StringName, bool] = {&"Lift": false, &"Carry": false, &"Swing": false, &"Lower": true}
const CARRIED_M: float = 0.82                            # the dead over the ground while it is carried

var head: Node3D
var feet: Node3D
var dead: WrappedDead


static func clip_of(act: StringName, end: End) -> StringName:
	return StringName("%s_%s" % [act, "Head" if end == End.HEAD else "Feet"])


## Where a bearer's CombatActor stands (his -Z is where he looks) when the pair's frame is `frame`.
static func place(act: StringName, end: End, frame: Transform3D) -> Transform3D:
	var at: Vector3 = HEAD_AT[act] if end == End.HEAD else FEET_AT[act]
	var turned: bool = end == End.HEAD or not FACING[act]          # he looks along +Z of the frame
	return frame * Transform3D(Basis(Vector3.UP, PI) if turned else Basis.IDENTITY, at)


func take(head_bearer: Node3D, feet_bearer: Node3D, wrapped: WrappedDead) -> void:
	head = head_bearer
	feet = feet_bearer
	dead = wrapped


## The bearers' hands are their own again; the dead stays where it is.
func let_go() -> void:
	head = null
	feet = null
	dead = null


func _process(_delta: float) -> void:
	if head == null or feet == null or dead == null:
		return
	var way: Vector3 = feet.global_position - head.global_position
	way.y = 0.0
	if way.length() < 0.01:
		return
	way = way.normalized()
	var mid: Vector3 = head.global_position.lerp(feet.global_position, 0.95 / 1.97) + Vector3.UP * CARRIED_M
	dead.global_transform = Transform3D(Basis(Vector3.UP.cross(way), Vector3.UP, way), mid)
	dead.sag = 1.0
