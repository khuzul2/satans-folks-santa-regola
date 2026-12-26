extends CaptureRunner
## Windows of the village from outside and inside (GLASS-1), without loading the whole game: single places under the real light.
##   python tools/gd.py capture window_look --out DIR [--only=a,b] [--size=1280x720]
## tools/capture/window_look.json: `views` as {name, scene, cam, look, fov, hours, weather}, positions in the frame of the place.

const CAMS: String = "res://tools/capture/window_look.json"
const SETTLE_FRAMES: int = 10


func _build_scene() -> void:
	CaptureDemo.ground(world_root, 150.0)


func _run_shots() -> void:
	var only: PackedStringArray = arg("only").split(",", false)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMS))
	var held: String = ""
	var place: Node3D = null
	for entry: Variant in JsonUtil.get_array(data, "views"):
		var view: Dictionary = entry
		var label: String = JsonUtil.get_string(view, "name")
		if not _wanted(label, only):
			continue
		var scene: String = JsonUtil.get_string(view, "scene")
		if scene != held:
			if place != null:
				world_root.remove_child(place)
				place.free()
			place = instance_subject(scene)
			held = scene
			if place == null:
				return
		point_camera(_at(view, "cam"), _at(view, "look"), JsonUtil.get_float(view, "fov", 60.0))
		for hour_value: Variant in JsonUtil.get_array(view, "hours"):
			apply_hour(JsonUtil.to_float(hour_value))
			for lamps: Node in place.find_children("*", "NightLights", true, false):
				(lamps as NightLights).set_process(false)
				(lamps as NightLights).apply((lamps as NightLights).level_at(hour))
			await _save("%s_h%02d" % [label, int(hour)])


static func _wanted(label: String, only: PackedStringArray) -> bool:
	for start: String in only:
		if label.begins_with(start):
			return true
	return only.is_empty()


static func _at(view: Dictionary, key: String) -> Vector3:
	var a: Array = JsonUtil.get_array(view, key)
	return Vector3(JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))


func _save(label: String) -> void:
	for i: int in range(SETTLE_FRAMES):
		await RenderingServer.frame_post_draw
	var path: String = out_dir.path_join(label + ".png")
	if viewport.get_texture().get_image().save_png(path) != OK:
		fail("could not save " + path)
	shots.append({"name": label, "gpu_ms": 0.0, "draw_calls": RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), "primitives": 0})
	print("[CAPTURE] shot %s draws=%d" % [label, shots[-1]["draw_calls"]])
