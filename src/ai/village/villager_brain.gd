class_name VillagerBrain
extends HumanoidBrain
## A person of the village (M3-06, studio/village/plan.md): the day's routine while calm. The seam for reactions (M3-05) is `mood`.

var mood: RefCounted = null                 # M3-05: `tick(delta) -> bool`, true while a reaction owns the body; null = none
var routine_paused: bool = false            # set by whoever takes the body; `resume_routine` gives it back


func resume_routine() -> void:
	routine_paused = false
