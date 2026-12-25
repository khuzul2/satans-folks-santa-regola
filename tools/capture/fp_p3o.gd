extends CaptureRunner
## P3-O: the first-person hands of every weapon, full frame (1920x1080), by night with the lantern or by day: idle with each weapon,
## mid-swing, the bow at full draw and its string hand, the crossbow aimed and cranked, the torch, the bandage hold.
## `python tools/gd.py capture fp_p3o --out <dir> [--hour=23|12] [--only=sword_idle,bandage_1s,...]`

const DT: float = 1.0 / 60.0
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const BANDAGE: Array[StringName] = [InputActions.BANDAGE]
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
	for key: String in args.keys():
		if key.begins_with("skin."):                      # a look-dev override of the skin material: --skin.tint=0.5,0.5,0.5 --skin.roughness=0.8
			var mat: ShaderMaterial = _player.combat.rig.arms.mesh.get_surface_override_material(FpArms.SURFACE) as ShaderMaterial
			var parts: PackedStringArray = arg(key).split(",", false)
			if parts.size() == 3:
				mat.set_shader_parameter(StringName(key.substr(5)), Color(parts[0].to_float(), parts[1].to_float(), parts[2].to_float()))
			else:
				mat.set_shader_parameter(StringName(key.substr(5)), arg(key).to_float())
		if key.begins_with("feel."):
			_player.combat.feel.set(key.substr(5), arg(key).to_float())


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
	for i: int in range(3):
		await get_tree().process_frame
	var img: Image = await capture_image(shot_name, 3, false)
	if img.save_png(out_dir.path_join(shot_name + ".png")) != OK:
		fail("could not save " + shot_name)
	else:
		outputs.append(shot_name + ".png")


func _equip(weapon_name: String) -> void:
	_player.combat.equip_slot(SLOTS[weapon_name])
	_restore_lantern()
	_player.global_position = _home
	_player.velocity = Vector3.ZERO
	_player.set_look(0.0, deg_to_rad(-6.0))
	_step(150)
	var rg: FpRig = _player.combat.rig
	print("[P3O] y=%.2f state=%s floor=%s" % [_player.global_position.y, str(_player.state_id), str(_player.is_on_floor())])
	print("[P3O] equip %s offkind=%d rig.lantern=%s held=%s t=%.2f palm_l=%s grip=%s gap=%.3f clamped=%s" % [weapon_name, _player.off_hand.kind, str(rg.lantern != null), str(_player.lantern.held), _player.lantern.animation_progress(), str(rg.arms.palm_world(&"l")), str(_player.lantern.global_transform * rg.feel.lantern_grip), rg.arms.sides[&"l"].grip_gap, str(rg.arms.sides[&"l"].clamped)])


## A two-hander (pitchfork, bow, crossbow) drops the light and the game leaves it on the ground until it is picked up: P3-K's captures of the later
## weapons therefore showed no lantern and no left hand. The capture picks the lantern up again when the weapon is one-handed.
func _restore_lantern() -> void:
	var oh: OffHand = _player.off_hand
	if _player.combat.weapon.hands >= 2 or oh.is_two_handed_weapon():
		return
	for d: DroppedLight in oh.dropped.duplicate():
		oh.pick_up(d)
	if oh.kind != OffHand.Kind.LANTERN and not oh.owned.has(OffHand.Kind.LANTERN):
		oh.owned.append(OffHand.Kind.LANTERN)
	if oh.kind == OffHand.Kind.NONE:
		oh.select(OffHand.Kind.LANTERN)
	_player.lantern.set("_t", 1.0)          # the lantern is raised by _process in real time: a stepped capture does not wait for it
	_player.lantern._process(0.016)


func _swing(w: String) -> void:
	_equip(w)
	_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
	_until_phase(PlayerCombat.Phase.ACTIVE, 60)
	_step(2)
	await _shoot(w + "_swing")
	_step(150)


## Close-ups of a hand by a side camera (the viewmodel projection is for the player's own view only: it is off for these).
func _close(shot_name: String, side: StringName) -> void:
	var rig: FpRig = _player.combat.rig
	var saved: Vector4 = rig.viewmodel_params
	rig.viewmodel_params = Vector4.ZERO
	rig.mark_viewmodel(_player.camera)
	var sk: Skeleton3D = rig.arms.skeleton
	var a: FpArms.ArmSide = rig.arms.sides[side]
	var at: Vector3 = rig.arms.palm_world(side)
	var basis: Basis = _player.camera.global_transform.basis
	var views: Dictionary = {"side": Vector3(0.42, 0.04, 0.05), "top": Vector3(0.05, 0.42, 0.1), "front": Vector3(0.02, 0.0, -0.45), "back": Vector3(0.05, 0.1, 0.4)}
	for v: String in arg("views", "side,top,front").split(",", false):
		var cam: Camera3D = Camera3D.new()
		cam.fov = 40.0
		cam.near = 0.02
		world_root.add_child(cam)
		var from: Vector3 = views[v]
		if side == &"l":
			from.x = -from.x
		cam.global_position = at + basis * from
		cam.look_at(at, Vector3.UP)
		cam.make_current()
		await _shoot("%s_%s" % [shot_name, v])
		cam.queue_free()
	_player.camera.make_current()
	rig.viewmodel_params = saved
	rig.mark_viewmodel(_player.camera)
	print("[P3O] close %s palm=%s gap=%.4f clamped=%s" % [shot_name, str(at), a.grip_gap, str(a.clamped)])


func _run_shots() -> void:
	for w: String in ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow"]:
		if _wanted(w + "_close"):
			_equip(w)
			await _close(w + "_close", &"r")
	if _wanted("lantern_close"):
		_equip("sword")
		await _close("lantern_close", &"l")
	for w: String in ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow"]:
		if _wanted(w + "_idle"):
			_equip(w)
			await _shoot(w + "_idle")
	for w: String in ["knife", "pitchfork", "club", "handaxe", "sword"]:
		if _wanted(w + "_swing"):
			await _swing(w)
	for w: String in ["club", "handaxe"]:
		if _wanted(w + "_heavy"):
			_equip(w)
			_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
			var done: int = 1
			for f: int in [10, 18, 26, 34, 42]:
				_step(f - done, PlayerCommand.make(Vector2.ZERO, ATTACK) if f <= 34 else PlayerCommand.new())   # let go after the full charge
				done = f
				await _shoot("%s_heavy_%d" % [w, f])
			_step(200)
	if _wanted("bow_draw"):
		_equip("bow")
		var t: RangedTuning = Projectile.tuning()
		var release: int = roundi((t.bow_nock_s + t.bow_draw_s + 0.35) / DT)
		_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
		_step(release - 8, PlayerCommand.make(Vector2.ZERO, ATTACK))
		var cam_inv: Transform3D = _player.camera.global_transform.affine_inverse()
		var rg: FpRig = _player.combat.rig
		print("[P3O] bow_draw palm_l=%s palm_r=%s anchor=%s arrow=%s" % [str(cam_inv * rg.arms.palm_world(&"l")), str(cam_inv * rg.arms.palm_world(&"r")), str(cam_inv * rg.anchor.global_position), str(rg.model.get_node_or_null("NockedArrow") != null)])
		await _shoot("bow_draw")
		_step(100)
	if _wanted("bow_half"):
		_equip("bow")
		_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
		_step(30, PlayerCommand.make(Vector2.ZERO, ATTACK))
		await _shoot("bow_half")
		_step(100)
	if _wanted("crossbow_aim"):
		_equip("crossbow")
		var t2: RangedTuning = Projectile.tuning()
		_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
		_step(roundi(t2.crank_s / DT) + 6)
		_step(40, PlayerCommand.make(Vector2.ZERO, BLOCK))
		await _shoot("crossbow_aim")
		_step(60)
	for f: int in [30, 60, 100]:
		if _wanted("crank_%d" % f):
			_equip("crossbow")
			_step(1, PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
			_step(f)
			await _shoot("crank_%d" % f)
			_step(300)
	if _wanted("torch_sword"):
		_equip("sword")
		_player.off_hand.grant(OffHand.Kind.TORCH)
		_player.off_hand.select(OffHand.Kind.TORCH)
		_step(40)
		for i: int in range(4):
			await get_tree().process_frame
		_step(30)
		await _shoot("torch_sword")
		_player.off_hand.select(OffHand.Kind.LANTERN)
		_step(40)
	if _wanted("bandage_close"):
		_equip("sword")
		Game.state.player.bandage_charge = 3
		_player.wounds._set_points(3)
		_step(1, PlayerCommand.make(Vector2.ZERO, BANDAGE, BANDAGE))
		_step(240, PlayerCommand.make(Vector2.ZERO, [], BANDAGE))
		var bw: Node3D = _player.combat.rig.arms.bandage_wrap
		var wm: MeshInstance3D = bw.get_child(0) as MeshInstance3D
		print("[P3O] wrap vis=%s scale=%s gpos=%s ratio=%.2f vm=%s cam=%s" % [str(bw.is_visible_in_tree()), str(bw.scale), str(bw.global_position), _player.wounds.bandage_ratio(), str(wm.get_instance_shader_parameter(&"vm_params")), str(_player.camera.global_position)])
		await _close("bandage_close", &"l")
		_player.wounds.cancel_bandage()
		_step(30)
	for sec: int in [1, 2, 5]:
		if _wanted("bandage_%ds" % sec):
			_equip("sword")
			Game.state.player.bandage_charge = 3
			_player.wounds._set_points(3)
			_step(1, PlayerCommand.make(Vector2.ZERO, BANDAGE, BANDAGE))
			_step(sec * 60, PlayerCommand.make(Vector2.ZERO, [], BANDAGE))
			print("[P3O] bandage state=%s bandaging=%s" % [str(_player.state_id), str(_player.wounds.bandaging)])
			await _shoot("bandage_%ds" % sec)
			_step(1)
			_player.wounds.cancel_bandage()
			_step(30)
