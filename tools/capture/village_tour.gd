class_name VillageTour
extends CaptureRunner
## Camera tour through the real static slice world (M1-10). Args: --cameras=res://list.json
## [--scene=res://scenes/world/slice_world_static.tscn] [--warmup=N].
## Camera entry: {name, hour, fov?, pos:[x,y,z], look:[x,y,z], poi?: "poi_x"}.
## Without poi, x and z are world metres and y is metres above the terrain there. With poi, the three
## numbers are in the frame of that place (x right, z towards the door, origin = POI centre, turned by its
## yaw) and y is metres above the place's ground.

var _cameras: Array[Dictionary] = []
var _field: HeightField
var _pois: Dictionary = {}


func _build_scene() -> void:
	_field = HeightField.load_default()
	var scene_path: String = arg("scene", "res://scenes/world/slice_world_static.tscn")
	if instance_subject(scene_path) == null:
		return
	var text: String = FileAccess.get_file_as_string("res://content_src/world/pois.json")
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		var root_dict: Dictionary = parsed
		for entry: Variant in JsonUtil.get_array(root_dict, "pois"):
			if entry is Dictionary:
				var poi: Dictionary = entry
				_pois[JsonUtil.get_string(poi, "id")] = poi
	var path: String = arg("cameras", "")
	if not FileAccess.file_exists(path):
		fail("camera list not found: " + path)
		return
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if list is Array:
		var array: Array = list
		for item: Variant in array:
			if item is Dictionary:
				var d: Dictionary = item
				_cameras.append(d)


static func _vec(v: Variant) -> Vector3:
	if v is Array:
		var a: Array = v
		if a.size() == 3:
			var x: float = a[0]
			var y: float = a[1]
			var z: float = a[2]
			return Vector3(x, y, z)
	return Vector3.ZERO


func _to_world(entry: Dictionary, key: String) -> Vector3:
	var local: Vector3 = _vec(entry.get(key))
	var poi_id: String = JsonUtil.get_string(entry, "poi")
	if poi_id != "" and _pois.has(poi_id):
		var poi: Dictionary = _pois[poi_id]
		var cx: float = JsonUtil.get_float(poi, "x")
		var cz: float = JsonUtil.get_float(poi, "z")
		var yaw: float = deg_to_rad(JsonUtil.get_float(poi, "yaw"))
		var turned: Vector3 = Basis(Vector3.UP, yaw) * Vector3(local.x, 0.0, local.z)
		var wx: float = cx + turned.x
		var wz: float = cz + turned.z
		return Vector3(wx, _field.height_at(cx, cz) + local.y, wz)
	return Vector3(local.x, _field.height_at(local.x, local.z) + local.y, local.z)


func _run_shots() -> void:
	for cam: Dictionary in _cameras:
		var label: String = JsonUtil.get_string(cam, "name")
		apply_hour(JsonUtil.get_float(cam, "hour"))
		var fov: float = JsonUtil.get_float(cam, "fov")
		point_camera(_to_world(cam, "pos"), _to_world(cam, "look"), fov if fov > 0.0 else 70.0)
		camera.far = 700.0
		await save_shot("village_" + label)
