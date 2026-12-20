extends CaptureRunner
## P3-G: full-frame shots of the first-person hands (night with the lantern, or by day): idle with each weapon, walking, mid-swing, the bow
## at full draw, the crossbow aimed. One PNG per shot, 1920x1080 by default.
## `python tools/gd.py capture fp_viewmodel --out <dir> [--hour=23] [--vm=0 (the world camera, for the before pictures)] [--only=sword_idle,bow_draw,...]`

const DT: float = 1.0 / 60.0
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const NONE: Array[StringName] = []
const SLOTS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4, "bow": 5, "crossbow": 6}
var _arena: CombatArena
var _player: Player
var _home: Vector3 = Vector3.ZERO


func _build_scene() -> void:
	hour = arg("hour", "23").to_float()
	apply_hour(hour)
	_arena = (load("res://scenes/arenas/combat_arena.tscn") as PackedScene).instantiate() as CombatArena
	_arena.hour = hour
	world_root.add_child(_arena)
	var env: Node = _arena.get_node_or_null("Environment")
	if env != null:
		_arena.remove_child(env)
		env.free()
	_player = _arena.player
	_player.set_physics_process(false)
	var itr: Node = _player.get_node_or_null("PlayerInteractor")
	if itr != null:
		itr.set_physics_process(false)
	_player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.camera.make_current()
	_player.camera.near = 0.03
	var post: Node3D = _arena.get_node("Posts/Post3") as Node3D
	_player.global_position = post.global_position + Vector3(0.0, 0.05, 2.4)
	_home = _player.global_position
	_player.set_look(0.0, deg_to_rad(-6.0))
	for i: int in range(3):
		await get_tree().physics_frame
	_player.feed(PlayerCommand.new())
	_step(30)
	if arg("vm", "1") == "0":
		_player.combat.rig.viewmodel_params = Vector4.ZERO
		_player.combat.rig.mark_viewmodel(_player.camera)
	var feel: CombatFeel = _player.combat.feel
	if arg("vmfov", "") != "" or arg("vmref", "") != "" or arg("vmscale", "") != "":
		var rig: FpRig = _player.combat.rig
		rig.viewmodel_params = Vector4(arg("vmfov", str(feel.vm_fov_deg)).to_float(), arg("vmref", str(feel.vm_ref_depth_m)).to_float(), feel.vm_squash, arg("vmscale", str(feel.vm_scale)).to_float())
		rig.mark_viewmodel(_player.camera)
	for key: String in args.keys():
		if key.begins_with("feel."):
			feel.set(key.substr(5), arg(key).to_float())
	if arg("fov", "") != "":
		_player.camera.fov = arg("fov", "75").to_float()


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)
		var itr: PlayerInteractor = _player.get_node_or_null("PlayerInteractor") as PlayerInteractor
		if itr != null:
			itr._physics_process(DT)


func _until_phase(p: PlayerCombat.Phase, limit: int, cmd: PlayerCommand = null) -> bool:
	for i: int in range(limit):
		_step(1, cmd)
		if _player.combat.phase == p:
			return true
	return false


func _wanted(k: String) -> bool:
	var only: String = arg("only", "")
	return only == "" or k in only.split(",", false)


func _shoot(shot_name: String) -> void:
	var img: Image = await capture_image(shot_name, 3, false)
	if img.save_png(out_dir.path_join(shot_name + ".png")) != OK:
		fail("could not save " + shot_name)
	else:
		outputs.append(shot_name + ".png")


func _equip(weapon_name: String) -> void:
	_player.combat.equip_slot(SLOTS[weapon_name])
	_player.global_position = _home
	_player.velocity = Vector3.ZERO
	_player.set_look(0.0, deg_to_rad(-6.0))
	_step(70)


func _run_shots() -> void:
	for w: String in ["knife", "club", "handaxe", "sword"]:
		if _wanted(w + "_idle"):
			_equip(w)
			await _shoot(w + "_idle")
	if _wanted("sword_walk"):
		_equip("sword")
		_step(40, PlayerCommand.make(Vector2(0, 1)))
		await _shoot("sword_walk")
	if _wanted("sword_run"):
		_equip("sword")
		var run: Array[StringName] = [InputActions.SPRINT]
		_step(40, PlayerCommand.make(Vector2(0, 1), run))
		await _shoot("sword_run")
	for w: String in ["sword", "club", "handaxe"]:
		if _wanted(w + "_swing"):
			_equip(w)
			_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
			_until_phase(PlayerCombat.Phase.ACTIVE, 60)
			_step(2)
			await _shoot(w + "_swing")
			_step(140)
	if _wanted("bow_draw"):
		_equip("bow")
		var t: RangedTuning = Projectile.tuning()
		var release: int = roundi((t.bow_nock_s + t.bow_draw_s + 0.35) / DT)
		_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
		_step(release - 8, PlayerCommand.make(Vector2.ZERO, ATTACK))
		await _shoot("bow_draw")
		if _wanted("bow_hand"):
			await _shoot_hand("bow_hand_l", "l", Vector3(0.0, 0.1, -0.3))
			await _shoot_hand("bow_hand_l2", "l", Vector3(0.25, 0.1, -0.15))
		_step(100)
	if _wanted("crossbow_aim"):
		_equip("crossbow")
		var t2: RangedTuning = Projectile.tuning()
		_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
		_step(roundi(t2.crank_s / DT) + 6)
		_step(40, PlayerCommand.make(Vector2.ZERO, BLOCK))
		await _shoot("crossbow_aim")
	if _wanted("pitchfork_idle"):
		_equip("pitchfork")
		await _shoot("pitchfork_idle")
	if _wanted("pitchfork_swing"):
		_equip("pitchfork")
		_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
		_until_phase(PlayerCombat.Phase.ACTIVE, 60)
		_step(2)
		await _shoot("pitchfork_swing")


## A close-up of a hand by a side camera (the viewmodel projection is for the player's own view only: it is switched off for these).
func _shoot_hand(shot_name: String, side: String, from: Vector3) -> void:
	var rig: FpRig = _player.combat.rig
	rig.viewmodel_params = Vector4.ZERO
	rig.mark_viewmodel(_player.camera)
	await get_tree().process_frame
	var sk: Skeleton3D = rig.arms.skeleton
	var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_" + side)).origin
	var cam: Camera3D = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.03
	world_root.add_child(cam)
	var basis: Basis = _player.camera.global_transform.basis
	cam.global_position = at + basis * from
	cam.look_at(at, Vector3.UP)
	cam.make_current()
	await _shoot(shot_name)
	_player.camera.make_current()
	cam.queue_free()
	rig.viewmodel_params = Vector4(rig.feel.vm_fov_deg, rig.feel.vm_ref_depth_m, rig.feel.vm_squash, rig.feel.vm_scale)
	rig.mark_viewmodel(_player.camera)
