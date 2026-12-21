extends CaptureRunner
## AN-5 evidence: how an NPC takes a blow. One humanoid (--actor=en_watchman) is hit from its left, from its right and from the front, and then
## once during an attack windup, through the same call the game uses (CombatActor._react_to_blow); the real ActorAnimator is stepped by hand at
## 60 Hz. Output: <name>_cam<N>.png, rows = scenarios, columns = the seconds after the blow (--times=0,0.05,0.1,0.18,0.3,0.45), one image per
## camera (0 = three-quarter front, 1 = from the side). The attack row is followed by the same attack unhit (control row). --attack=<AttackDef id>.
## Args: --actor=en_watchman --attack=slash --tile=300 --name=hit_react

const DT: float = 1.0 / 60.0
const BASE_FRAMES: int = 40

var _actor: CombatActor
var _times: Array[float] = [0.0, 0.05, 0.1, 0.18, 0.3, 0.45]


func _ready() -> void:
	size = Vector2i(360, 480)
	super._ready()


func _build_scene() -> void:
	use_fog = false
	apply_hour(hour)
	CaptureDemo.ground(world_root, 30.0)
	if arg("times", "") != "":
		_times.clear()
		for t: String in arg("times", "").split(","):
			_times.append(t.to_float())


func _spawn() -> void:
	if _actor != null:
		_actor.free()
	_actor = instance_subject("res://scenes/actors/%s.tscn" % arg("actor", "en_watchman")) as CombatActor
	if _actor == null or _actor.animator == null:
		fail("no CombatActor with an animator")
		return
	_actor.set_physics_process(false)
	_actor.set_process(false)
	_actor.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_actor.skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_actor.play(&"idle", 1.0, true)
	_step(BASE_FRAMES)


func _step(n: int) -> void:
	for i: int in range(n):
		_actor.animator.tick(DT)
		_actor.animator.tree.advance(DT)
		if _actor.animator.lean != null:
			_actor.animator.lean.apply_lean()


func _blow(local_dir: Vector3) -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.damage = 25.0
	info.stagger = 40.0
	info.part = Enums.BodyPart.TORSO
	info.direction = _actor.global_basis * local_dir
	var result: HitResult = HitResult.new()
	result.damage_dealt = 25.0
	result.reaction = Enums.Reaction.FLINCH
	result.part = Enums.BodyPart.TORSO
	_actor._react_to_blow(info, result)


func _run_shots() -> void:
	var tile_w: int = arg("tile", "300").to_int()
	var tile_h: int = int(float(tile_w) * float(size.y) / float(size.x))
	var scenarios: Array[Dictionary] = [
		{"name": "from_left", "dir": Vector3.RIGHT},
		{"name": "from_right", "dir": Vector3.LEFT},
		{"name": "from_front", "dir": Vector3.BACK},
		{"name": "attack_hit", "dir": Vector3.BACK, "attack": true},
		{"name": "attack_unhit", "dir": Vector3.ZERO, "attack": true},
	]
	var cam_from: Array[Vector3] = [Vector3(-2.2, 1.7, -3.6), Vector3(4.2, 1.5, 0.0)]
	var look_at: Vector3 = Vector3(0.0, 1.0, 0.0)
	for ci: int in range(cam_from.size()):
		var strip: Image = Image.create(tile_w * _times.size(), tile_h * scenarios.size(), false, Image.FORMAT_RGBA8)
		for si: int in range(scenarios.size()):
			var sc: Dictionary = scenarios[si]
			_spawn()
			if _actor == null:
				return
			point_camera(cam_from[ci], look_at, 40.0)
			var attacking: bool = sc.get("attack", false)
			if attacking:
				var defs: Array[AttackDef] = _actor.archetype.attacks.duplicate()
				var atk: AttackDef = defs[0]
				for d: AttackDef in defs:
					if String(d.id) == arg("attack", "slash"):
						atk = d
				var hs: float = _actor.animator.marker_time(atk.clip, &"hit_start")
				var speed: float = clampf(hs / maxf(atk.windup_s, 0.05), 0.2, 2.5) if hs > 0.0 else 1.0
				_actor.animator.play(atk.clip, speed, true)
				_step(int(atk.windup_s * 0.55 / DT))          # into the windup
			var t_prev: float = 0.0
			var local_dir: Vector3 = sc["dir"]
			if local_dir != Vector3.ZERO:
				_blow(local_dir)
			for ti: int in range(_times.size()):
				_step(maxi(roundi((_times[ti] - t_prev) / DT), 0 if ti == 0 else 1))
				t_prev = _times[ti]
				var img: Image = await capture_image("tmp", 2, false)
				img.convert(Image.FORMAT_RGBA8)
				img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
				strip.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i(ti * tile_w, si * tile_h))
		var file: String = "%s_cam%d.png" % [arg("name", "hit_react"), ci]
		if strip.save_png(out_dir.path_join(file)) != OK:
			fail("could not save " + file)
		else:
			outputs.append(file)
