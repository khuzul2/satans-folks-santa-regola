class_name GarmentCapture
extends CaptureRunner
## M2-J proof: the forged enemy bodies in their garments, posed with the shared animation library on master_skin.
## python tools/gd.py capture garment_capture --out C:\dev\sfsr-review\m2j --mode=sides,crowd,face,sever
## Args: --mode=sides,crowd,face,sever (default all), --ids=en_villager,... , --tile=360, --clip=Idle

const DEFAULT_IDS: Array[String] = ["en_villager", "en_villager_f", "en_watchman"]
const LIB_PATH: String = "res://assets/forged/characters/humanoid_animations.res"
const LANTERN_COLOR: Color = Color(1.0, 0.66, 0.36)

var _lantern: OmniLight3D
var _ids: Array[String] = []
var _tile: Vector2i = Vector2i(360, 640)


func _build_scene() -> void:
	apply_hour(hour)
	CaptureDemo.ground(world_root, 60.0)
	BloodFx.ensure(world_root)
	_lantern = OmniLight3D.new()
	_lantern.light_color = LANTERN_COLOR
	_lantern.light_energy = 2.2
	_lantern.omni_range = 7.0
	_lantern.shadow_enabled = true
	_lantern.visible = false
	world_root.add_child(_lantern)
	for id: String in arg("ids", ",".join(DEFAULT_IDS)).split(","):
		_ids.append(id)
	_tile = Vector2i(arg("tile", "360").to_int(), arg("tile", "360").to_int() * 16 / 9)


func _path(id: String) -> String:
	return "res://assets/forged/characters/%s/%s.glb" % [id, id]


func _pose(subject: Node3D, clip: StringName, at: float) -> void:
	var lib: AnimationLibrary = load(LIB_PATH) as AnimationLibrary
	if lib == null or not lib.has_animation(clip):
		return
	var player: AnimationPlayer = AnimationPlayer.new()
	subject.add_child(player)
	player.root_node = player.get_path_to(subject)
	player.add_animation_library(&"", lib)
	player.play(clip)
	player.seek(at, true)
	player.pause()


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "sides,crowd,face,sever").split(",")
	if "sides" in modes:
		await _sides()
	if "face" in modes:
		await _faces()
	if "crowd" in modes:
		await _crowd()
	if "sever" in modes:
		await _sever()


func _sides() -> void:
	var full: Vector2i = viewport.size
	viewport.size = _tile
	var clip: StringName = StringName(arg("clip", "Idle"))
	for id: String in _ids:
		var subject: Node3D = instance_subject(_path(id))
		if subject == null:
			continue
		_pose(subject, clip, 0.4)
		var box: AABB = AABB(Vector3(-0.5, 0.0, -0.4), Vector3(1.0, 1.9, 0.8))
		var sheet: Image = Image.create(_tile.x * 4, _tile.y * 2, false, Image.FORMAT_RGB8)
		var hours: Array[float] = [12.0, 23.0]
		var dirs: Array[Vector3] = [Vector3(0, 0.1, 1), Vector3(1, 0.1, 0), Vector3(0, 0.1, -1), Vector3(-1, 0.1, 0)]
		for row: int in range(2):
			apply_hour(hours[row])
			_lantern.visible = hours[row] > 18.0
			for col: int in range(4):
				frame_box(box, dirs[col], 0.9)
				_lantern.global_position = camera.global_position + Vector3(-0.5, 0.5, 0.2) * (1.0 if col % 2 == 0 else 0.0) + Vector3(0.0, 0.3, 0.0)
				var img: Image = await capture_image("tmp", 3, false)
				img.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(img, Rect2i(Vector2i.ZERO, _tile), Vector2i(col * _tile.x, row * _tile.y))
		var file_name: String = "%s_sides.png" % id
		if sheet.save_png(out_dir.path_join(file_name)) == OK:
			outputs.append(file_name)
		subject.queue_free()
		await get_tree().process_frame
	viewport.size = full


func _faces() -> void:
	var full: Vector2i = viewport.size
	viewport.size = Vector2i(480, 480)
	apply_hour(12.0)
	_lantern.visible = false
	var sheet: Image = Image.create(480 * _ids.size(), 480 * 2, false, Image.FORMAT_RGB8)
	for i: int in range(_ids.size()):
		var subject: Node3D = instance_subject(_path(_ids[i]))
		if subject == null:
			continue
		_pose(subject, &"Idle", 0.4)
		var head: Vector3 = Vector3(0.0, 1.62, 0.0)
		for row: int in range(2):
			var from: Vector3 = head + (Vector3(0.0, 0.05, 0.9) if row == 0 else Vector3(0.7, 0.2, 0.6))
			point_camera(from, head + Vector3(0.0, 0.08, 0.0), 28.0)
			var img: Image = await capture_image("tmp", 3, false)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, Vector2i(480, 480)), Vector2i(i * 480, row * 480))
		subject.queue_free()
		await get_tree().process_frame
	if sheet.save_png(out_dir.path_join("faces.png")) == OK:
		outputs.append("faces.png")
	viewport.size = full


func _crowd() -> void:
	var full: Vector2i = viewport.size
	viewport.size = Vector2i(1280, 720)
	var picks: Array[String] = []
	for k: int in range(6):
		picks.append(_ids[k % _ids.size()])
	var clips: Array[StringName] = [&"Idle", &"Walk", &"Idle_Talking", &"Walk", &"Idle", &"Idle_FoldArms"]
	var subjects: Array[Node3D] = []
	for k: int in range(6):
		var s: Node3D = instance_subject(_path(picks[k]))
		if s == null:
			continue
		s.position = Vector3(-4.5 + 1.8 * float(k) + 0.4 * sin(float(k) * 2.1), 0.0, -0.8 * float(k % 3))
		s.rotation_degrees = Vector3(0.0, 180.0 + 25.0 * sin(float(k)), 0.0)
		_pose(s, clips[k], 0.3 + 0.2 * float(k))
		subjects.append(s)
	for h: float in [23.0, 12.0]:
		apply_hour(h)
		_lantern.visible = h > 18.0
		_lantern.omni_range = 9.0
		_lantern.global_position = Vector3(-1.0, 1.5, 3.0)
		point_camera(Vector3(0.0, 1.55, 10.0), Vector3(0.0, 1.0, 0.0), 34.0)
		await save_shot("crowd_10m_%s" % ("night" if h > 18.0 else "noon"))
	_lantern.omni_range = 7.0
	for s: Node3D in subjects:
		s.queue_free()
	await get_tree().process_frame
	viewport.size = full


func _set_masks(subject: Node3D, severed: int, keep: int) -> void:
	for mi: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
		mi.set_instance_shader_parameter(&"severed_mask", severed)
		mi.set_instance_shader_parameter(&"keep_only", keep)


func _sever() -> void:
	apply_hour(12.0)
	_lantern.visible = false
	for id: String in _ids:
		var body: Node3D = instance_subject(_path(id))
		var arm: Node3D = instance_subject(_path(id))
		var head: Node3D = instance_subject(_path(id))
		_set_masks(body, SkinTestBody.with_children(3) | SkinTestBody.segment_bit(1), 0)
		arm.position = Vector3(0.0, 0.0, -0.9)
		_set_masks(arm, 0, SkinTestBody.with_children(3))
		head.position = Vector3(-0.7, 0.0, 0.9)
		_set_masks(head, 0, SkinTestBody.segment_bit(1))
		var shots: Array = [
			["sever_front", Vector3(0.0, 1.0, 3.2), Vector3(0.0, 0.95, 0.0), 32.0],
			["sever_arm_shoulder", Vector3(1.1, 1.62, 0.95), Vector3(0.2, 1.42, 0.0), 30.0],
			["sever_neck", Vector3(0.45, 1.8, 0.95), Vector3(0.0, 1.5, 0.0), 30.0],
			["sever_arm_piece", Vector3(0.45, 1.75, -0.35), Vector3(1.15, 1.48, -0.9), 32.0],
			["sever_head_piece", Vector3(-0.7, 1.15, 1.55), Vector3(-0.7, 1.62, 0.9), 34.0]]
		for s: Array in shots:
			var from: Vector3 = s[1]
			var at: Vector3 = s[2]
			var fov: float = s[3]
			point_camera(from, at, fov)
			await save_shot("%s_%s" % [id, s[0]])
		body.queue_free()
		arm.queue_free()
		head.queue_free()
		await get_tree().process_frame
