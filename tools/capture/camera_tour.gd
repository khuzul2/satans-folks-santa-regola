extends CaptureRunner
## Camera tour. Args: --scene=res://world.tscn (default: built-in hamlet), --cameras=res://list.json
## (array of {name, position:[x,y,z], look_at:[x,y,z], hour, fov?, far?, snow?}; default: built-in list). far: metres
## (400 unless given; the valley walls need 4000, as the player's camera has). snow: a Shadow level for the snow line alone.

var _cameras: Array[Dictionary] = []


func _build_scene() -> void:
	var scene_path: String = arg("scene", "")
	if scene_path != "":
		if instance_subject(scene_path) == null:
			return
	else:
		CaptureDemo.hamlet(world_root)
	if args.has("day"):
		AllSoulsCandles.make(world_root)        # LORE-5: the candles for the dead, as GameMain stands them
	var cams_path: String = arg("cameras", "")
	if cams_path == "":
		_cameras = CaptureDemo.demo_cameras()
	else:
		_load_cameras(cams_path)


func _load_cameras(path: String) -> void:
	if not FileAccess.file_exists(path):
		fail("camera list not found: " + path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Array):
		fail("camera list is not a JSON array: " + path)
		return
	var list: Array = parsed
	for entry: Variant in list:
		if entry is Dictionary:
			var d: Dictionary = entry
			_cameras.append(d)


static func _vec(v: Variant, fallback: Vector3) -> Vector3:
	if v is Array:
		var a: Array = v
		if a.size() == 3:
			return Vector3(_num(a[0], 0.0), _num(a[1], 0.0), _num(a[2], 0.0))
	return fallback


static func _num(v: Variant, fallback: float) -> float:
	if v is float or v is int:
		return v
	return fallback


func _run_shots() -> void:
	for cam: Dictionary in _cameras:
		var label: String = cam.get("name", "cam")
		apply_hour(_num(cam.get("hour", 12.0), 12.0))
		point_camera(_vec(cam.get("position"), Vector3(0.0, 1.7, 10.0)), _vec(cam.get("look_at"), Vector3(0.0, 1.5, 0.0)),
				_num(cam.get("fov", 70.0), 70.0))
		camera.far = _num(cam.get("far", camera.far), camera.far)
		if cam.has("snow"):
			SnowLine.apply_level(roundi(_num(cam.get("snow"), 1.0)))
		await save_shot("tour_" + label)
