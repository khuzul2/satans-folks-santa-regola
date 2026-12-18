extends CaptureRunner
## Turntable. Args: --scene=res://x.tscn (default: built-in totem), --views=8 (round-the-subject views),
## --elev=15 (degrees). Also writes front, side, back, top. A 1 m ruler lies next to the subject.


var _box: AABB = AABB()


func _build_scene() -> void:
	use_fog = arg("fog", "0") != "0"
	apply_hour(hour)
	CaptureDemo.ground(world_root, 60.0)
	var scene_path: String = arg("scene", "")
	var subject: Node3D = null
	if scene_path != "":
		subject = instance_subject(scene_path)
		if subject == null:
			return
	else:
		subject = CaptureDemo.subject()
		world_root.add_child(subject)
	_box = subject_aabb(subject)
	_add_ruler(_box)


func _add_ruler(box: AABB) -> void:
	var ruler: Node3D = Node3D.new()
	ruler.name = "Ruler1m"
	var x0: float = box.end.x + 0.3
	ruler.position = Vector3(x0, 0.0, box.get_center().z)
	world_root.add_child(ruler)
	_box = box.merge(AABB(Vector3(x0, 0.0, box.get_center().z - 0.02), Vector3(1.0, 0.03, 0.04)))
	var seg: BoxMesh = BoxMesh.new()
	seg.size = Vector3(0.1, 0.03, 0.03)
	var dark: StandardMaterial3D = CaptureDemo.mat("#0E0D0F", 0.7)
	var light: StandardMaterial3D = CaptureDemo.mat("#CFCFCF", 0.7)
	for i: int in range(10):
		var m: StandardMaterial3D = dark if i % 2 == 0 else light
		CaptureDemo.mesh(ruler, seg, m, Vector3(0.05 + float(i) * 0.1, 0.015, 0.0))


func _run_shots() -> void:
	var box: AABB = _box
	var views: int = maxi(arg("views", "8").to_int(), 1)
	var elev: float = deg_to_rad(arg("elev", "15").to_float())
	for i: int in range(views):
		var yaw: float = TAU * float(i) / float(views)
		var dir: Vector3 = Vector3(sin(yaw) * cos(elev), sin(elev), cos(yaw) * cos(elev))
		frame_box(box, dir, 0.9)
		await save_shot("turn_%02d" % i)
	frame_box(box, Vector3(0.0, 0.0, 1.0), 0.9)
	await save_shot("front")
	frame_box(box, Vector3(1.0, 0.0, 0.0), 0.9)
	await save_shot("side")
	frame_box(box, Vector3(0.0, 0.0, -1.0), 0.9)
	await save_shot("back")
	frame_box(box, Vector3(0.0, 1.0, 0.001), 0.9)
	await save_shot("top")
