extends CaptureRunner
## M1-18 / M2-11 proof for master_skin: the 13 segments hidden one by one (contact sheets from 4 sides), stump caps, severed
## limbs (keep_only), blood fresh and dried on skin and cloth.
## python tools/gd.py capture skin_capture --out C:\dev\sfsr-review\m2b\skin --hour=11 --size=960x720

const VIEW_DIRS: Array[Vector3] = [Vector3(0.0, 0.1, 1.0), Vector3(-1.0, 0.1, 0.0), Vector3(0.0, 0.1, -1.0), Vector3(1.0, 0.1, 0.0)]
const VIEW_NAMES: Array[String] = ["front", "left", "back", "right"]
const SHEET_ROWS: int = 7

var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _box: AABB = AABB()
var _fx: BloodFx


func _build_scene() -> void:
	apply_hour(hour)
	CaptureDemo.ground(world_root, 40.0)
	_mesh = SkinTestBody.build()
	_mat = SkinMaterial.make({"albedo_tex": SkinTestBody.make_albedo(), "roughness": 0.8, "value_gain": 1.7})
	_fx = BloodFx.ensure(world_root)
	_box = AABB(Vector3(-0.9, 0.0, -0.2), Vector3(1.8, 1.8, 0.4))


func _body(at: Vector3, severed: int = 0, keep: int = 0) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.position = at
	world_root.add_child(mi)
	mi.set_instance_shader_parameter(&"severed_mask", severed)
	mi.set_instance_shader_parameter(&"keep_only", keep)
	return mi


func _run_shots() -> void:
	await _segment_sheets()
	await _stumps()
	await _blood()


func _segment_sheets() -> void:
	var mi: MeshInstance3D = _body(Vector3.ZERO)
	var tile: Vector2i = Vector2i(arg("tile", "320").to_int(), arg("tile", "320").to_int())
	var full: Vector2i = viewport.size
	viewport.size = tile
	camera.fov = 30.0
	var sheets: Array[Image] = []
	for part: int in range(2):
		sheets.append(Image.create(tile.x * 4, tile.y * SHEET_ROWS, false, Image.FORMAT_RGB8))
	for config: int in range(SkinTestBody.SEGMENTS + 1):
		var seg: int = config - 1
		mi.set_instance_shader_parameter(&"severed_mask", 0 if seg < 0 else SkinTestBody.segment_bit(seg))
		var sheet: Image = sheets[0 if config < SHEET_ROWS else 1]
		var row: int = config if config < SHEET_ROWS else config - SHEET_ROWS
		for v: int in range(4):
			point_camera(Vector3(0.0, 0.9, 0.0) + VIEW_DIRS[v].normalized() * 3.7, Vector3(0.0, 0.9, 0.0), 30.0)
			var img: Image = await capture_image("seg_%02d_%s" % [config, VIEW_NAMES[v]], 2, false)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, tile), Vector2i(v * tile.x, row * tile.y))
	sheets[0].save_png(out_dir.path_join("segments_sheet_a.png"))
	sheets[1].save_png(out_dir.path_join("segments_sheet_b.png"))
	outputs.append("segments_sheet_a.png")
	outputs.append("segments_sheet_b.png")
	mi.queue_free()
	viewport.size = full


func _stumps() -> void:
	var severed: int = SkinTestBody.with_children(3) | SkinTestBody.with_children(11) | SkinTestBody.segment_bit(1)
	_body(Vector3.ZERO, severed)
	var arm: MeshInstance3D = _body(Vector3(0.8, 0.06, -0.82), 0, SkinTestBody.with_children(3))
	arm.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var head: MeshInstance3D = _body(Vector3(-0.6, -1.5, 0.7), 0, SkinTestBody.segment_bit(1))
	head.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	point_camera(Vector3(-0.8, 1.7, 1.0), Vector3(-0.19, 1.42, 0.0), 30.0)
	await save_shot("stump_shoulder_torso")
	point_camera(Vector3(0.45, 0.45, 0.7), Vector3(0.09, 0.88, 0.0), 35.0)
	await save_shot("stump_pelvis_thigh")
	point_camera(Vector3(0.15, 1.95, 0.4), Vector3(0.0, 1.58, 0.0), 30.0)
	await save_shot("stump_neck")
	point_camera(Vector3(0.4, 0.6, 1.2), Vector3(0.3, 0.06, 0.6), 35.0)
	await save_shot("severed_arm_keep_only")
	point_camera(Vector3(0.6, 1.9, 3.4), Vector3(0.0, 0.8, 0.3), 40.0)
	await save_shot("stumps_group")
	for c: Node in world_root.get_children():
		if c is MeshInstance3D and c.name != "Ground":
			c.queue_free()


func _blood() -> void:
	var xs: Array[float] = [-3.0, -1.0, 1.0, 3.0]
	var bodies: Array[MeshInstance3D] = []
	for x: float in xs:
		bodies.append(_body(Vector3(x, 0.0, 0.0)))
	BloodFx.stain(bodies[1], 0.55)
	BloodFx.stain(bodies[2], 0.55)
	BloodFx.stain(bodies[3], 1.0)
	_fx.simulate(250.0)   # all three age: bodies 1..3 are now dry
	# 1: dried 0.55 (aged), 3: restain fresh on top, 2 fresh again
	BloodFx.wash(bodies[2], 1.0)
	BloodFx.stain(bodies[2], 0.55)    # fresh 0.55
	BloodFx.wash(bodies[3], 1.0)
	BloodFx.stain(bodies[3], 1.0)     # fresh 1.0
	frame_box(AABB(Vector3(-4.0, 0.0, -0.2), Vector3(8.0, 1.8, 0.4)), Vector3(0.0, 0.1, 1.0), 1.0)
	await save_shot("blood_row_clean_dried_fresh_heavy")
	point_camera(Vector3(-1.0, 1.4, 0.9), Vector3(-1.0, 1.35, 0.0), 40.0)
	await save_shot("blood_torso_dried")
	point_camera(Vector3(1.0, 1.4, 0.9), Vector3(1.0, 1.35, 0.0), 40.0)
	await save_shot("blood_torso_fresh")
	point_camera(Vector3(3.0, 1.4, 0.9), Vector3(3.0, 1.35, 0.0), 40.0)
	await save_shot("blood_torso_heavy_fresh")
	apply_hour(23.0)
	frame_box(AABB(Vector3(-4.0, 0.0, -0.2), Vector3(8.0, 1.8, 0.4)), Vector3(0.0, 0.1, 1.0), 1.0)
	await save_shot("blood_row_night")
