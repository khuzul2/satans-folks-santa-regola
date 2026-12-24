class_name InsideColours
extends Node
## MOOD-16: how far inside a building the camera is, 0 outside to 1 indoors. It follows the depth behind the walls and is
## eased in time, so neither the doorway nor standing on the threshold flickers. The controller grades with it; also it
## readies the blend tables before a door is reached.

const JUMP_M: float = 3.0        # a camera that moved farther in one frame was put there: no ease

var controller: WorldEnvironmentController
var tuning: InsideColourTuning
var _was_at: Vector3 = Vector3(INF, INF, INF)


func _ready() -> void:
	tuning = load(InsideColourTuning.PATH) as InsideColourTuning


## 0-1 from the depth behind the walls, over every volume.
static func target_at(point: Vector3, volumes: Array[Node], t: InsideColourTuning) -> float:
	var w: float = 0.0
	for n: Node in volumes:
		var v: InsideVolume = n as InsideVolume
		if v != null and v.is_inside_tree():
			w = maxf(w, clampf((v.depth(point) + t.before_m) / maxf(t.depth_m, 0.001), 0.0, 1.0))
	return w


static func eased(shown: float, target: float, delta: float, t: InsideColourTuning) -> float:
	return move_toward(shown, target, delta / maxf(t.blend_s, 0.001))


func _process(delta: float) -> void:
	if controller == null or controller.mood == null or controller.mood.strength <= 0.0:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	var volumes: Array[Node] = get_tree().get_nodes_in_group(InsideVolume.GROUP)
	var next: float = 0.0
	if camera == null or volumes.is_empty():
		next = eased(controller.inside_weight, 0.0, delta, tuning)     # nothing to be inside of: back to outdoors
	else:
		MoodGrade.warm(controller.hour(), controller.mood)
		var at: Vector3 = camera.global_position
		var target: float = target_at(at, volumes, tuning)
		next = target if at.distance_to(_was_at) > JUMP_M else eased(controller.inside_weight, target, delta, tuning)
		_was_at = at
	if not is_equal_approx(next, controller.inside_weight):
		controller.set_inside_weight(next)


func _exit_tree() -> void:
	MoodGrade.finish_jobs()
