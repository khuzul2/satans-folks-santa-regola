class_name SpadeHeld
extends Node3D
## A wooden spade with an iron shoe. As a child of a villager's CombatActor (or with `animator` and `skeleton` set before it is added) it is in his
## hands: in the clips of villager_burial.json it goes where they say and both arms reach for it, in any other clip his right hand carries it.
## Anywhere else it lies on the ground along Z, or stands stuck in the earth (`rest`) with its origin where the blade goes in.

enum Rest { LYING, STUCK }

const HAND: StringName = &"hand_r"
const CARRIED_AT: Vector3 = Vector3(0.0, 0.09, 0.03)     # on the hand's bone, in its units

@export var rest: Rest = Rest.LYING:
	set(value):
		rest = value
		_lay()

var animator: ActorAnimator
var skeleton: Skeleton3D

var _hung: Array[Node] = []

@onready var mesh: Node3D = $Mesh


func _ready() -> void:
	var actor: CombatActor = get_parent() as CombatActor
	if actor != null:
		animator = actor.animator
		skeleton = actor.skeleton
	if skeleton == null or skeleton.find_bone(HAND) < 0:
		_lay()
		return
	var mount: BoneAttachment3D = BoneAttachment3D.new()
	mount.name = "SpadeMount"
	skeleton.add_child(mount)
	mount.bone_name = HAND
	remove_child(mesh)
	mount.add_child(mesh)
	mesh.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), CARRIED_AT)
	_hung.append(mount)


## What was hung on his skeleton goes with it.
func _notification(what: int) -> void:
	if what != NOTIFICATION_UNPARENTED:
		return
	for hung: Node in _hung:
		if is_instance_valid(hung):
			hung.queue_free()
	_hung.clear()


func _lay() -> void:
	if not is_node_ready() or not _hung.is_empty():
		return
	if rest == Rest.LYING:
		mesh.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.03, 0.4))
	else:
		mesh.transform = Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0.0, 0.0, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.92, 0.0))
