extends CaptureRunner
## The blows of an enemy as the player meets them: one row per AttackDef, columns at the guard, half way up the windup, its top (the hold), in the
## strike, at the end of the hit window and in the recovery, timed by the brain's own plan (WindupProfile). Two images: <name>_eye.png from the
## player's eyes (--dist=1.5 metres from the body, 1.62 up, --fov=75) and <name>_side.png from the body's right front.
## Args: --actor=en_villager [--attacks=sweep,chop] [--dist=1.5] [--fov=75] [--tile=320] [--name=blows] [--hour=12]

const DT: float = 1.0 / 60.0
const EYE_M: float = 1.62

var _actor: CombatActor


func _ready() -> void:
	size = Vector2i(320, 320)
	super._ready()


func _build_scene() -> void:
	use_fog = false
	apply_hour(hour)
	CaptureDemo.ground(world_root, 30.0)
	_actor = instance_subject("res://scenes/actors/%s.tscn" % arg("actor", "en_villager")) as CombatActor
	if _actor == null or _actor.animator == null:
		fail("no CombatActor with an animator")
		return
	_actor.set_physics_process(false)
	_actor.set_process(false)
	_actor.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func _run_shots() -> void:
	var wanted: PackedStringArray = arg("attacks", "").split(",", false)
	var list: Array[AttackDef] = []
	for atk: AttackDef in _actor.archetype.attacks:
		if wanted.is_empty() or wanted.has(String(atk.id)):
			list.append(atk)
	var tile: int = arg("tile", "320").to_int()
	var dist: float = arg("dist", "1.5").to_float()
	for view: String in ["eye", "side"]:
		if view == "eye":
			point_camera(Vector3(0.0, EYE_M, -dist), Vector3(0.0, EYE_M - 0.25, 0.0), arg("fov", "75").to_float())
		else:
			point_camera(Vector3(2.9, 1.5, -2.6), Vector3(0.0, 1.0, -0.35), 42.0)
		var sheet: Image = null
		for row: int in range(list.size()):
			var atk: AttackDef = list[row]
			var plan: Brain.Plan = _actor.brain._plan(atk)
			var prof: WindupProfile = WindupProfile.build(atk.windup_s, plan.hit_s, plan.apex_s, null, _actor.archetype.hold_drift)
			var up: float = prof.ease_s
			var w: float = atk.windup_s
			var times: Array[float] = [0.0, up * 0.5, up + prof.hold_s * 0.9, w - prof.strike_s * 0.35, w + plan.active * 0.4, w + plan.active, w + plan.active + plan.recover * 0.45]
			if sheet == null:
				sheet = Image.create(tile * times.size(), tile * list.size(), false, Image.FORMAT_RGBA8)
			for col: int in range(times.size()):
				_pose(atk, prof, times[col])
				var img: Image = await capture_image("tmp", 2, false)
				img.convert(Image.FORMAT_RGBA8)
				img.resize(tile, tile, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(img, Rect2i(0, 0, tile, tile), Vector2i(col * tile, row * tile))
			print("[BLOWS] row %d %s clip=%s windup=%.2f active=%.2f recover=%.2f reach=%.2f arc=%.0f" % [row, atk.id, atk.clip, w, plan.active, plan.recover, atk.reach_m, atk.arc_deg])
		var file: String = "%s_%s.png" % [arg("name", "blows"), view]
		if sheet == null or sheet.save_png(out_dir.path_join(file)) != OK:
			fail("could not save " + file)
		else:
			outputs.append(file)


func _pose(atk: AttackDef, prof: WindupProfile, t: float) -> void:
	var at: float = prof.clip_time(t) if t < prof.wind_s else prof.hit_s + (t - prof.wind_s)
	_actor.animator.play(atk.clip, 1.0, true)
	_actor.animator.tick(5.0)
	_actor.animator.tree.advance(0.0)
	_actor.animator.tree.advance(at)
	if _actor.torch_grip != null:
		_actor.torch_grip.settle()
