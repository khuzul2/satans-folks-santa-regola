class_name GoreCapture
extends CaptureRunner
## M2-H proof: dismemberment on the forged villager (master_skin applied here until the actors get it).
##   segments_sheet.png   the intact body and each cuttable segment severed in turn, limb on the ground, stump caps
##   decapitation_*.png   head off: close on the neck stump (spray), the head on the ground
##   night_dismembered_*  a body without arms, legs and head, by lantern light at night, with blood
##   perf_*.png / report.json  0 and 24 live limbs (report: gpu_ms, draw calls)
## python tools/gd.py capture gore_capture --out C:\dev\sfsr-review\m2h --size=1280x720

const GLB: String = "res://assets/forged/characters/en_villager/en_villager.glb"
const CUT_ORDER: Array[int] = [1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 2]
const NAMES: PackedStringArray = ["torso", "head", "pelvis", "upper_arm_L", "lower_arm_L", "hand_L", "upper_arm_R", "lower_arm_R",
		"hand_R", "upper_leg_L", "lower_leg_L", "upper_leg_R", "lower_leg_R"]

var _scene: PackedScene
var _fx: BloodFx
var _lantern: OmniLight3D
var _actors: Array[Node3D] = []


func _build_scene() -> void:
	apply_hour(hour)
	Rng.configure(2026, 1)
	_scene = load(GLB) as PackedScene
	CaptureDemo.ground(world_root, 40.0)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(cs)
	world_root.add_child(floor_body)
	_fx = BloodFx.ensure(world_root)
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.72, 0.42)
	_lantern.light_energy = 0.0
	_lantern.omni_range = 7.0
	_lantern.shadow_enabled = true
	world_root.add_child(_lantern)


func _find_skeleton(n: Node) -> Skeleton3D:
	var sk: Skeleton3D = n as Skeleton3D
	if sk != null:
		return sk
	for c: Node in n.get_children():
		var f: Skeleton3D = _find_skeleton(c)
		if f != null:
			return f
	return null


func _spawn(at: Vector3, yaw_deg: float = 0.0) -> Dismemberment:
	var actor: Node3D = Node3D.new()
	actor.name = "Villager"
	actor.position = at
	actor.rotation_degrees.y = yaw_deg
	world_root.add_child(actor)
	var body: Node = _scene.instantiate()
	actor.add_child(body)
	var sk: Skeleton3D = _find_skeleton(body)
	var mi: MeshInstance3D = sk.get_child(0) as MeshInstance3D
	var std: StandardMaterial3D = mi.get_active_material(0) as StandardMaterial3D
	var params: Dictionary = {"roughness": 0.85, "value_gain": 1.5}
	if std != null:
		params["tint"] = std.albedo_color
		if std.albedo_texture != null:
			params["albedo_tex"] = std.albedo_texture
	mi.material_override = SkinMaterial.make(params)
	var d: Dismemberment = Dismemberment.new()
	d.name = "Dismemberment"
	actor.add_child(d)
	_actors.append(actor)
	return d


func _clear() -> void:
	DismemberGuard.clear()
	for a: Node3D in _actors:
		if is_instance_valid(a):
			a.queue_free()
	_actors.clear()
	_fx.clear_decals()
	for c: Node in world_root.get_children():
		if c is Node3D and (c.name == "Stump" or c.name.begins_with("BloodSpray")):
			c.queue_free()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _run_shots() -> void:
	await _segments()
	await _decapitation()
	await _night()
	await _perf()


func _segments() -> void:
	var tile: Vector2i = Vector2i(640, 640)
	var full: Vector2i = viewport.size
	viewport.size = tile
	var tiles: Array[Image] = []
	for i: int in range(CUT_ORDER.size() + 1):
		var d: Dismemberment = _spawn(Vector3.ZERO)
		var label: String = "intact"
		if i > 0:
			var seg: int = CUT_ORDER[i - 1]
			label = NAMES[seg]
			var info: HitInfo = HitInfo.new()
			info.is_ire = true
			info.tags = Enums.TAG_SLASH
			var side: float = -1.0 if seg in [3, 4, 5, 9, 10] else 1.0
			info.direction = Vector3(side * 0.35, 0.1, 1.0).normalized()
			d.sever(seg, info, 50.0)
		await _wait(1.6 if i > 0 else 0.3)
		if i > 0:
			point_camera(Vector3(0.0, 1.3, 4.4), Vector3(0.0, 0.8, 0.4), 50.0)
		else:
			point_camera(Vector3(0.0, 1.3, 4.4), Vector3(0.0, 0.8, 0.4), 50.0)
		var img: Image = await capture_image("seg_%02d_%s" % [i, label], 3, false)
		img.convert(Image.FORMAT_RGB8)
		tiles.append(img)
		_clear()
		await get_tree().process_frame
	viewport.size = full
	var cols: int = 4
	var rows: int = (tiles.size() + cols - 1) / cols
	var sheet: Image = Image.create(tile.x * cols, tile.y * rows, false, Image.FORMAT_RGB8)
	for i: int in range(tiles.size()):
		sheet.blit_rect(tiles[i], Rect2i(Vector2i.ZERO, tile), Vector2i((i % cols) * tile.x, (i / cols) * tile.y))
	sheet.save_png(out_dir.path_join("segments_sheet.png"))
	outputs.append("segments_sheet.png")


func _decapitation() -> void:
	var d: Dismemberment = _spawn(Vector3.ZERO)
	var killed: Array[int] = []
	d.killed_by_sever.connect(func() -> void: killed.append(1))
	await _wait(0.2)
	d.execute(DismemberRules.EXECUTE_DECAPITATE, Vector3(0.7, 0.1, 0.7).normalized())
	print("[GORE] decapitation killed_by_sever=%d" % killed.size())
	await _wait(0.45)
	point_camera(Vector3(0.9, 1.9, 1.5), Vector3(0.0, 1.55, 0.0), 40.0)
	await save_shot("decapitation_spray")
	await _wait(2.4)
	point_camera(Vector3(1.0, 1.5, 3.2), Vector3(0.7, 0.45, 0.4), 42.0)
	await save_shot("decapitation_head_on_ground")
	_clear()


func _night() -> void:
	apply_hour(23.0)
	_lantern.light_energy = 3.0
	var d: Dismemberment = _spawn(Vector3.ZERO, 0.0)
	await _wait(0.2)
	d.execute(DismemberRules.EXECUTE_LIMBS, Vector3(0.3, 0.0, 1.0).normalized())
	d.execute(DismemberRules.EXECUTE_DECAPITATE, Vector3(0.3, 0.1, 1.0).normalized())
	BloodFx.stain(_find_skeleton(d.get_parent()).get_child(0), 0.8)
	_lantern.position = Vector3(1.0, 1.15, 2.0)
	await _wait(3.5)
	point_camera(Vector3(1.6, 1.5, 3.6), Vector3(0.0, 0.8, 0.0), 45.0)
	await save_shot("night_dismembered_wide")
	point_camera(Vector3(0.7, 1.45, 1.8), Vector3(0.0, 1.2, 0.0), 40.0)
	await save_shot("night_dismembered_torso")
	point_camera(Vector3(1.1, 1.4, 2.3), Vector3(0.9, 0.1, 0.8), 45.0)
	await save_shot("night_limbs_on_ground")
	_clear()


func _perf() -> void:
	apply_hour(23.0)
	_lantern.light_energy = 3.0
	_lantern.position = Vector3(0.0, 1.6, 5.0)
	var bodies: Array[Dismemberment] = []
	for i: int in range(6):
		bodies.append(_spawn(Vector3(-5.0 + float(i) * 2.0, 0.0, 0.0)))
	await _wait(0.3)
	point_camera(Vector3(0.0, 2.6, 8.5), Vector3(0.0, 0.8, 0.0), 50.0)
	await save_shot("perf_00_limbs")
	for d: Dismemberment in bodies:
		d.execute(DismemberRules.EXECUTE_LIMBS, Vector3(0.0, 0.0, 1.0))
	await _wait(3.0)
	print("[GORE] live limbs=%d" % DismemberGuard.live_count())
	extra_report["live_limbs"] = DismemberGuard.live_count()
	await save_shot("perf_24_limbs")
	# 6 more cuts go past the cap: the oldest retire
	for d: Dismemberment in bodies:
		d.execute(DismemberRules.EXECUTE_DECAPITATE)
	await _wait(2.5)
	print("[GORE] live limbs after heads=%d" % DismemberGuard.live_count())
	extra_report["live_limbs_after_heads"] = DismemberGuard.live_count()
	await save_shot("perf_30_cuts_capped")
