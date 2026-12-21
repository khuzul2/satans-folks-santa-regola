class_name AmbushStagingCapture
extends CaptureRunner
## P3-B proof: the staging of the night ambushes from the player's eyes.
##   python tools/gd.py capture ambush_staging_capture --out <dir> --size=1280x720 --mode=redeyes,revived
## redeyes: before, the darkness falling, the darkness down, the eyes, the mist, the fight, the mist dissolving, the darkness lifting, after.
## revived: one of the Revived clawing out of the earth in front of the player, six frames from the first hand to the stand.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SHOT_TIMEOUT_S: float = 120.0

var _arena: CombatArena
var _p: Player
var _bot: DuelBot
var _dir: WaveDirector
var _frame: int = 0
var _driving: bool = false


func _ready() -> void:
	hour = 23.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(5)
	Rng.configure(5, 1)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	# P3-L: CombatArena sets the Clock to its own `hour` (23, a night yard) when it enters the tree, over the --hour of the run (and new_game
	# has put the clock back to the opening dusk): the arena is told the hour, so a wave by day (--hour=12) is rendered by day.
	_arena.hour = hour
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Settings.subtitles = true
	_p = _arena.spawn()
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.set_look(0.0, 0.0)
	YardFights.arm_off_hand(_p, OffHand.Kind.LANTERN)
	_p.set_lantern_lit(true)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	_bot = DuelBot.new()
	add_child(_bot)
	_bot.arena = _arena
	_bot.player = _p
	_bot.sidestep_skill = 0.5
	_bot.weapon_slot = 5
	_bot._rng = Rng.stream(&"duel_bot")
	for i: int in range(20):
		await get_tree().physics_frame


func _physics_process(_delta: float) -> void:
	if _driving and _dir != null and is_instance_valid(_dir):
		_bot._drive_wave(_dir, _frame)
		_frame += 1
	if Game.state.player.wound_points >= 8:
		Game.set_wounds(0, 0.0)             # a camera, not a duel


func _until(cond: Callable) -> bool:
	var left: int = int(SHOT_TIMEOUT_S / DT)
	while left > 0:
		if cond.call():
			return true
		await get_tree().physics_frame
		left -= 1
	print("[CAPTURE] timeout waiting")
	return false


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _alive_within(radius: float) -> int:
	var n: int = 0
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_alive() and a.global_position.distance_to(_p.global_position) <= radius:
			n += 1
	return n


func _run_shots() -> void:
	var modes: PackedStringArray = arg("mode", "redeyes,revived").split(",")
	if "redeyes" in modes:
		await _red_eyes()
	if "revived" in modes:
		await _revived()
	if "darkstrip" in modes:
		await _dark_strip()
	if "veil" in modes:
		await _veil()
	if "wave" in modes:
		await _wave(StringName(arg("type", "struck")))


func _red_eyes() -> void:
	_dir = WaveDirector.start(_arena, _p, 1.0, WaveDirector.TYPE_RED_EYES)
	_dir.subtitle_host = viewport
	if _dir._subtitle_layer != null:
		_dir._subtitle_layer.reparent(viewport)
	light.force_state(Enums.Weather.CLEAR, shadow_grade)
	var to: Vector3 = _dir.gates()[0] - _p.global_position
	_p.set_look(atan2(-to.x, -to.z), 0.02)
	await save_shot("01_before_darkness")
	await _until(func() -> bool: return _dir.darkness != null and _dir.darkness.amount >= 0.7)
	await save_shot("02_darkness_falling")
	await _until(func() -> bool: return _dir.darkness != null and _dir.darkness.is_down())
	await _frames(30)
	await save_shot("03_darkness_down")
	await _until(func() -> bool: return _dir.tell.visible_marks() >= 3)
	await save_shot("04_eyes_appear")
	await _until(func() -> bool: return _dir.tell.visible_marks() >= _dir.tell.marks.size())
	await _frames(60)
	for e: EyePair in (_dir.tell as TellEyes).pairs:
		if is_instance_valid(e):
			var sp: Vector2 = _p.camera.unproject_position(e.global_position)
			print("[CAPTURE] eye pair at ", e.global_position, " dist ", snappedf(e.global_position.distance_to(_p.global_position), 0.1), " scale ", e.scale.x, " screen ", sp, " behind ", _p.camera.is_position_behind(e.global_position), " open ", e.open)
	await save_shot("05_all_eyes")
	if arg("probe", "0") == "1":
		_dir.darkness.set_amount(0.0)
		await save_shot("05b_probe_no_veil")
		_dir.darkness.set_amount(1.0)
	await _until(func() -> bool: return _dir.mist.strength >= 0.75)
	await save_shot("06_mist_rising")
	await _until(func() -> bool: return _dir.phase == WaveDirector.Phase.BURSTS)
	_driving = true
	await _until(func() -> bool: return _dir.actors.size() >= 4 and _alive_within(7.0) >= 2)
	await save_shot("07_the_shades_attack")
	await _frames(90)
	await save_shot("08_fight")
	_driving = false
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_alive():
			a.die(null)
	for i: int in range(40 * 60):
		if _dir.phase == WaveDirector.Phase.FIGHT:
			break
		await get_tree().physics_frame
		for a: CombatActor in _dir.actors:
			if is_instance_valid(a) and a.is_alive():
				a.die(null)
	await _until(func() -> bool: return _dir.is_done())
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.velocity = Vector3.ZERO
	_p.feed(PlayerCommand.new())
	_p.set_look(atan2(-to.x, -to.z), 0.02)
	await _frames(60)
	await save_shot("09_won_mist_dissolving")
	await _until(func() -> bool: return _dir.post_runner.current() != null and _dir.post_runner.current().kind == AmbushStage.DARKNESS_OUT and _dir.post_runner.progress() >= 0.5)
	await save_shot("10_darkness_lifting")
	await _until(func() -> bool: return _dir.post_runner.finished)
	await _frames(60)
	await save_shot("11_after")


## P3-H: a night ambush without the veil (struck, brigands, revived; --hour=12 for a wave by day): the mist rolling in, the attack, the fight, the mist dissolving.
func _wave(type_id: StringName) -> void:
	_dir = WaveDirector.start(_arena, _p, 1.0, type_id)
	_dir.subtitle_host = viewport
	if _dir._subtitle_layer != null:
		_dir._subtitle_layer.reparent(viewport)
	light.force_state(Enums.Weather.CLEAR, shadow_grade)
	var to: Vector3 = _dir.spawn_gates()[0] - _p.global_position
	_p.set_look(atan2(-to.x, -to.z), 0.02)
	var tag: String = String(type_id)
	await save_shot("%s_01_before" % tag)
	await _until(func() -> bool: return _dir.mist != null and _dir.mist.strength >= 0.4)
	await save_shot("%s_02_mist_rising" % tag)
	await _until(func() -> bool: return _dir.mist.strength >= 0.95)
	await save_shot("%s_03_mist_thick" % tag)
	await _until(func() -> bool: return _dir.phase == WaveDirector.Phase.BURSTS)
	await _until(func() -> bool: return _dir.actors.size() >= 1)
	await save_shot("%s_04_spawn" % tag)
	if _dir.type.rises:
		# the player stands and watches the first rise (the bot does not yet fight): hands, head and torso, then it stands
		for k: int in range(4):
			await _frames(40)
			await save_shot("%s_04r%d_rise" % [tag, k + 1])
	_driving = true
	await _frames(45)
	await save_shot("%s_04b_emerging" % tag)
	await _frames(45)
	await save_shot("%s_04c_emerging" % tag)
	await _until(func() -> bool: return _dir.actors.size() >= 4 and _alive_within(7.0) >= 2)
	await save_shot("%s_04d_attack" % tag)
	await _frames(90)
	await save_shot("%s_05_fight" % tag)
	_driving = false
	for i: int in range(40 * 60):
		if _dir.phase == WaveDirector.Phase.FIGHT:
			break
		await get_tree().physics_frame
		for a: CombatActor in _dir.actors:
			if is_instance_valid(a) and a.is_alive():
				a.die(null)
	for a: CombatActor in _dir.actors:
		if is_instance_valid(a) and a.is_alive():
			a.die(null)
	await _until(func() -> bool: return _dir.mist != null and _dir.mist._dying)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.velocity = Vector3.ZERO
	_p.feed(PlayerCommand.new())
	_p.set_look(atan2(-to.x, -to.z), 0.02)
	await _frames(100)
	await save_shot("%s_06_dissolving" % tag)
	await _until(func() -> bool: return _dir.is_done())
	await _frames(60)
	await save_shot("%s_07_after" % tag)


func _revived() -> void:
	if _dir != null and is_instance_valid(_dir):
		_dir.queue_free()
		await _frames(5)
	for old: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		old.queue_free()
	_p.feed(PlayerCommand.new())
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 0.0)
	_p.set_look(0.0, 0.0)
	var at: Vector3 = _p.global_position + Vector3(0.0, 0.0, -4.0)
	var space: PhysicsDirectSpaceState3D = _arena.get_world_3d().direct_space_state
	var ground: Vector3 = WaveDirector.ground_at(space, at)
	var a: CombatActor = EnemySpawner.spawn(_arena, &"en_revived", ground if ground != Vector3.INF else at, false, _p.global_position)
	await _frames(5)
	_p.camera.current = false
	camera.make_current()
	var foot: Vector3 = a.global_position
	point_camera(foot + Vector3(2.6, 1.3, 2.6), foot + Vector3(0.0, 0.9, 0.0), 55.0)
	a.begin_rise(3.2, true, 0.0)
	var marks: Array[float] = [0.04, 0.2, 0.38, 0.55, 0.72, 0.92]
	var i: int = 0
	for m: float in marks:
		await _until(func() -> bool: return a.rise_progress() >= m or a.body == CombatActor.Body.LIVE)
		i += 1
		print("[CAPTURE] rise p=", snappedf(a.rise_progress(), 0.01), " model y ", snappedf(a.model_root.position.y, 0.01), " pos ", a.global_position)
		await save_shot("rise_%d_p%02d" % [i, int(m * 100.0)])


## P3-P: the darkness falling, from the player's eyes at a lit yard: the sky and the ground go down together (no hard band).
func _dark_strip() -> void:
	var tuning: AmbushTuning = AmbushTuning.load_default()
	if arg("sky_h", "") != "":
		tuning.darkness_sky_horizon_m = arg("sky_h").to_float()          # --sky_h=1500 --sky_z=500: the P3-L values, for a before strip
		tuning.darkness_sky_zenith_m = arg("sky_z", "500").to_float()
	var d: AmbushDarkness = AmbushDarkness.make(_p, tuning)
	light.force_state(Enums.Weather.CLEAR, shadow_grade)
	_p.set_look(float(arg("yaw", "0.0")), 0.02)
	var amounts: PackedStringArray = arg("amounts", "0,0.3,0.5,0.65,0.8,0.9,1").split(",")
	var i: int = 0
	for a: String in amounts:
		d.set_amount(a.to_float())
		await _frames(6)
		await save_shot("dark_%d_a%03d" % [i, int(a.to_float() * 100.0)])
		i += 1


## Proof of the veil alone: a pair of eyes 22 m ahead and a lit post, the darkness down.
func _veil() -> void:
	var tuning: AmbushTuning = AmbushTuning.load_default()
	var d: AmbushDarkness = AmbushDarkness.make(_p, tuning)
	d.set_amount(1.0)
	var e: EyePair = EyePair.make(Color(1.0, 0.07, 0.03, 1.0), 0.06)
	_arena.add_child(e)
	e.global_position = _p.global_position + Vector3(0.0, 1.6, -22.0)
	e.scale = Vector3.ONE * 3.6
	await _frames(10)
	await save_shot("veil_eyes")
	d.set_amount(0.0)
	await save_shot("veil_off")
