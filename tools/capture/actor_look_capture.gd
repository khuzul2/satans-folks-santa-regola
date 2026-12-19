class_name ActorLookCapture
extends GarmentCapture
## M2-U proof: how people look under the lantern. Modes (`--mode=`): vill3 (every body at 3 m, night lantern and dusk; prints the torso
## median value and saturation of the displayed image), line15 (the bodies in a row at 15 m, night and dusk), watch15 (a watchman beside a
## villager at 15 m), face (faces close, night lantern), bones (prints rest positions of some bones).
## `python tools/gd.py capture actor_look_capture --out C:\dev\sfsr-review\m2u\after --mode=vill3,line15,watch15,face`

const NIGHT: float = 23.0
const DUSK: float = 18.6
const BODY_IDS: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman"]
var _measures: Array[Dictionary] = []


func _ready() -> void:
	size = Vector2i(1280, 720)
	super._ready()


func _build_scene() -> void:
	await super._build_scene()
	_lantern.light_energy = 6.0
	_lantern.omni_range = 10.0
	_lantern.omni_attenuation = 1.6
	_lantern.shadow_enabled = true
	if arg("ids", "") == "":
		_ids = BODY_IDS.duplicate()


func _actor_path(id: String) -> String:
	if id == "en_watchman":
		return "res://scenes/actors/en_watchman.tscn"
	return _path(id)


func _spawn(id: String, at: Vector3) -> Node3D:
	var s: Node3D = instance_subject(_actor_path(id))
	if s == null:
		return null
	s.position = at
	s.set_physics_process(false)            # the actor scenes carry a CharacterBody3D and an AI: no ground here, they would fall
	s.rotation_degrees = Vector3(0.0, 180.0 if id == "en_watchman" else 0.0, 0.0)   # the glb faces +Z, the actor scene turns it half round
	_pose(s, &"Idle", 0.4)
	return s


func _light_for(h: float, cam: Vector3) -> void:
	apply_hour(h)
	_lantern.visible = h > 20.0
	_lantern.global_position = cam + Vector3(-0.35, -0.15, -0.2)


## Median value and saturation (HSV, displayed image) of a box about the chest.
func _chest(img: Image, id: String, tag: String) -> void:
	var c: Vector2 = camera.unproject_position(Vector3(0.0, 1.22, 0.0))
	var half_x: float = 0.10 / 3.0 * float(size.y) / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	var half_y: float = half_x * 0.8
	var vals: Array[float] = []
	var sats: Array[float] = []
	for y: int in range(int(c.y - half_y), int(c.y + half_y)):
		for x: int in range(int(c.x - half_x), int(c.x + half_x)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var col: Color = img.get_pixel(x, y)
			vals.append(col.v)
			sats.append(col.s)
	vals.sort()
	sats.sort()
	if vals.is_empty():
		return
	var m: Dictionary = {"id": id, "tag": tag, "value": snappedf(vals[vals.size() / 2], 0.001), "sat": snappedf(sats[sats.size() / 2], 0.001)}
	_measures.append(m)
	print("[LOOK] %s %s value=%.3f sat=%.3f" % [id, tag, m["value"], m["sat"]])


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "vill3,line15,watch15,face").split(",")
	if "bones" in modes:
		_bones()
	if "vill3" in modes:
		await _vill3()
	if "line15" in modes:
		await _line15()
	if "watch15" in modes:
		await _watch15()
	if "face" in modes:
		await _face_close()
	if "watchman" in modes:
		await _watchman_views()
	if "guard" in modes:
		await _guard_views()
	if "wolf8" in modes:
		await _wolf8()
	extra_report["measures"] = _measures


func _bones() -> void:
	var s: Node3D = _spawn("en_watchman", Vector3.ZERO)
	var sk: Skeleton3D = s.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	print("[BONE] skeleton path %s" % s.get_path_to(sk))
	for b: String in ["pelvis", "spine_01", "thigh_l", "thigh_r", "hand_r", "hand_l"]:
		var i: int = sk.find_bone(b)
		print("[BONE] %s global_rest=%s" % [b, sk.get_bone_global_rest(i)])
	s.queue_free()


func _vill3() -> void:
	for id: String in _ids:
		var s: Node3D = _spawn(id, Vector3.ZERO)
		if s == null:
			continue
		for h: float in [NIGHT, DUSK]:
			var from: Vector3 = Vector3(0.0, 1.35, 3.0)
			_light_for(h, from)
			point_camera(from, Vector3(0.0, 1.0, 0.0), 35.0)
			var tag: String = "night" if h > 20.0 else "dusk"
			var img: Image = await capture_image("vill3m_%s_%s" % [id, tag])
			_chest(img, id, tag)
		s.queue_free()
		await get_tree().process_frame


func _line15() -> void:
	var subjects: Array[Node3D] = []
	for k: int in range(_ids.size()):
		var s: Node3D = _spawn(_ids[k], Vector3(-4.5 + 1.8 * float(k), 0.0, -15.0))
		if s != null:
			subjects.append(s)
	for h: float in [NIGHT, DUSK]:
		var from: Vector3 = Vector3(0.0, 1.6, 0.0)
		_light_for(h, from)
		point_camera(from, Vector3(0.0, 1.2, -15.0), 22.0)
		await save_shot("line15m_%s" % ("night" if h > 20.0 else "dusk"))
	for s: Node3D in subjects:
		s.queue_free()
	await get_tree().process_frame


func _watch15() -> void:
	var a: Node3D = _spawn("en_villager", Vector3(-0.8, 0.0, -15.0))
	var b: Node3D = _spawn("en_watchman", Vector3(0.8, 0.0, -15.0))
	for h: float in [NIGHT, DUSK]:
		var from: Vector3 = Vector3(0.0, 1.6, 0.0)
		_light_for(h, from)
		point_camera(from, Vector3(0.0, 1.1, -15.0), 12.0)
		await save_shot("watch15m_%s" % ("night" if h > 20.0 else "dusk"))
	a.queue_free()
	b.queue_free()
	await get_tree().process_frame


func _face_close() -> void:
	var full: Vector2i = viewport.size
	viewport.size = Vector2i(480, 480)
	var sheet: Image = Image.create(480 * _ids.size(), 480 * 2, false, Image.FORMAT_RGB8)
	for i: int in range(_ids.size()):
		var s: Node3D = _spawn(_ids[i], Vector3.ZERO)
		var head: Vector3 = Vector3(0.0, 1.62, 0.0)
		for row: int in range(2):
			var from: Vector3 = head + Vector3(0.0, 0.05, 0.9)
			_light_for(NIGHT if row == 0 else DUSK, from)
			point_camera(from, head + Vector3(0.0, 0.07, 0.0), 26.0)
			var img: Image = await capture_image("tmp", 3, false)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, Vector2i(480, 480)), Vector2i(i * 480, row * 480))
		s.queue_free()
		await get_tree().process_frame
	if sheet.save_png(out_dir.path_join("faces_close.png")) == OK:
		outputs.append("faces_close.png")
	viewport.size = full


## The watchman from the front, side and back at 4 m, in daylight and at night with only his own hip lantern.
## M2-W: the watchman's guard clip against the old block clip, from the front and from the side (a pose held at 0.4 s).
func _guard_views() -> void:
	apply_hour(12.0)
	_lantern.visible = false
	for clip: StringName in [&"idle", &"block"]:
		var s: Node3D = _spawn("en_watchman", Vector3.ZERO)
		var actor: CombatActor = s as CombatActor
		if actor != null:
			actor.play(clip, 1.0, true)
			for i: int in range(40):
				await get_tree().process_frame
		var dirs: Array[Vector3] = [Vector3(0.5, 0, 1).normalized(), Vector3(1, 0, 0)]
		for k: int in range(dirs.size()):
			var from: Vector3 = Vector3(0.0, 1.2, 0.0) + dirs[k] * 3.2
			point_camera(from, Vector3(0.0, 0.95, 0.0), 32.0)
			await save_shot("guard_%s_%d" % [String(clip), k])
		s.queue_free()
		await get_tree().process_frame


## M2-W: a wolf at 8 m at night in lantern light, new coat against the old recipe colours (median value of a box about the body).
func _wolf8() -> void:
	var s: Node3D = instance_subject("res://scenes/actors/en_wolf.tscn")
	s.set_physics_process(false)
	s.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	for old: bool in [false, true]:
		if old:
			for mi: Node in s.find_children("*", "MeshInstance3D", true, false):
				var m: MeshInstance3D = mi as MeshInstance3D
				for k: int in range(m.get_surface_override_material_count()):
					var mat: Material = m.get_active_material(k)
					var sm: ShaderMaterial = mat as ShaderMaterial
					if sm != null and str(sm.resource_name) in ["cr_wolf_fur", "cr_wolf_belly"]:
						var dup: ShaderMaterial = sm.duplicate() as ShaderMaterial
						dup.set_shader_parameter(&"tint", Color(0.345, 0.322, 0.29) if str(sm.resource_name) == "cr_wolf_fur" else Color(0.533, 0.498, 0.44))
						m.set_surface_override_material(k, dup)
		apply_hour(23.0)
		_lantern.visible = true
		_lantern.light_energy = 6.0
		_lantern.omni_range = 12.0
		var from: Vector3 = Vector3(0.0, 1.4, 8.0)
		_lantern.global_position = from + Vector3(-0.35, -0.15, -0.2)
		point_camera(from, Vector3(0.0, 0.6, 0.0), 30.0)
		var img: Image = await capture_image("wolf8m_%s" % ("old" if old else "new"))
		var c: Vector2 = camera.unproject_position(Vector3(0.0, 0.6, 0.0))
		var vals: Array[float] = []
		for y: int in range(int(c.y) - 50, int(c.y) + 50):
			for x: int in range(int(c.x) - 90, int(c.x) + 90):
				vals.append(img.get_pixel(x, y).v)
		vals.sort()
		print("[WOLF8] %s median_value=%.3f p90=%.3f" % ["old" if old else "new", vals[vals.size() / 2], vals[int(vals.size() * 0.9)]])
	s.queue_free()


func _watchman_views() -> void:
	var s: Node3D = _spawn("en_watchman", Vector3.ZERO)
	var dirs: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1)]
	for h: float in [12.0, 23.0]:
		for k: int in range(dirs.size()):
			apply_hour(h)
			_lantern.visible = false
			var from: Vector3 = Vector3(0.0, 1.1, 0.0) + dirs[k] * 3.6
			point_camera(from, Vector3(0.0, 0.95, 0.0), 32.0)
			await save_shot("watchman_%s_%d" % ["day" if h < 20.0 else "night", k])
	s.queue_free()
	await get_tree().process_frame
