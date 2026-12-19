extends Node
## PM1-R2-V: camera tour of the REAL game (scenes/main.tscn, streamed world, grass, weather) with per-layer cost.
## `python tools/gd.py capture r2v_tour --out <dir> --cameras=res://tools/world/cams/r2v_cams.json [--layers=grass,dress,far,veg_near,veg_lods,veg_bb,shadows] [--only=a,b] [--noshots]`
## Each camera: the player is put on the ground below it (so the streamer loads the right chunks), a free camera takes the view,
## the HUD is hidden. Prints "[LAYER] cam=.. off=none|<layer> gpu=.. draws=.. prims=.." (GPU ms averaged over 30 frames, draws and
## primitives: the peak of those frames, shadow passes included) and saves <cam>.png for the unswitched view.
## `gpu` is trustworthy only relative to the other rows of the same run (background window, shared GPU); draws and prims are exact.

const MAIN: String = "res://scenes/main.tscn"
const SETTLE_FRAMES: int = 60
const MEASURE: int = 36

var _out: String = ""
var _cams_path: String = ""
var _layers: PackedStringArray = PackedStringArray()
var _only: PackedStringArray = PackedStringArray()
var _shots: bool = true
var _main: GameMain
var _cam: Camera3D


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--cameras="):
			_cams_path = a.substr(10)
		elif a.begins_with("--layers="):
			_layers = a.substr(9).split(",", false)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",", false)
		elif a == "--noshots":
			_shots = false
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	add_child(_main)
	while not _main.is_ready_to_play:
		await get_tree().process_frame
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for layer: Node in _main.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	add_child(_cam)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_cams_path))
	var cams: Array = parsed
	var rows: Array[Dictionary] = []
	for entry: Variant in cams:
		var c: Dictionary = entry
		var label: String = JsonUtil.get_string(c, "name")
		if not _only.is_empty() and not _only.has(label):
			continue
		Clock.set_hour(JsonUtil.get_float(c, "hour", 12.0))
		Clock.debug_set_weather(Enums.Weather.CLEAR)
		env.force_state(Enums.Weather.CLEAR, 0)
		var pos: Array = JsonUtil.get_array(c, "position")
		var look: Array = JsonUtil.get_array(c, "look_at")
		var eye: Vector3 = Vector3(JsonUtil.to_float(pos[0]), JsonUtil.to_float(pos[1]), JsonUtil.to_float(pos[2]))
		var target: Vector3 = Vector3(JsonUtil.to_float(look[0]), JsonUtil.to_float(look[1]), JsonUtil.to_float(look[2]))
		await _teleport(eye)
		_cam.fov = JsonUtil.get_float(c, "fov", 70.0)
		_cam.global_position = eye
		_cam.look_at(target, Vector3.UP)
		_cam.current = true
		await _frames(SETTLE_FRAMES)
		env.snap()
		for gn: Node in _all(get_tree().root):
			var gfield: GrassField = gn as GrassField
			if gfield != null:
				gfield.update_cells(Vector2(eye.x, eye.z), true)
		await _frames(10)
		var base: Dictionary = await _sample()
		if _shots:
			var img: Image = get_viewport().get_texture().get_image()
			img.save_png("%s/%s.png" % [_out, label])
		_print(label, "none", base)
		_print_grass_tris(label)
		rows.append({"cam": label, "off": "none", "gpu": base["gpu"], "draws": base["draws"], "prims": base["prims"]})
		for layer: String in _layers:
			var undo: Array = _switch(layer)
			await _frames(8)
			var s: Dictionary = await _sample()
			_print(label, layer, s)
			rows.append({"cam": label, "off": layer, "gpu": s["gpu"], "draws": s["draws"], "prims": s["prims"]})
			_restore(undo)
	var f: FileAccess = FileAccess.open("%s/layers.json" % _out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows": rows}, "  "))
	f.close()
	print("[CAPTURE] done shots=%d" % cams.size())
	get_tree().quit()


func _print(label: String, off: String, s: Dictionary) -> void:
	print("[LAYER] cam=%s off=%s gpu=%.2f draws=%d prims=%d" % [label, off, s["gpu"], s["draws"], s["prims"]])


func _sample() -> Dictionary:
	var rid: RID = get_viewport().get_viewport_rid()
	var gpu: float = 0.0
	var draws: int = 0
	var prims: int = 0
	for i: int in range(MEASURE):
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		# the shadow cascades are not all redrawn every frame: the peak over the window is what the walk would see
		draws = maxi(draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims = maxi(prims, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	return {"gpu": gpu / float(MEASURE), "draws": draws, "prims": prims}


func _teleport(eye: Vector3) -> void:
	var gy: float = _main.ground_y(eye.x, eye.z)
	_main.player.global_position = Vector3(eye.x, gy + 0.3, eye.z)
	var s: WorldStreamer = _main.streamer
	for i: int in range(600):
		if s.is_settled():
			break
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _restore(undo: Array) -> void:
	for u: Variant in undo:
		var a: Array = u
		var n: Node = a[0]
		if not is_instance_valid(n):
			continue
		if a[1] is bool:
			var b: bool = a[1]
			(n as Node3D).visible = b
		else:
			var c: int = a[1]
			(n as GeometryInstance3D).cast_shadow = c as GeometryInstance3D.ShadowCastingSetting


func _switch(layer: String) -> Array:
	var undo: Array = []
	for n: Node in _all(get_tree().root):
		var mm: MultiMeshInstance3D = n as MultiMeshInstance3D
		var hide_it: bool = false
		match layer:
			"grass":
				hide_it = n is GrassField
			"mine":
				hide_it = n is GrassField or n is DressingField or n is FarForest or (mm != null and _under_class(n, VegetationField))
			"dress":
				hide_it = n is DressingField
			"far":
				hide_it = n is FarForest
			"veg_near":
				hide_it = mm != null and _under_class(n, VegetationField) and not _under_name(n, "Coarse")
			"veg_lods":
				hide_it = mm != null and _under_name(n, "Coarse") and not ("_L3_" in str(n.name))
			"veg_bb":
				hide_it = mm != null and _under_name(n, "Coarse") and ("_L3_" in str(n.name))
			"shadows":
				var gi: GeometryInstance3D = n as GeometryInstance3D
				if gi != null and (_under_class(n, VegetationField) or _under_class(n, DressingField)) and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					undo.append([n, int(gi.cast_shadow)])
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if hide_it and n is Node3D:
			var n3: Node3D = n
			if n3.visible:
				undo.append([n, true])
				n3.visible = false
	return undo


static func _all(node: Node) -> Array[Node]:
	var out: Array[Node] = [node]
	for c: Node in node.get_children():
		out.append_array(_all(c))
	return out


static func _under_class(n: Node, cls: Variant) -> bool:
	var p: Node = n.get_parent()
	while p != null:
		if is_instance_of(p, cls):
			return true
		p = p.get_parent()
	return false


static func _under_name(n: Node, nm: String) -> bool:
	var p: Node = n.get_parent()
	while p != null:
		if str(p.name) == nm:
			return true
		p = p.get_parent()
	return false


## Triangles the grass field submits in front of the camera, per level (cells inside the camera frustum are not tested; this is
## the upper bound of every shown cell).
func _print_grass_tris(label: String) -> void:
	var per: Dictionary = {}
	for n: Node in _all(get_tree().root):
		var gf: GrassField = n as GrassField
		if gf == null:
			continue
		for c: Node in gf.get_children():
			var mmi: MultiMeshInstance3D = c as MultiMeshInstance3D
			if mmi == null or not mmi.visible or mmi.multimesh == null or mmi.multimesh.mesh == null:
				continue
			var mesh: Mesh = mmi.multimesh.mesh
			var tris: int = int(mesh.get_faces().size() / 3)
			var key: String = str(mmi.name).get_slice("_", 0)
			var prev: int = per[key] if per.has(key) else 0
			per[key] = prev + tris * mmi.multimesh.instance_count
	print("[GRASS] cam=%s tris_by_level=%s" % [label, JSON.stringify(per)])
