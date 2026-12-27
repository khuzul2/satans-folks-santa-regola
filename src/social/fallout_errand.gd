class_name FalloutErrand
extends RefCounted
## What the body of an Obsessed person does while FalloutObsession has it: walk to a point, stand, look. Nothing else
## (game-design.md 4: words, looks and standing about only). VillagerBrain.errand: `step` each tick the routine is paused.

var goal: Vector3 = Vector3.ZERO
var stop_m: float = 0.0
var look_at: Node3D = null


func step(actor: CombatActor, delta: float) -> void:
	var to: Vector3 = goal - actor.global_position
	to.y = 0.0
	if to.length() <= stop_m:
		actor.holds_place = true
		if is_instance_valid(look_at):
			actor.turn_toward(look_at.global_position, delta)
		actor.play(&"idle")
		return
	actor.holds_place = false
	actor.go_to(goal, actor.archetype.walk_speed)
	actor.turn_toward(actor.global_position + actor.velocity if actor.horizontal_speed() > 0.3 else goal, delta)
	actor.play_locomotion()


func arrived(actor: CombatActor) -> bool:
	return Vector2(goal.x - actor.global_position.x, goal.z - actor.global_position.z).length() <= stop_m
