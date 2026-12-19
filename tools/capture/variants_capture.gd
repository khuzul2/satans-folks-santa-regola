class_name VariantsCapture
extends GarmentCapture
## M2-N proof: every enemy body variant from four sides at noon and at night, a crowd of eight at 10 m (night and dusk), faces.
## python tools/gd.py capture variants_capture --out C:\dev\sfsr-review\m2n --mode=sides,crowd,face --ids=en_villager,en_villager_b,...

const CROWD_SIZE: int = 8
const DUSK_HOUR: float = 18.6


func _crowd() -> void:
	var full: Vector2i = viewport.size
	viewport.size = Vector2i(1280, 720)
	var clips: Array[StringName] = [&"Idle", &"Walk", &"Idle_Talking", &"Walk", &"Idle", &"Idle_FoldArms", &"Idle", &"Walk"]
	var subjects: Array[Node3D] = []
	for k: int in range(CROWD_SIZE):
		var s: Node3D = instance_subject(_path(_ids[(k * 3 + k / 4) % _ids.size()]))
		if s == null:
			continue
		s.position = Vector3(-6.0 + 1.7 * float(k) + 0.4 * sin(float(k) * 2.1), 0.0, -0.9 * float(k % 3))
		s.rotation_degrees = Vector3(0.0, 180.0 + 25.0 * sin(float(k)), 0.0)
		_pose(s, clips[k], 0.3 + 0.2 * float(k))
		subjects.append(s)
	var hours: Array[float] = [23.0, DUSK_HOUR]
	for h: float in hours:
		apply_hour(h)
		_lantern.visible = h > 22.0
		_lantern.omni_range = 9.0
		_lantern.global_position = Vector3(-1.0, 1.5, 3.0)
		point_camera(Vector3(0.0, 1.55, 10.0), Vector3(0.0, 1.0, 0.0), 40.0)
		await save_shot("crowd_10m_%s" % ("night" if h > 22.0 else "dusk"))
	_lantern.omni_range = 7.0
	for s: Node3D in subjects:
		s.queue_free()
	await get_tree().process_frame
	viewport.size = full
