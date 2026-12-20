extends CaptureRunner
## Filmstrip of a player melee move in the combat arena (M2-02 to M2-04), through the real Player, rig and IK. Time is
## stepped by hand (the player's physics tick is called once per step), so the frames are exact.
## Defence modes: --move=block|parry|riposte|shove|dodge (a blow is delivered through the receiver contract); --offhand=lantern|torch|ward|shield
## Args: --weapon=wpn_sword --move=light_1|light_2|light_3|heavy|chain --frames=10 --tile=480 --dir=fwd|left|right|back
##       --views=fp,side (rows of the strip) --name=<file stem> --hour=23
## Writes <name>.png: one row per view, one column per frame, and prints the arm check of the whole move.

const DT: float = 1.0 / 60.0
var _arena: CombatArena
var _player: Player
var _side: Camera3D
var _cmd_dir: Vector2 = Vector2.ZERO
var _pressed_in_recover: bool = false
var _release_after: int = -1


func _ready() -> void:
	size = Vector2i(960, 540)
	super._ready()


func _build_scene() -> void:
	hour = arg("hour", "23").to_float()
	apply_hour(hour)
	var packed: PackedScene = load("res://scenes/arenas/combat_arena.tscn") as PackedScene
	_arena = packed.instantiate() as CombatArena
	_arena.hour = hour
	world_root.add_child(_arena)
	var env: Node = _arena.get_node_or_null("Environment")
	if env != null:
		_arena.remove_child(env)
		env.free()
	_player = _arena.player
	_player.set_physics_process(false)    # stepped by hand below (DISABLED would take the body out of the space)
	_player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.camera.make_current()
	_player.camera.near = 0.03
	var post: Node3D = _arena.get_node("Posts/Post3") as Node3D
	_player.global_position = post.global_position + Vector3(0.0, 0.05, 0.9)
	_player.set_look(0.0, deg_to_rad(-6.0))
	_player.feed(PlayerCommand.new())
	var id: StringName = StringName(arg("weapon", "wpn_sword"))
	var idx: int = _arena.WEAPON_IDS.find(id)
	_player.combat.equip_slot(maxi(idx, 0))
	var off: String = arg("offhand", "lantern")
	var kinds: Dictionary = {"lantern": OffHand.Kind.LANTERN, "torch": OffHand.Kind.TORCH, "ward": OffHand.Kind.WARD, "shield": OffHand.Kind.SHIELD}
	if kinds.has(off):
		var k: OffHand.Kind = kinds[off]
		_player.off_hand.grant(k)
		_player.off_hand.select(k)
	var dirs: Dictionary = {"fwd": Vector2.ZERO, "left": Vector2(-1, 0), "right": Vector2(1, 0), "back": Vector2(0, -1)}
	_cmd_dir = dirs.get(arg("dir", "fwd"), Vector2.ZERO)
	var wall_gap: float = arg("wall", "0").to_float()
	if wall_gap > 0.0:                      # P2-B: a stone wall this far in front of the eye (the swing stops on it)
		var wall: StaticBody3D = StaticBody3D.new()
		wall.name = "StoneWall"
		wall.collision_layer = Layers.WORLD
		var cs: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(6.0, 4.0, 0.3)
		cs.shape = box
		wall.add_child(cs)
		var mesh: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = box.size
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.31, 0.3)
		bm.material = mat
		mesh.mesh = bm
		wall.add_child(mesh)
		_arena.add_child(wall)
		var eye: Vector3 = _player.camera.global_position
		wall.global_position = Vector3(eye.x, eye.y, eye.z - wall_gap - 0.15)
	_side = Camera3D.new()
	_side.name = "SideCamera"
	_side.fov = 50.0
	_side.near = 0.03
	world_root.add_child(_side)
	for i: int in range(3):
		await get_tree().physics_frame    # the bodies enter the physics space
	_step_n(45, false)    # the draw finishes, the sway settles


func _step_n(n: int, with_cmd: bool) -> void:
	for i: int in range(n):
		_step(with_cmd)


var _none: Array[StringName] = []
const DEFENCE: Array[String] = ["block", "parry", "riposte", "shove", "dodge"]


func _strike_player() -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"strip"
	info.severity = 1
	info.point = _player.camera.global_position + _player.camera.global_transform.basis * Vector3(0.1, -0.15, -0.7)
	var result: HitResult = CombatRules.resolve(info, _player.defender_state(), _player.combat.rules)
	_player.apply_hit(info, result)
	print("[STRIP] blow at step %d -> %s" % [_steps, Enums.HitOutcome.keys()[result.outcome]])


func _defence_cmd(mode: String) -> PlayerCommand:
	var block: Array[StringName] = [InputActions.BLOCK]
	var cmd: PlayerCommand = PlayerCommand.make(_cmd_dir)
	match mode:
		"block":
			cmd = PlayerCommand.make(_cmd_dir, block, block if _steps == 0 else _none)
			if _steps == 26:
				_strike_player()
		"parry", "riposte":
			var down: bool = _steps < 28
			cmd = PlayerCommand.make(_cmd_dir, block if down else _none, block if _steps == 0 else _none)
			if _steps == 4:
				_strike_player()
			if mode == "riposte" and _steps == 30:
				var atk: Array[StringName] = [InputActions.ATTACK]
				cmd = PlayerCommand.make(_cmd_dir, atk, atk)
		"shove":
			var sh: Array[StringName] = [InputActions.SHOVE]
			cmd = PlayerCommand.make(_cmd_dir, sh if _steps == 0 else _none, sh if _steps == 0 else _none)
		"dodge":
			var dg: Array[StringName] = [InputActions.DODGE]
			cmd = PlayerCommand.make(_cmd_dir, dg if _steps == 0 else _none, dg if _steps == 0 else _none)
	_steps += 1
	return cmd


func _step(with_cmd: bool) -> void:
	var cmd: PlayerCommand = PlayerCommand.make(_cmd_dir)
	if with_cmd and arg("move", "light_1") in DEFENCE:
		cmd = _defence_cmd(arg("move", "light_1"))
		_player.feed(cmd)
		_player._physics_process(DT)
		return
	if with_cmd and arg("move", "light_1") == "crank":
		var press: Array[StringName] = [InputActions.ATTACK]
		cmd = PlayerCommand.make(_cmd_dir, press if _steps == 0 else _none, press if _steps == 0 else _none)
		_steps += 1
		_player.feed(cmd)
		_player._physics_process(DT)
		return
	if with_cmd:
		var mode: String = arg("move", "light_1")
		var combat: PlayerCombat = _player.combat
		if combat.phase == PlayerCombat.Phase.NONE and not _pressed_in_recover and _steps == 0:
			cmd = PlayerCommand.make(_cmd_dir, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName])
			_pressed_in_recover = false
		elif mode == "heavy":
			if combat.move != null and combat.move.kind == Enums.MoveKind.LIGHT:
				cmd = PlayerCommand.make(_cmd_dir, [InputActions.ATTACK] as Array[StringName])
			# released once the heavy is under way
		elif mode == "chain":
			if combat.phase == PlayerCombat.Phase.RECOVER and not _pressed_in_recover:
				cmd = PlayerCommand.make(_cmd_dir, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName])
				_pressed_in_recover = true
			elif combat.phase != PlayerCombat.Phase.RECOVER:
				_pressed_in_recover = false
		_steps += 1
	_player.feed(cmd)
	_player._physics_process(DT)


var _steps: int = 0


func _expected_steps() -> int:
	var combat: PlayerCombat = _player.combat
	var w: WeaponDef = combat.weapon
	var mode: String = arg("move", "light_1")
	var total: float = 0.0
	match mode:
		"block":
			return 46
		"parry":
			return 34
		"riposte":
			return 76
		"crank":
			return 110
		"shove":
			return 32
		"dodge":
			return 30
		"chain":
			for i: int in range(3):
				var m: MoveDef = combat.move_of(w, i)
				total += m.windup_s + m.active_s + m.recover_s * 0.6
			var last: MoveDef = combat.move_of(w, 2)
			total += last.recover_s * 0.4 + 0.1
		"heavy":
			var h: MoveDef = combat.move_of(w, 3)
			total = 0.4 + h.windup_s + h.active_s + h.recover_s
		_:
			var index: int = {"light_1": 0, "light_2": 1, "light_3": 2}.get(mode, 0)
			var mv: MoveDef = combat.move_of(w, index)
			total = mv.windup_s + mv.active_s + mv.recover_s
	return ceili(total / DT) + 4


func _run_shots() -> void:
	var count: int = maxi(arg("frames", "10").to_int(), 2)
	var views: PackedStringArray = arg("views", "fp,side").split(",", false)
	var tile_w: int = maxi(arg("tile", "480").to_int(), 16)
	var tile_h: int = int(roundf(float(tile_w) * float(size.y) / float(size.x)))
	var strip: Image = Image.create(tile_w * count, tile_h * views.size(), false, Image.FORMAT_RGBA8)
	var total: int = _expected_steps()
	var chain_light: int = 0
	var worst_gap: float = 0.0
	var stretched: bool = false
	var clamped_frames: int = 0
	var lens: Dictionary = {}
	var shot_at: PackedInt32Array = PackedInt32Array()
	for i: int in range(count):
		shot_at.append(roundi(float(total) * float(i) / float(count - 1)))
	var done: int = 0
	var next_shot: int = 0
	while next_shot < count:
		while done < shot_at[next_shot]:
			_step(true)
			done += 1
			_audit()
		for v: int in range(views.size()):
			var img: Image = await _shoot(views[v], "%s_%02d_%s" % [arg("name", "move"), next_shot, views[v]])
			img.convert(Image.FORMAT_RGBA8)
			img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
			strip.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i(next_shot * tile_w, v * tile_h))
		next_shot += 1
	var path: String = out_dir.path_join(arg("name", "move") + ".png")
	if strip.save_png(path) != OK:
		fail("could not save " + path)
	else:
		outputs.append(arg("name", "move") + ".png")
	print("[STRIP] %s max_tip_gap=%.3f m" % [arg("name", "move"), _tip_max])
	print("[STRIP] %s hits=%d max_grip_gap=%.4f m clamped_frames=%d" % [arg("name", "move"), _player.combat.hits_this_move, _gap_max, _clamped])
	if chain_light < 0 or worst_gap < 0.0 or stretched or lens.is_empty() and clamped_frames < 0:
		fail("never")


var _gap_max: float = 0.0
var _clamped: int = 0


## Distance (world metres) from the tip of the middle finger of the weapon hand to the handle axis (the grip frame's Y).
func _tip_gap() -> float:
	var arms: FpArms = _player.combat.rig.arms
	var a: FpArms.ArmSide = arms.sides[FpRig.DEFAULT_HAND]
	var chain: PackedInt32Array = a.chains[1]
	var sk: Skeleton3D = arms.skeleton
	var pose3: Transform3D = sk.get_bone_global_pose(chain[2])
	var rest3: Transform3D = sk.get_bone_global_rest(chain[2])
	var rest2: Transform3D = sk.get_bone_global_rest(chain[1])
	var rest_dir: Vector3 = rest3.origin - rest2.origin
	var along: Vector3 = (pose3.basis * rest3.basis.inverse()) * rest_dir.normalized()
	var tip: Vector3 = sk.global_transform * (pose3.origin + along * rest_dir.length() * 0.7)
	var anchor: Node3D = _player.combat.rig.anchor
	var axis: Vector3 = anchor.global_transform.basis.y.normalized()
	var rel: Vector3 = tip - anchor.global_position
	return (rel - axis * rel.dot(axis)).length()


var _tip_max: float = 0.0


func _audit() -> void:
	var arms: FpArms = _player.combat.rig.arms
	if arg("shaftdbg", "") != "" and _steps % 3 == 1:
		var rg2: FpRig = _player.combat.rig
		var cm: Transform3D = _player.camera.global_transform.affine_inverse()
		var bb2: AABB = rg2._mesh_bounds(rg2.model)
		var top: Vector3 = cm * (rg2.anchor.global_transform * (bb2.position + bb2.size))
		var bot: Vector3 = cm * (rg2.anchor.global_transform * bb2.position)
		print("[SH] step=%d grip=%s tip_axis=%s off=%s bounds_hi=%s bounds_lo=%s" % [_steps, cm * rg2.anchor.global_position, cm.basis * rg2.anchor.global_transform.basis.y, cm * (rg2.anchor.global_transform * rg2.off_grip_local()), top, bot])
	if arg("crankdbg", "") != "" and _steps % 8 == 1:
		var rg: FpRig = _player.combat.rig
		var cam: Transform3D = _player.camera.global_transform.affine_inverse()
		var ac: Transform3D = cam * rg.anchor.global_transform
		var offp: Vector3 = cam * (rg.anchor.global_transform * rg.off_grip_local())
		var l: FpArms.ArmSide = arms.sides[FpRig.OFF_HAND]
		if _steps == 1:
			print("[CR] bounds=%s grip_off=%s" % [rg._mesh_bounds(rg.model), rg.grip_off.position if rg.grip_off != null else Vector3.ZERO])
		var bb: AABB = rg._mesh_bounds(rg.model)
		print("[CR] body_centre_cam=%s fwd_cam=%s" % [cam * (rg.anchor.global_transform * bb.get_center()), cam.basis * (-rg.anchor.global_transform.basis.z)])
		print("[CR] step=%d anchor=%s tipdir=%s off_grip=%s offwrist=%s gap=%.3f clamped=%s main_gap=%.3f" % [_steps, ac.origin, ac.basis.y, offp, cam * arms.wrist_world(FpRig.OFF_HAND), l.grip_gap * 1.25, l.clamped, arms.sides[FpRig.DEFAULT_HAND].grip_gap * 1.25])
	var tg: float = _tip_gap()
	_tip_max = maxf(_tip_max, tg)
	if arg("tips", "") != "" and _steps % 3 == 1:
		var aa: FpArms.ArmSide = arms.sides[FpRig.DEFAULT_HAND]
		var sk: Skeleton3D = arms.skeleton
		var h: Vector3 = sk.get_bone_global_pose(aa.hand).origin
		var c1: PackedInt32Array = aa.chains[1]
		var q0: Vector3 = sk.get_bone_global_pose(c1[0]).origin
		var q1: Vector3 = sk.get_bone_global_pose(c1[1]).origin
		var q2: Vector3 = sk.get_bone_global_pose(c1[2]).origin
		if _steps == 1:
			var anc: Node3D = _player.combat.rig.anchor
			var inv: Transform3D = anc.global_transform.affine_inverse()
			var msg: String = ""
			for ci: int in range(5):
				var c: PackedInt32Array = aa.chains[ci]
				for k: int in range(3):
					var pt: Vector3 = inv * (sk.global_transform * sk.get_bone_global_pose(c[k]).origin)
					msg += " c%d%d=(%.3f,%.3f,%.3f)r=%.3f" % [ci, k, pt.x, pt.y, pt.z, Vector2(pt.x, pt.z).length()]
				msg += "\n"
			print("[FRAME] " + msg)
		print("[DIAG] step=%d fist_deg=%.0f total_deg=%.0f" % [_steps, rad_to_deg((q1 - q0).angle_to(q2 - q1)), rad_to_deg((q0 - h).angle_to(q2 - q1))])
	if arg("tips", "") != "":
		print("[TIP] step=%d phase=%d tip_gap=%.3f" % [_steps, _player.combat.phase, tg])
	for s: StringName in [FpRig.DEFAULT_HAND]:
		var a: FpArms.ArmSide = arms.sides[s]
		_gap_max = maxf(_gap_max, a.grip_gap * arms.feel.arms_scale)
		if a.grip_gap * arms.feel.arms_scale > 0.03:
			print("[GAP] step=%d phase=%d gap=%.3f clamped=%s dist=%.3f" % [_steps, _player.combat.phase, a.grip_gap * arms.feel.arms_scale, a.clamped, (a.wrist - a.shoulder).length()])
		if a.clamped:
			_clamped += 1


func _shoot(view: String, shot_name: String) -> Image:
	var pcam: Camera3D = _player.camera
	if view == "side":
		var basis: Basis = pcam.global_transform.basis
		_side.global_position = pcam.global_position + basis * Vector3(1.15, -0.2, -0.25)
		_side.look_at(pcam.global_position + basis * Vector3(-0.05, -0.28, -0.35), Vector3.UP)
		_side.make_current()
	elif view == "wide":
		_side.global_position = _player.global_position + Vector3(7.0, 3.2, 7.5)
		_side.look_at(_player.global_position + Vector3(-1.0, 0.9, -5.0), Vector3.UP)
		_side.make_current()
	else:
		pcam.make_current()
	if arg("hidearms", "") != "":
		_player.combat.rig.arms.visible = false
	var img: Image = await capture_image(shot_name, 2, false)
	pcam.make_current()
	return img
