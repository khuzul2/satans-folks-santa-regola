class_name SkinM2eCapture
extends CaptureRunner
## M2-E proof: every M2 body and creature on master_skin, at noon and at night with a lantern, clean, bloodied 0.5, 1.0 and dried.
## Then the villager with a severed arm and a severed head (caps visible) and every segment cut once.
## python tools/gd.py capture skin_m2e_capture --out C:\dev\sfsr-review\m2e --tile=360
## Args: --only=<subject id,...>, --tile=360, --nosever=1

const BODIES: Array[String] = ["en_villager", "en_villager_f", "en_watchman"]
const CREATURES: Array[String] = ["en_wolf", "en_dog", "en_dog_grey", "en_dog_dark", "en_hen", "en_crow"]
const STATES: Array[String] = ["clean", "blood 0.5", "blood 1.0 fresh", "blood 1.0 dried"]
const HOURS: Array[float] = [12.0, 23.0]
const LANTERN_COLOR: Color = Color(1.0, 0.66, 0.36)

var _fx: BloodFx
var _lantern: OmniLight3D
var _tile: Vector2i = Vector2i(360, 360)


func _build_scene() -> void:
	apply_hour(hour)
	CaptureDemo.ground(world_root, 40.0)
	_fx = BloodFx.ensure(world_root)
	_lantern = OmniLight3D.new()
	_lantern.light_color = LANTERN_COLOR
	_lantern.light_energy = 2.2
	_lantern.omni_range = 7.0
	_lantern.shadow_enabled = true
	_lantern.visible = false
	world_root.add_child(_lantern)
	var t: int = arg("tile", "360").to_int()
	_tile = Vector2i(t, t)


func _subject_path(id: String) -> String:
	if BODIES.has(id):
		return "res://assets/forged/characters/%s/%s.glb" % [id, id]
	return "res://scenes/props/creatures/%s.tscn" % id


func _run_shots() -> void:
	var ids: Array[String] = []
	ids.append_array(BODIES)
	ids.append_array(CREATURES)
	var only: String = arg("only", "")
	var full: Vector2i = viewport.size
	viewport.size = _tile
	for id: String in ids:
		if only != "" and not only.split(",").has(id):
			continue
		await _states_sheet(id)
	viewport.size = full
	if arg("nosever", "0") != "1":
		await _severing()


func _wash_all(subject: Node3D) -> void:
	BloodFx.wash(subject, 2.0)
	for mi: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
		mi.set_instance_shader_parameter(&"blood_amount", 0.0)
		mi.set_instance_shader_parameter(&"blood_dry", 0.0)


func _states_sheet(id: String) -> void:
	var subject: Node3D = instance_subject(_subject_path(id))
	if subject == null:
		return
	var box: AABB = subject_aabb(subject)
	var sheet: Image = Image.create(_tile.x * STATES.size(), _tile.y * HOURS.size(), false, Image.FORMAT_RGB8)
	var dir: Vector3 = Vector3(-0.75, 0.35, -1.0)   # creatures face -Z
	if BODIES.has(id):
		dir = Vector3(0.45, 0.12, 1.0)
		box = AABB(Vector3(-0.35, 0.0, -0.25), Vector3(0.7, 1.82, 0.5))   # the torso and legs, not the T-pose arms
	for row: int in range(HOURS.size()):
		apply_hour(HOURS[row])
		_lantern.visible = HOURS[row] > 18.0
		_wash_all(subject)
		for col: int in range(STATES.size()):
			match col:
				0:
					pass
				1:
					BloodFx.stain(subject, 0.5)
				2:
					_wash_all(subject)
					BloodFx.stain(subject, 1.0)
				3:
					_fx.simulate(400.0)
			frame_box(box, dir, 1.05)
			_lantern.global_position = camera.global_position + Vector3(-0.5, 0.5, 0.2)
			var img: Image = await capture_image("tmp", 3, false)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, _tile), Vector2i(col * _tile.x, row * _tile.y))
	_wash_all(subject)
	var file_name: String = "%s_states.png" % id
	if sheet.save_png(out_dir.path_join(file_name)) == OK:
		outputs.append(file_name)
	else:
		fail("could not save " + file_name)
	subject.queue_free()
	await get_tree().process_frame


func _severing() -> void:
	apply_hour(12.0)
	_lantern.visible = false
	var body: Node3D = instance_subject(_subject_path("en_villager"))
	var arm: Node3D = instance_subject(_subject_path("en_villager"))
	var head: Node3D = instance_subject(_subject_path("en_villager"))
	_set_masks(body, SkinTestBody.with_children(3) | SkinTestBody.segment_bit(1), 0)
	arm.position = Vector3(0.0, 0.0, -0.9)
	arm.rotation_degrees = Vector3(0.0, 0.0, 0.0)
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
		var shot_name: String = s[0]
		var from: Vector3 = s[1]
		var at: Vector3 = s[2]
		var fov: float = s[3]
		point_camera(from, at, fov)
		await save_shot(shot_name)
	# every segment cut once on a villager: front sheet, 13 tiles + whole
	viewport.size = _tile
	var cut: Node3D = instance_subject(_subject_path("en_villager"))
	cut.position = Vector3(3.0, 0.0, 0.0)
	var sheet: Image = Image.create(_tile.x * 7, _tile.y * 2, false, Image.FORMAT_RGB8)
	for i: int in range(SkinTestBody.SEGMENTS + 1):
		_set_masks(cut, 0 if i == 0 else SkinTestBody.with_children(i - 1), 0)
		point_camera(Vector3(3.0, 1.0, 3.6), Vector3(3.0, 0.95, 0.0), 30.0)
		var img: Image = await capture_image("tmp", 2, false)
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, _tile), Vector2i((i % 7) * _tile.x, (i / 7) * _tile.y))
	if sheet.save_png(out_dir.path_join("sever_every_segment.png")) == OK:
		outputs.append("sever_every_segment.png")


func _set_masks(subject: Node3D, severed: int, keep: int) -> void:
	for mi: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
		mi.set_instance_shader_parameter(&"severed_mask", severed)
		mi.set_instance_shader_parameter(&"keep_only", keep)
