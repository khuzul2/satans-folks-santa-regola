class_name CaptureLight
extends RefCounted
## Light for captures: the real WorldEnvironmentController (scenes/world/environment.tscn), pinned
## to a chosen hour with the Clock held, no cross-fades (art-direction.md 2.2, architecture.md 8.3).

const ENVIRONMENT_SCENE: String = "res://scenes/world/environment.tscn"
const HOLD_REASON: StringName = &"capture"


## Instances the environment under `parent` (a viewport) and returns its controller.
static func install(parent: Node, fog_on: bool, weather: int, grade: int) -> WorldEnvironmentController:
	var packed: PackedScene = load(ENVIRONMENT_SCENE) as PackedScene
	var root: WorldEnvironmentController = packed.instantiate() as WorldEnvironmentController
	root.fog_on = fog_on
	parent.add_child(root)
	root.force_state(weather, grade)
	Clock.hold(HOLD_REASON, true)
	return root


## Sets the in-game hour through the Clock and renders the light for it at once.
static func apply(controller: WorldEnvironmentController, hour: float) -> void:
	Clock.set_hour(hour)
	controller.apply_hour(Clock.now_hours(), 0.0)
	controller.snap()


static func release() -> void:
	Clock.hold(HOLD_REASON, false)
