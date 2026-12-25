extends CaptureRunner
## Film strips of death ragdolls by day: from the side and from the attacker's eyes, 8 moments after the killing blow.
## One sheet per case: <case>.png (rows 1-2 side, rows 3-4 eyes). --only=<case,...>  --hour=12  (--clip=<suffix>: frames instead, see _clip)
## --no-settle: long skirts keep their stiff shape (before and after on the same fall). --laid: laid out dead by the death clip
## (a corpse of a rebuilt valley, CombatActor.lie_dead) instead of killed.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const TIMES: Array[float] = [0.0, 0.1, 0.2, 0.35, 0.5, 0.75, 1.0, 2.0]
## [case, enemy, part, move id, tags, blow height, swing side, swing up, walking, turned deg (180: struck from behind), villager body]
const CASES: Array[Array] = [
	["club_head", &"en_brigand", Enums.BodyPart.HEAD, &"mv_club_light_1", Enums.TAG_BLUNT, 1.65, 0.7, -0.5, false, 0.0, -1],
	["club_leg", &"en_brigand", Enums.BodyPart.LEG_L, &"mv_club_light_1", Enums.TAG_BLUNT, 0.55, 0.9, 0.0, false, 0.0, -1],
	["club_body", &"en_brigand", Enums.BodyPart.TORSO, &"mv_club_heavy", Enums.TAG_BLUNT, 1.2, 0.4, 0.1, false, 0.0, -1],
	["sword_chest", &"en_brigand", Enums.BodyPart.TORSO, &"mv_sword_light_1", Enums.TAG_SLASH, 1.3, 0.9, -0.3, false, 0.0, -1],
	["fork_belly", &"en_brigand", Enums.BodyPart.TORSO, &"mv_pitchfork_light_1", Enums.TAG_PIERCE, 1.05, 0.0, 0.8, false, 0.0, -1],
	["knife_behind", &"en_brigand", Enums.BodyPart.TORSO, &"mv_knife_light_1", Enums.TAG_SLASH | Enums.TAG_PIERCE, 1.25, 0.0, 0.0, false, 180.0, -1],
	["bolt_chest", &"en_brigand", Enums.BodyPart.TORSO, &"wpn_crossbow", Enums.TAG_PIERCE, 1.3, 0.0, 0.0, false, 0.0, -1],
	["walking", &"en_brigand", Enums.BodyPart.TORSO, &"mv_sword_light_1", Enums.TAG_SLASH, 1.3, 0.9, -0.3, true, 0.0, -1],
	["sword_arm", &"en_brigand", Enums.BodyPart.ARM_R, &"mv_sword_light_1", Enums.TAG_SLASH, 1.3, 0.9, -0.3, false, 0.0, -1],
	["club_side", &"en_brigand", Enums.BodyPart.TORSO, &"mv_club_heavy", Enums.TAG_BLUNT, 1.2, 0.4, 0.1, false, 90.0, -1],
	["skirt_club_head", &"en_villager", Enums.BodyPart.HEAD, &"mv_club_light_1", Enums.TAG_BLUNT, 1.55, 0.7, -0.5, false, 0.0, 3],
	["skirt_sword", &"en_villager", Enums.BodyPart.TORSO, &"mv_sword_light_1", Enums.TAG_SLASH, 1.2, 0.9, -0.3, false, 0.0, 3],
	["skirt_b_club_body", &"en_villager", Enums.BodyPart.TORSO, &"mv_club_heavy", Enums.TAG_BLUNT, 1.15, 0.4, 0.1, false, 0.0, 4],
	["watch_behind", &"en_watchman", Enums.BodyPart.TORSO, &"mv_sword_light_1", Enums.TAG_SLASH, 1.3, 0.9, -0.3, false, 180.0, -1],
]

var _arena: CombatArena
var _p: Player


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_arena.hour = hour
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.visible = false
	for layer: Node in _p.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	camera.current = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	world_root.process_mode = Node.PROCESS_MODE_PAUSABLE


func _wait(n: int) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED    # software rendering: draw only what is kept
	for i: int in range(n):
		await get_tree().physics_frame


func _run_shots() -> void:
	if arg("no-settle") != "":
		RagdollTuning.load_default().settle_knee_m = 10.0         # nothing is that high: the cloth is left alone
	var only: String = arg("only")
	var base: Vector3 = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.global_position = base
	await _wait(20)
	var n: int = 0
	for c: Array in CASES:
		n += 1
		var label: String = c[0]
		if only != "" and not only.split(",").has(label):
			continue
		await _case(c, base + Vector3(2.5 * float(n % 3) - 2.5, 0.0, 0.0))


func _case(c: Array, spot: Vector3) -> void:
	var label: String = c[0]
	var walking: bool = c[8]
	var turned: float = c[9]
	var body: int = c[10]
	_p.global_position = spot
	var id: StringName = c[1]
	var far: float = 6.0 if walking else 1.9
	var foe: CombatActor = YardFights.spawn_one(_arena, id, spot + Vector3(0.0, 0.0, -far), spot, maxi(body, 0))
	await _wait(30)
	if walking:
		for i: int in range(600):
			await get_tree().physics_frame
			if foe.horizontal_speed() > 0.8 and foe.distance_to_target() < 3.2:
				break
	foe.set_physics_process(false)
	foe.velocity = foe.velocity if walking else Vector3.ZERO
	if turned != 0.0:
		foe.rotation.y += deg_to_rad(turned)
		await _wait(20)
	var away: Vector3 = foe.global_position - _p.global_position
	away = Vector3(away.x, 0.0, away.z).normalized()
	var right: Vector3 = away.cross(Vector3.UP)
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.move_id = c[3]
	info.tags = c[4]
	info.part = c[2]
	info.kind = Enums.MoveKind.SHOT if label.begins_with("bolt") else Enums.MoveKind.LIGHT
	info.damage = 40.0
	info.stagger = 50.0
	var side: float = c[6]
	var up: float = c[7]
	info.direction = (away + right * side + Vector3.UP * up).normalized()
	var h: float = c[5]
	info.point = foe.global_position + Vector3.UP * h - away * 0.14 + (right * -0.1 if info.part == Enums.BodyPart.LEG_L else Vector3.ZERO)
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = info.part
	result.killed = true
	var mid: Vector3 = foe.global_position + away * (-1.2 if walking else 0.4)
	var eye: Vector3 = _p.global_position + Vector3.UP * 1.6
	foe.set_physics_process(true)
	foe.health = 0.0
	if arg("laid") != "":
		foe.lie_dead()
	else:
		foe.die(info, result)
	if arg("clip") != "":
		await _clip(label, arg("clip"), mid, right)
		foe.queue_free()
		await _wait(5)
		return
	var cell: Vector2i = size / 2
	var sheet: Image = Image.create_empty(cell.x * 4, cell.y * 4, false, Image.FORMAT_RGBA8)
	var at: int = 0
	for k: int in range(TIMES.size()):
		var want: int = roundi(TIMES[k] * 60.0)
		get_tree().paused = false
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		while at < want:
			await get_tree().physics_frame
			at += 1
		get_tree().paused = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for view: int in range(2):
			if view == 0:
				point_camera(mid + right * 3.1 + Vector3.UP * 1.25, mid + Vector3.UP * 0.7, 46.0)
			else:
				point_camera(eye, mid + Vector3.UP * 0.75, 62.0)
			for i: int in range(2):
				await RenderingServer.frame_post_draw
			var image: Image = viewport.get_texture().get_image()
			image.resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR)
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, cell), Vector2i((k % 4) * cell.x, (view * 2 + k / 4) * cell.y))
	get_tree().paused = false
	sheet.save_png(out_dir.path_join(label + ".png"))
	print("[CAPTURE] ", label)
	foe.queue_free()
	await _wait(5)


## --clip=<suffix>: the side view alone, 2 s at 30 frames a second, into <out>/<case>_<suffix>/0000.png ...
func _clip(label: String, suffix: String, mid: Vector3, right: Vector3) -> void:
	var dir: String = out_dir.path_join(label + "_" + suffix)
	DirAccess.make_dir_recursive_absolute(dir)
	point_camera(mid + right * 3.1 + Vector3.UP * 1.25, mid + Vector3.UP * 0.7, 46.0)
	for k: int in range(60):
		get_tree().paused = false
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for i: int in range(2 if k > 0 else 0):
			await get_tree().physics_frame
		get_tree().paused = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for i: int in range(2):
			await RenderingServer.frame_post_draw
		viewport.get_texture().get_image().save_png(dir.path_join("%04d.png" % k))
	get_tree().paused = false
	print("[CAPTURE] ", dir)
