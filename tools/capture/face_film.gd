class_name FaceFilm
extends CaptureRunner
## A villager whose face moves (FaceMoves), filmed close: the real CombatActor in the combat arena, struck by real blows.
##   python tools/gd.py capture face_film --out <dir> --size=960x540 --fixed-fps=60 --shot=calm,hit,flee,death|stills [--id=en_folk_priest[,…]] [--hour=10] [--every=3]
## Pictures <id>_<shot>_%04d.jpg, one every `every` ticks. stills: the resting face and the four moves, held, as <id>_<move>_<yaw>.png
## (--moves=rest,scream --yaw=0,40; --settle: frames drawn before each is kept; --fov=18 films the face alone).

const EYE_UP_M: float = 0.095                  # Head bone to the eyes on the library head
const EYE_FWD_M: float = 0.06
const SECS: Dictionary[String, float] = {"calm": 3.5, "hit": 3.4, "flee": 3.1, "death": 2.4}

var _arena: CombatArena
var _p: Player
var _who: CombatActor
var _id: String = ""                         # who is filmed: the scene in scenes/actors
var _at: Vector3 = Vector3.ZERO              # the camera's smoothed aim
var _head: Transform3D = Transform3D.IDENTITY   # the Head bone as last posed: a ragdoll's pose is only there inside skeleton_updated


func _build_scene() -> void:
	_draw(false)
	Game.new_game(7)
	get_tree().physics_interpolation = false
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	hour = arg("hour", "10").to_float()
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(hour)
	apply_hour(hour)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.visible = false
	BloodFx.ensure(world_root)
	var kind: ArchetypeDef = load("res://content/actors/arch_villager.tres") as ArchetypeDef
	kind.models.clear()                        # in memory only: the body of the scene is worn, not one drawn from the list
	kind.model_candidates.clear()
	(Content.actor(&"en_villager") as ActorDef).weapon_id = &""      # no pitchfork before the lens
	camera.make_current()


func _run_shots() -> void:
	for id: String in arg("id", "en_folk_priest").split(","):
		_id = id
		for shot: String in arg("shot", "calm,hit,flee,death").split(","):
			await _open(shot)
			if shot == "stills":
				await _stills()
			else:
				await _film(shot)
			_who.free()


func _open(shot: String) -> void:
	var here: Vector3 = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_who = (load("res://scenes/actors/%s.tscn" % _id) as PackedScene).instantiate() as CombatActor
	_who.position = here
	var to_sun: Vector3 = sun.global_transform.basis.z if sun != null else Vector3.BACK
	_who.rotation.y = atan2(-to_sun.x, -to_sun.z) + 0.5
	_arena.add_child(_who)
	_who.skeleton.skeleton_updated.connect(_note_head)
	_note_head()
	var behind: float = 1.6 if shot == "flee" else 9.0
	_p.global_position = here - _who.forward() * behind if shot == "flee" else here + _who.forward() * behind
	_at = Vector3.ZERO
	if shot != "flee":
		_who.brain._enter(Brain.S.DISABLED)          # he stands where he is, whatever he sees
		_who.play(&"idle")
	_draw(false)
	for i: int in range(40):
		await get_tree().physics_frame
		_follow(shot)                                # near him already, or the first pictures show his light mesh (BodyDistance)


## Without a graphics card each drawn picture costs seconds: only those that are kept are drawn.
func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _film(shot: String) -> void:
	var every: int = arg("every", "3").to_int()
	var frame: int = 0
	if shot == "flee":
		_who.brain._enter(Brain.S.FLEE)
	for tick: int in range(roundi(SECS[shot] * 60.0)):
		if shot == "hit" and tick == 50:
			_strike(6.0, 4.0, Enums.BodyPart.TORSO)
		if shot == "hit" and tick == 135:
			_strike(9.0, 100.0, Enums.BodyPart.ARM_L)
		if shot == "death" and tick == 30:
			_strike(400.0, 60.0, Enums.BodyPart.TORSO)
		await get_tree().physics_frame
		_follow(shot)
		var draw: bool = tick % every == 0
		_draw(draw)
		if draw:
			await RenderingServer.frame_post_draw
			viewport.get_texture().get_image().save_jpg(out_dir.path_join("%s_%s_%04d.jpg" % [_id, shot, frame]), 0.92)
			frame += 1
	print("[CAPTURE] face_film %s %s frames=%d" % [_id, shot, frame])


func _strike(damage: float, stagger: float, part: Enums.BodyPart) -> void:
	var h: HitInfo = HitInfo.new()
	h.attacker_id = &"player"
	h.damage = damage
	h.stagger = stagger
	h.part = part
	h.tags = Enums.TAG_SLASH
	h.direction = -_who.forward()
	h.point = _who.global_position + Vector3(0.0, 1.2, 0.0) + _who.forward() * 0.15
	EnemyHit.land(h, _who, _p, _who.rules)


func _note_head() -> void:
	var sk: Skeleton3D = _who.skeleton
	_head = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"Head"))


func _face() -> Transform3D:
	var sk: Skeleton3D = _who.skeleton
	var b: int = sk.find_bone(&"Head")
	var world: Basis = (_head.basis * sk.get_bone_global_rest(b).basis.inverse()).orthonormalized()
	return Transform3D(world, _head.origin + world * Vector3(0.0, EYE_UP_M - 0.03, EYE_FWD_M))


func _follow(shot: String) -> void:
	var face: Transform3D = _face()
	if _at == Vector3.ZERO:
		_at = face.origin
	_at = _at.lerp(face.origin, 0.6 if shot == "flee" else 0.25)
	var out: Vector3 = _who.forward()
	var far: float = 0.95
	var fov: float = arg("fov", "30").to_float()
	var turn: float = 0.45
	match shot:
		"hit":
			far = 1.25
		"flee":
			far = 1.35
			turn = 0.35
		"death":
			far = 1.4
	var from: Vector3 = _at + out.rotated(Vector3.UP, turn) * far
	if shot == "death":
		from.y = maxf(from.y, 0.5 + _who.global_position.y)
	point_camera(from, _at, fov)


func _stills() -> void:
	var face: FaceMoves = _who.get_node_or_null(NodePath(FaceMoves.NODE_NAME)) as FaceMoves
	if face == null:
		fail("no face that moves on " + _who.name)
		return
	face._next_blink_s = 1000.0
	for name_: String in arg("moves", "rest,fear,pain,scream,blink").split(","):
		var move: int = FaceMoves.NAMES.find(StringName(name_))
		face._left.fill(0.0)
		for i: int in range(100):
			if move >= 0:
				face.act(move as FaceMoves.Move, 1.0)
			await get_tree().physics_frame
		for yaw_: String in arg("yaw", "0,40").split(","):
			var yaw: float = yaw_.to_float()
			var f: Transform3D = _face()
			point_camera(f.origin + f.basis * Vector3.BACK.rotated(Vector3.UP, deg_to_rad(yaw)) * 0.8, f.origin, 30.0)
			_draw(true)
			for i: int in range(arg("settle", "2").to_int()):
				await RenderingServer.frame_post_draw
			viewport.get_texture().get_image().save_png(out_dir.path_join("%s_%s_%d.png" % [_id, name_, roundi(yaw)]))
			_draw(false)
