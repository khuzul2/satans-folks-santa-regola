class_name SkinM2iCapture
extends CaptureRunner
## M2-I proof: bodies and creatures with blood where the wounds are. Columns: clean, one torso wound, three wounds, heavy
## fight (five wounds), dried. Rows: noon, night with a lantern. Optional rain row washes the heavy fight off.
## python tools/gd.py capture skin_m2i_capture --out C:\dev\sfsr-review\m2i --tile=360
## Args: --only=<id,...>, --tile=360

const SUBJECTS: Array[String] = ["en_villager", "en_watchman", "en_wolf"]
const BODIES: Array[String] = ["en_villager", "en_villager_f", "en_watchman"]
const STATES: Array[String] = ["clean", "1 wound", "3 wounds", "heavy fight", "dried"]
const HOURS: Array[float] = [12.0, 23.0]
const LANTERN_COLOR: Color = Color(1.0, 0.66, 0.36)
## Wound targets as fractions of the framing box (x, y, z-front); the nearest vertex facing the camera is the wound.
const HUMAN_WOUNDS: Array[Vector3] = [Vector3(0.58, 0.72, 1.0), Vector3(0.38, 0.55, 1.0), Vector3(0.7, 0.36, 1.0), Vector3(0.82, 0.8, 1.0), Vector3(0.3, 0.86, 1.0)]
const BEAST_WOUNDS: Array[Vector3] = [Vector3(0.5, 0.6, 0.0), Vector3(0.7, 0.55, 0.0), Vector3(0.3, 0.5, 0.0), Vector3(0.15, 0.7, 0.0), Vector3(0.85, 0.45, 0.0)]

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


func _perf() -> void:
	## Six villagers in view, clean then bloodied (five wounds each): the log lines carry gpu ms per shot.
	var actors: Array[Node3D] = []
	for i: int in range(6):
		var a: Node3D = instance_subject(_subject_path("en_villager"))
		a.position = Vector3(float(i % 3) * 1.2 - 1.2, 0.0, float(i / 3) * -1.2)
		actors.append(a)
	var box: AABB = AABB(Vector3(-2.0, 0.0, -1.5), Vector3(4.0, 1.9, 2.0))
	for pass_i: int in range(2):
		if pass_i == 1:
			for a: Node3D in actors:
				var b: AABB = subject_aabb(a)
				for k: int in range(5):
					_wound(a, b, HUMAN_WOUNDS[k], true, Vector3(0.0, 0.1, 1.0), 0.35)
		frame_box(box, Vector3(0.0, 0.15, 1.0), 1.0)
		var img: Image = await capture_image("perf_%s" % ["clean", "bloody"][pass_i], 6)
		print("[PERF] pass %d" % pass_i)


func _run_shots() -> void:
	if arg("perf", "0") == "1":
		await _perf()
		return
	var only: String = arg("only", "")
	var full: Vector2i = viewport.size
	viewport.size = _tile
	for id: String in SUBJECTS:
		if only != "" and not only.split(",").has(id):
			continue
		await _states_sheet(id)
	viewport.size = full


func _wash_all(subject: Node3D) -> void:
	BloodFx.wash(subject, 2.0)
	for mi: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
		mi.set_instance_shader_parameter(&"blood_amount", 0.0)
		mi.set_instance_shader_parameter(&"blood_dry", 0.0)


## The vertex nearest to `target` among those whose normal faces `facing` (world space).
func _surface_point(subject: Node3D, target: Vector3, facing: Vector3) -> Vector3:
	var best: Vector3 = target
	var best_d: float = INF
	for mi: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var xf: Transform3D = mi.global_transform
		for i: int in range(0, verts.size(), 2):
			var w: Vector3 = xf * verts[i]
			var n: Vector3 = (xf.basis * norms[i]).normalized()
			if n.dot(facing) < 0.25:
				continue
			var d: float = w.distance_squared_to(target)
			if d < best_d:
				best_d = d
				best = w
	return best


func _wound(subject: Node3D, box: AABB, frac: Vector3, human: bool, facing: Vector3, amount: float) -> void:
	var t: Vector3 = box.position + box.size * Vector3(frac.x, frac.y, 0.5)
	BloodFx.stain_at(subject, _surface_point(subject, t, facing), amount)


func _apply_state(subject: Node3D, col: int, box: AABB, human: bool, facing: Vector3) -> void:
	var spots: Array[Vector3] = HUMAN_WOUNDS if human else BEAST_WOUNDS
	match col:
		1:
			_wound(subject, box, spots[0], human, facing, 0.3)
		2:
			for i: int in range(3):
				_wound(subject, box, spots[i], human, facing, 0.3)
		3, 4:
			for i: int in range(5):
				_wound(subject, box, spots[i], human, facing, 0.35)
	if col == 3:
		_fx.simulate(30.0)
	if col == 4:
		_fx.simulate(400.0)


func _states_sheet(id: String) -> void:
	var subject: Node3D = instance_subject(_subject_path(id))
	if subject == null:
		return
	var human: bool = BODIES.has(id)
	var box: AABB = subject_aabb(subject)
	var dir: Vector3 = Vector3(-0.75, 0.35, -1.0)   # creatures face -Z
	if human:
		dir = Vector3(0.45, 0.12, 1.0)
		box = AABB(Vector3(-0.35, 0.0, -0.25), Vector3(0.7, 1.82, 0.5))
	var facing: Vector3 = dir.normalized()
	var sheet: Image = Image.create(_tile.x * STATES.size(), _tile.y * HOURS.size(), false, Image.FORMAT_RGB8)
	for row: int in range(HOURS.size()):
		apply_hour(HOURS[row])
		_lantern.visible = HOURS[row] > 18.0
		for col: int in range(STATES.size()):
			_wash_all(subject)
			_apply_state(subject, col, box, human, facing)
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
