class_name HitZone
extends Area3D
## A hit-zone capsule on a body (architecture.md 6.1): head, torso, arm, leg or shield. It is only a shape on the
## `hurtbox` layer that says which body part was touched; the node that owns the body answers the blow.
##
## The receiver (the nearest ancestor, or `receiver_path`) implements:
##   defender_state() -> DefenderState             a value copy of the defender for CombatRules.resolve
##   apply_hit(info: HitInfo, result: HitResult)   takes the answer: health, stagger, reaction, logging
## and optionally  is_behind(from: Vector3) -> bool  (the blow came from behind and the target is not alerted).

@export var part: Enums.BodyPart = Enums.BodyPart.TORSO
@export var surface: StringName = &"flesh"          # material for the impact cue: flesh, wood, stone, metal
@export var receiver_path: NodePath


func _ready() -> void:
	collision_layer = Layers.HURTBOX
	collision_mask = 0
	monitoring = false
	monitorable = true
	add_to_group(&"hit_zone")


## Null too while the body is protected (a child, CombatActor.is_protected): swings, shots, shoves and fire then pass as if
## they had met nobody. Asked at every meeting, so the setting holds at once.
func receiver() -> Node:
	var found: Node = null
	if not receiver_path.is_empty():
		found = get_node_or_null(receiver_path)
	else:
		var n: Node = get_parent()
		while n != null and found == null:
			if n.has_method(&"apply_hit"):
				found = n
			n = n.get_parent()
	if found != null and found.has_method(&"is_protected") and found.call(&"is_protected") == true:
		return null
	return found
