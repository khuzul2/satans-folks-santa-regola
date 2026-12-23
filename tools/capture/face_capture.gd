class_name FaceCapture
extends EnemySheets
## VIS-11 proof: the faces of every forged person, with the camera aimed at the posed Head bone of each body (stoops, giants and dwarfs included).
##   python tools/gd.py --timeout 900 capture face_capture --out <dir> --tag=after --mode=faces,bodies,motion,sever,line [--ids=en_villager,...]
## faces: <id>_<day|lantern>_<front|quarter>_<tag>.png. bodies: <id>_body_<tag>.png (front and back, day). motion: <id>_motion_<tag>.png, one row per
## clip the archetype plays (idle, talk, walk, attack, hit, death: whole body above, the head followed below). sever: a head cut off by the real
## Dismemberment. line: everybody 20 m away by day, by night and as black shapes.
## fight: <id>_fight_<tag>.png, every attack and hit clip (body above, head below), and <id>_corpse_<tag>.png, a real CombatActor killed on a floor.

const SUN_SIDE_DEG: float = 25.0
const NIGHT: float = 23.0
const DAY: float = 9.5                       # the sun is low enough to reach under a brim
const LANTERN_ENERGY: float = 1.6             # a lantern held at arm's length from the face, not the 6.0 of the 3 m sheets
const FACE_TILE: Vector2i = Vector2i(640, 640)
const BODY_TILE: Vector2i = Vector2i(480, 720)
const MOTION_TILE: Vector2i = Vector2i(260, 300)
const MOTION_FRAMES: int = 6
const EYE_UP_M: float = 0.095                  # Head bone to the eyes on the library head
const EYE_FWD_M: float = 0.06
const FACE_DIST_M: float = 0.78
const LINE_DIST_M: float = 20.0
## body -> archetype whose clips it plays; a body not named here plays those of arch_<its own name>
const ARCH: Dictionary[String, String] = {
	"en_villager_b": "villager", "en_villager_c": "villager", "en_villager_f": "villager", "en_villager_f_b": "villager",
	"en_brigand_b": "brigand", "en_brigand_c": "brigand", "en_struck_b": "struck", "en_struck_c": "struck",
	"en_shade_b": "shade", "en_demon_b": "demon", "en_revived_b": "revived", "en_revived_c": "revived",
}
const PEOPLE: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman",
	"en_brigand", "en_brigand_b", "en_brigand_c", "en_elite_brigand", "en_struck", "en_struck_b", "en_struck_c", "en_elite_struck",
	"en_revived", "en_revived_b", "en_revived_c", "en_elite_revived", "en_demon", "en_demon_b", "en_shade", "en_shade_b",
	"en_straw_man", "en_penitent", "en_cross_bearer", "en_sister", "en_thrall"]

const CORPSE_AT_S: Array[float] = [0.15, 0.5, 1.0, 1.8, 4.0]

var _tag: String = "after"
var _drawn_head: Transform3D = Transform3D.IDENTITY      # the Head bone as last drawn: a ragdoll's pose is only there inside skeleton_updated


func _build_scene() -> void:
	await super._build_scene()
	_tag = arg("tag", "after")
	get_tree().physics_interpolation = false       # the camera jumps between shots: interpolated, it would still be on its way when the image is taken
	if arg("ids", "") == "":
		_ids = PEOPLE.duplicate()


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "faces,bodies,motion,sever,line").split(",")
	if "faces" in modes:
		await _face_shots()
	if "crown" in modes:
		await _crown_shots()
	if "bodies" in modes:
		await _body_shots()
	if "motion" in modes:
		await _motion_shots()
	if "sever" in modes:
		await _sever_shots()
	if "fight" in modes:
		await _fight_shots()
	if "line" in modes:
		await _line_shots()


func _arch(id: String) -> ArchetypeDef:
	var kind: String = ARCH[id] if ARCH.has(id) else id.trim_prefix("en_")
	return load("res://content/actors/arch_%s.tres" % kind) as ArchetypeDef


func _clip(a: ArchetypeDef, key: StringName) -> StringName:
	return a.clips[key] if a.clips.has(key) else &"Idle"


## One AnimationPlayer with the shared clips and the archetype's own set, as CombatActor builds it.
func _player(s: Node3D, a: ArchetypeDef) -> AnimationPlayer:
	var p: AnimationPlayer = AnimationPlayer.new()
	s.add_child(p)
	p.root_node = p.get_path_to(s)
	var merged: AnimationLibrary = AnimationLibrary.new()
	for path: String in [LIB_PATH, a.clip_library]:
		if path == "" or not ResourceLoader.exists(path):
			continue
		var lib: AnimationLibrary = load(path) as AnimationLibrary
		for c: StringName in lib.get_animation_list():
			if merged.has_animation(c):
				merged.remove_animation(c)
			merged.add_animation(c, lib.get_animation(c))
	p.add_animation_library(&"", merged)
	_game_eyes(s, a)
	return p


## The glowing eyes of shades and demons as CombatActor lights them (a shader that goes out with a severed head), not the plain import material.
func _game_eyes(s: Node3D, a: ArchetypeDef) -> void:
	if a.eye_glow.a <= 0.0:
		return
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		for i: int in range(mi.mesh.get_surface_count()):
			var base: Material = mi.mesh.surface_get_material(i)
			if base == null or not base.resource_name.ends_with("_eyes"):
				continue
			var mat: ShaderMaterial = ShaderMaterial.new()
			mat.shader = load(CombatActor.EYE_SHADER) as Shader
			mat.set_shader_parameter(&"glow", a.eye_glow)
			mat.set_shader_parameter(&"head_mask", DismemberRules.bit(DismemberRules.HEAD) | DismemberRules.bit(DismemberRules.TORSO))
			mi.set_surface_override_material(i, mat)
			mi.set_instance_shader_parameter(&"eye_level", 1.0)


func _seek(p: AnimationPlayer, clip: StringName, share: float) -> void:
	if not p.has_animation(clip):
		push_warning("no clip " + String(clip))
		return
	p.play(clip)
	p.seek(p.get_animation(clip).length * share, true)
	p.pause()


func _skeleton(s: Node3D) -> Skeleton3D:
	return s.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


## Where the eyes are and which way the face looks: origin between the eyes, -Z out of the face, basis scaled as the body is.
func _face_frame(s: Node3D) -> Transform3D:
	var sk: Skeleton3D = _skeleton(s)
	var b: int = sk.find_bone(&"Head")
	var turn: Basis = (sk.get_bone_global_pose(b).basis * sk.get_bone_global_rest(b).basis.inverse()).orthonormalized()
	var world: Basis = sk.global_transform.basis * turn
	var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(b).origin + world * Vector3(0.0, EYE_UP_M, EYE_FWD_M)
	return Transform3D(world, at)


func _aim_face(s: Node3D, yaw_deg: float, dist: float, fov: float) -> void:
	var f: Transform3D = _face_frame(s)
	var k: float = f.basis.get_scale().y
	var dir: Vector3 = f.basis * (Vector3.BACK.rotated(Vector3.UP, deg_to_rad(yaw_deg)))
	var up: Vector3 = (f.basis * Vector3.UP).normalized()
	var at: Vector3 = f.origin - up * 0.02 * k
	camera.global_position = at + dir.normalized() * dist * k
	camera.look_at(at, up)
	camera.fov = fov


func _light(h: float) -> void:
	apply_hour(h)
	_lantern.visible = h > 20.0
	_lantern.light_energy = LANTERN_ENERGY
	_lantern.global_position = camera.global_transform * Vector3(-0.35, -0.10, 0.25)


## Bodies are photographed with the front to the sun, so a face is never judged in its own shadow.
func _sunward() -> float:
	if sun == null:
		return 0.0
	var to_sun: Vector3 = sun.global_transform.basis.z
	return rad_to_deg(atan2(to_sun.x, to_sun.z)) + SUN_SIDE_DEG


func _grab(warm: int = 3) -> Image:
	for i: int in range(warm):
		await RenderingServer.frame_post_draw
	var img: Image = viewport.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _keep(img: Image, file_name: String) -> void:
	if img.save_png(out_dir.path_join(file_name)) == OK:
		outputs.append(file_name)
	else:
		fail("could not save " + file_name)


func _face_shots() -> void:
	var full: Vector2i = viewport.size
	viewport.size = FACE_TILE
	for h: float in [DAY, NIGHT]:
		for id: String in _ids:
			apply_hour(h)
			var s: Node3D = _spawn_at(id, Vector3.ZERO, _sunward() if h == DAY else 0.0)
			if s == null:
				continue
			var a: ArchetypeDef = _arch(id)
			_seek(_player(s, a), _clip(a, &"idle"), 0.2)
			for yaw: float in [0.0, 40.0]:
				_aim_face(s, yaw, FACE_DIST_M, 30.0)
				_light(h)
				var img: Image = await _grab(8)
				_keep(img, "%s_%s_%s_%s.png" % [id, "day" if h == DAY else "lantern", "front" if yaw == 0.0 else "quarter", _tag])
			s.free()
	viewport.size = full


## The head from behind and from above by day: open crowns, hair or skin through a hood.
func _crown_shots() -> void:
	var full: Vector2i = viewport.size
	viewport.size = FACE_TILE
	for id: String in _ids:
		apply_hour(DAY)
		var s: Node3D = _spawn_at(id, Vector3.ZERO, _sunward() + 180.0)
		if s == null:
			continue
		var a: ArchetypeDef = _arch(id)
		_seek(_player(s, a), _clip(a, &"idle"), 0.2)
		for view: String in ["back", "top"]:
			_aim_face(s, 180.0, FACE_DIST_M, 30.0)
			if view == "top":
				var f: Transform3D = _face_frame(s)
				var k: float = f.basis.get_scale().y
				var up: Vector3 = (f.basis * Vector3.UP).normalized()
				camera.global_position = f.origin + up * FACE_DIST_M * k + (f.basis * Vector3.FORWARD).normalized() * 0.35 * k
				camera.look_at(f.origin, up)
			_light(DAY)
			_keep(await _grab(8), "%s_day_%s_%s.png" % [id, view, _tag])
		s.free()
	viewport.size = full


func _body_shots() -> void:
	var full: Vector2i = viewport.size
	viewport.size = BODY_TILE
	size = BODY_TILE
	for id: String in _ids:
		var s: Node3D = _spawn_at(id, Vector3.ZERO, 0.0)
		if s == null:
			continue
		var a: ArchetypeDef = _arch(id)
		_seek(_player(s, a), _clip(a, &"idle"), 0.2)
		var k: float = _face_frame(s).origin.y / 1.62
		var tiles: Array[Image] = []
		camera.fov = 32.0
		apply_hour(DAY)
		var yaw: float = _sunward()
		for turn: float in [0.0, 180.0]:                   # the back is turned to the sun too, or it would be a black shape
			s.rotation_degrees.y = yaw + turn
			frame_box(AABB(Vector3(-0.6, 0.0, -0.3) * k, Vector3(1.2, 2.0, 0.6) * k), Vector3(sin(deg_to_rad(yaw)), 0.08, cos(deg_to_rad(yaw))), 0.66)
			_light(DAY)
			tiles.append(await _grab(4))
		_tile_sheet("%s_body_%s" % [id, _tag], tiles, 2, BODY_TILE)
		s.free()
	size = full
	viewport.size = full


func _motion_shots() -> void:
	var full: Vector2i = viewport.size
	viewport.size = MOTION_TILE
	size = MOTION_TILE
	for id: String in _ids:
		var s: Node3D = _spawn_at(id, Vector3.ZERO, 0.0)
		if s == null:
			continue
		var a: ArchetypeDef = _arch(id)
		var p: AnimationPlayer = _player(s, a)
		var strike: StringName = a.attacks[0].clip if not a.attacks.is_empty() else &"Punch_Cross"
		var clips: Array[StringName] = [&"Idle_Talking", _clip(a, &"walk"), strike, _clip(a, &"stagger"), _clip(a, &"death")]
		var tiles: Array[Image] = []
		for clip: StringName in clips:
			var heads: Array[Image] = []
			for f: int in range(MOTION_FRAMES):
				_seek(p, clip, float(f) / float(MOTION_FRAMES - 1) * 0.99)
				var face: Transform3D = _face_frame(s)
				var hip: Vector3 = _skeleton(s).global_transform * _skeleton(s).get_bone_global_pose(_skeleton(s).find_bone(&"pelvis")).origin
				var k: float = face.basis.get_scale().y
				camera.fov = 34.0
				point_camera(hip + Vector3(1.9, 0.7, 3.0) * k, hip + Vector3(0.0, 0.05, 0.0), 34.0)
				_light(DAY)
				tiles.append(await _grab(2))
				_aim_face(s, 30.0, FACE_DIST_M, 34.0)
				if camera.global_position.y < 0.06:        # a body on its face: look from just above the ground
					camera.global_position.y = 0.06
					camera.look_at(face.origin, Vector3.UP if absf((face.origin - camera.global_position).normalized().y) < 0.95 else Vector3.RIGHT)
				heads.append(await _grab(2))
			tiles.append_array(heads)
		_tile_sheet("%s_motion_%s" % [id, _tag], tiles, MOTION_FRAMES, MOTION_TILE)
		s.free()
	size = full
	viewport.size = full


func _sever_shots() -> void:
	var full: Vector2i = viewport.size
	viewport.size = FACE_TILE
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(cs)
	world_root.add_child(floor_body)
	for id: String in _ids:
		var actor: Node3D = Node3D.new()
		world_root.add_child(actor)
		var s: Node3D = _spawn_at(id, Vector3.ZERO, 0.0)
		s.reparent(actor)
		var a: ArchetypeDef = _arch(id)
		_seek(_player(s, a), _clip(a, &"idle"), 0.2)
		await get_tree().process_frame
		var local: Transform3D = _face_frame(s)
		var d: Dismemberment = Dismemberment.new()
		actor.add_child(d)
		await get_tree().process_frame
		d.execute(DismemberRules.EXECUTE_DECAPITATE, Vector3(0.7, 0.1, 0.7).normalized())
		var heads: Array[Node] = world_root.find_children("*", "SeveredLimb", true, false)
		if heads.is_empty():
			fail("no severed head for " + id)
			continue
		var head: Node3D = heads[0] as Node3D
		var in_head: Transform3D = head.global_transform.affine_inverse() * local
		var tiles: Array[Image] = []
		for wait_s: float in [0.12, 2.5]:
			await get_tree().create_timer(wait_s).timeout
			var face: Transform3D = head.global_transform * in_head
			for yaw: float in [0.0, 50.0]:
				var dir: Vector3 = (face.basis * Vector3.BACK.rotated(Vector3.UP, deg_to_rad(yaw))).normalized()
				var from: Vector3 = face.origin + dir * 0.85
				if wait_s > 1.0 and dir.y < 0.25:       # it lies on the ground, face down or sideways: look down at it from that side
					from = face.origin + (Vector3(dir.x, 0.0, dir.z).normalized() * 0.7 + Vector3.UP * 0.6)
				point_camera(from, face.origin, 36.0)
				_light(DAY)
				tiles.append(await _grab(3))
		_tile_sheet("%s_severed_%s" % [id, _tag], tiles, 2, FACE_TILE)
		DismemberGuard.clear()
		actor.queue_free()
		await get_tree().process_frame
	floor_body.queue_free()
	viewport.size = full


func _fight_shots() -> void:
	var full: Vector2i = viewport.size
	viewport.size = MOTION_TILE
	size = MOTION_TILE
	var ground: StaticBody3D = _floor()
	for id: String in _ids:
		var s: Node3D = _spawn_at(id, Vector3.ZERO, 0.0)
		var a: ArchetypeDef = _arch(id)
		var p: AnimationPlayer = _player(s, a)
		var clips: Array[StringName] = []
		for atk: AttackDef in a.attacks:
			if atk.clip not in clips:
				clips.append(atk.clip)
		for key: StringName in [&"stagger", &"stagger_head", &"knockdown"]:
			if a.clips.has(key) and a.clips[key] not in clips:
				clips.append(a.clips[key])
		print("[FACE] %s clips %s" % [id, clips])
		var tiles: Array[Image] = []
		for clip: StringName in clips:
			var heads: Array[Image] = []
			for f: int in range(MOTION_FRAMES):
				_seek(p, clip, float(f) / float(MOTION_FRAMES - 1) * 0.99)
				var k: float = _face_frame(s).basis.get_scale().y
				point_camera(Vector3(1.9, 1.7, 3.0) * k, Vector3(0.0, 0.95, 0.0) * k, 40.0)
				_light(DAY)
				tiles.append(await _grab(2))
				_aim_face(s, 25.0, FACE_DIST_M, 34.0)
				camera.global_position.y = maxf(camera.global_position.y, 0.08)
				heads.append(await _grab(2))
			tiles.append_array(heads)
		_tile_sheet("%s_fight_%s" % [id, _tag], tiles, MOTION_FRAMES, MOTION_TILE)
		s.free()
		await _corpse_sheet(id, a)
	ground.queue_free()
	size = full
	viewport.size = full


func _floor() -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(cs)
	world_root.add_child(body)
	return body


## The real actor in this very body, killed by a blow from the front: whole corpse above, the face below, and at the end the head from straight above.
func _corpse_sheet(id: String, a: ArchetypeDef) -> void:
	var base: String = "en_" + (ARCH[id] if ARCH.has(id) else id.trim_prefix("en_"))
	var actor: CombatActor = (load("res://scenes/actors/%s.tscn" % base) as PackedScene).instantiate() as CombatActor
	var own: ArchetypeDef = a.duplicate() as ArchetypeDef
	own.model_candidates = ["res://assets/forged/characters/%s/%s.glb" % [id, id]]
	actor.archetype = own
	world_root.add_child(actor)
	actor.global_position = Vector3(0.0, 0.02, 0.0)
	var sk: Skeleton3D = actor.skeleton
	var head: int = sk.find_bone(&"Head")
	sk.skeleton_updated.connect(func() -> void:
		var turn: Basis = sk.global_transform.basis * (sk.get_bone_global_pose(head).basis * sk.get_bone_global_rest(head).basis.inverse()).orthonormalized()
		_drawn_head = Transform3D(turn, sk.global_transform * sk.get_bone_global_pose(head).origin + turn * Vector3(0.0, EYE_UP_M, EYE_FWD_M)))
	await get_tree().create_timer(0.3).timeout
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.damage = 9999.0
	info.stagger = 60.0
	info.part = Enums.BodyPart.TORSO
	info.tags = Enums.TAG_FIRE                       # a Revived stays down
	info.direction = actor.global_basis * Vector3.BACK
	actor.health = 0.0
	actor.die(info)
	var tiles: Array[Image] = []
	var heads: Array[Image] = []
	var t0: int = Time.get_ticks_msec()
	for at_s: float in CORPSE_AT_S:
		await get_tree().create_timer(maxf(0.01, at_s - float(Time.get_ticks_msec() - t0) / 1000.0)).timeout
		var f: Transform3D = _drawn_head
		point_camera(Vector3(2.2, 1.8, 3.0), Vector3(f.origin.x * 0.5, 0.45, f.origin.z * 0.5), 46.0)
		_light(DAY)
		tiles.append(await _grab(2))
		f = _drawn_head
		_look_at_head(f, (f.basis * Vector3.BACK.rotated(Vector3.UP, deg_to_rad(25.0))).normalized())
		heads.append(await _grab(2))
	var last: Transform3D = _drawn_head
	print("[FACE] %s corpse: eyes %.2f m above the ground, face looks %s (y %.2f)" % [id, last.origin.y, "up" if last.basis.z.normalized().y > 0.3 else ("down" if last.basis.z.normalized().y < -0.3 else "sideways"), last.basis.z.normalized().y])
	point_camera(last.origin + Vector3(0.9, 1.6, 0.9), last.origin, 34.0)
	tiles.append(await _grab(2))
	_look_at_head(last, Vector3(0.05, 1.0, 0.05).normalized())
	heads.append(await _grab(2))
	tiles.append_array(heads)
	_tile_sheet("%s_corpse_%s" % [id, _tag], tiles, CORPSE_AT_S.size() + 1, MOTION_TILE)
	actor.queue_free()
	await get_tree().process_frame


func _look_at_head(f: Transform3D, dir: Vector3) -> void:
	var from: Vector3 = f.origin + dir * FACE_DIST_M * f.basis.get_scale().y
	from.y = maxf(from.y, 0.08)
	camera.global_position = from
	camera.look_at(f.origin, Vector3.UP if absf((f.origin - from).normalized().y) < 0.95 else Vector3.RIGHT)
	camera.fov = 36.0


func _line_shots() -> void:
	var a: Array[String] = _ids.slice(0, (_ids.size() + 1) / 2)
	var b: Array[String] = _ids.slice((_ids.size() + 1) / 2)
	var page: int = 0
	for ids: Array[String] in [a, b]:
		page += 1
		var subs: Array[Node3D] = []
		for k: int in range(ids.size()):
			var s: Node3D = _spawn_at(ids[k], Vector3((float(k) - float(ids.size() - 1) * 0.5) * 1.5, 0.0, -LINE_DIST_M), 0.0)
			if s == null:
				continue
			var arch: ArchetypeDef = _arch(ids[k])
			_seek(_player(s, arch), _clip(arch, &"idle"), 0.2)
			subs.append(s)
		point_camera(Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.2, -LINE_DIST_M), 35.0)
		for h: float in [DAY, NIGHT]:
			apply_hour(h)
			_lantern.visible = h == NIGHT
			_lantern.omni_range = 45.0
			_lantern.light_energy = 60.0
			_lantern.global_position = Vector3(0.0, 2.2, -LINE_DIST_M + 8.0)
			await save_shot("line20_%s_%d_%s" % ["day" if h == DAY else "night", page, _tag])
		apply_hour(DAY)
		_lantern.visible = false
		var black: StandardMaterial3D = StandardMaterial3D.new()
		black.albedo_color = Color.BLACK
		black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		black.cull_mode = BaseMaterial3D.CULL_DISABLED
		for s: Node3D in subs:
			for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = black
		await save_shot("line20_shapes_%d_%s" % [page, _tag])
		for s: Node3D in subs:
			s.free()
	_lantern.omni_range = 10.0
	_lantern.light_energy = 6.0
