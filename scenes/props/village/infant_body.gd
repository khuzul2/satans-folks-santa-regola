class_name InfantBody
extends Node3D
## The infant as it is seen: the detailed mesh near the camera, its light sibling from as far as a villager shows theirs (BodyDistanceTuning),
## with the same reserve between the two. Its origin is under the middle of the bundle, the head at -Z, the face up.

var _tuning: BodyDistanceTuning = BodyDistanceTuning.load_default()
var _wait_s: float = 0.0

@onready var near: Node3D = $Near
@onready var light: Node3D = $Light


func _ready() -> void:
	look()


func _process(delta: float) -> void:
	_wait_s -= delta
	if _wait_s <= 0.0:
		_wait_s = _tuning.check_s
		look()


## Shows the mesh that suits where the camera is now.
func look() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		look_from(camera.global_position.distance_to(global_position))


func look_from(distance_m: float) -> void:
	var far: bool = distance_m > _tuning.light_from_m or (light.visible and distance_m >= _tuning.detailed_under_m)
	near.visible = not far
	light.visible = far
