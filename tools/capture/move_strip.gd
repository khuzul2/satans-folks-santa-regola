extends CaptureRunner
## Filmstrip of a player melee move in the combat arena (M2-02 to M2-04), through the real Player, rig and IK. Time is
## stepped by hand (the player's physics tick is called once per step), so the frames are exact.
## Defence modes: --move=block|parry|riposte|shove|dodge (a blow is delivered through the receiver contract); --offhand=lantern|torch|ward|shield
## Args: --weapon=wpn_sword --move=light_1|light_2|light_3|heavy|chain --frames=10 --tile=480 --dir=fwd|left|right|back
##       --views=fp,side (rows of the strip) --name=<file stem> --hour=23 --onion=1|0
## Writes <name>.png: one row per view, one column per frame, and prints the arm check of the whole move.
## AN-4 onion-skin (art-direction 5.6 Evidence, Arcs): the tip of the weapon is sampled every tick (60 Hz) over the whole move. The last column of
## every row is a summary tile (the frame at the end of the active phase) with one dot per sample: sky blue = windup (small), orange = active (large),
## purple = recover (small); a white ring every 6th sample (100 ms); grey dots = the weapon hand's wrist, teal dots = the off hand's. Wide gaps = fast.
## The frame tiles carry the samples already played as faint dots and a white ring at the current tip. fp row: dots are drawn in the eye's frame through
## the viewmodel projection (what the player sees). side row: a true side camera of the body (viewmodel projection off), world positions.
## Prints [ARC] lines (path, speed, bow, peak, flat spots, pops) for the motion lint.

const DT: float = 1.0 / 60.0
var _arena: CombatArena
var _player: Player
var _side: Camera3D
var _cmd_dir: Vector2 = Vector2.ZERO
var _pressed_in_recover: bool = false
var _release_after: int = -1


class OnionSample extends RefCounted:
	var step: int = 0
	var phase: int = 0
	var blow: int = -1                  # the blow (the combat's move index) the sample belongs to; -1 = the guard ticks before the first blow
	var tip_w: Vector3 = Vector3.ZERO
	var tip_c: Vector3 = Vector3.ZERO
	var hand_w: Vector3 = Vector3.ZERO
	var hand_c: Vector3 = Vector3.ZERO
	var off_w: Vector3 = Vector3.ZERO
	var off_c: Vector3 = Vector3.ZERO


const PHASE_COLOURS: Dictionary = {
	PlayerCombat.Phase.WINDUP: Color(0.34, 0.71, 0.91),
	PlayerCombat.Phase.HOLD: Color(0.34, 0.71, 0.91),
	PlayerCombat.Phase.CHARGE: Color(0.34, 0.71, 0.91),
	PlayerCombat.Phase.ACTIVE: Color(1.0, 0.62, 0.05),
	PlayerCombat.Phase.RECOVER: Color(0.96, 0.62, 0.98),
}
const HAND_COLOUR: Color = Color(0.82, 0.82, 0.82)
const OFF_COLOUR: Color = Color(0.1, 0.78, 0.66)
var _onion: bool = true
var _samples: Array[OnionSample] = []
var _guard: Array[OnionSample] = []
var _blows: int = 1                  # 3 for a chain (tints)
var _tip_local: Vector3 = Vector3.ZERO
var _tip_local_ready: bool = false
var _was_active: bool = false
var _active_ends: int = 0
var _summary: Dictionary = {}          # view -> Image of the summary background
var _summary_full: Dictionary = {}      # view -> the summary background at the render's own size
var _summary_cam: Dictionary = {}      # view -> {inv: Transform3D, fov: float}
var _last_cam_inv: Transform3D = Transform3D.IDENTITY
var _last_fov: float = 70.0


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
	_side.fov = 62.0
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
			if combat.move != null and (combat.move.kind == Enums.MoveKind.LIGHT or combat.charge < 1.0):
				cmd = PlayerCommand.make(_cmd_dir, [InputActions.ATTACK] as Array[StringName])
			# released once the heavy is charged to the full
		elif mode == "chain" or (_target() > 0 and combat._move_idx < _target()):
			if combat.phase == PlayerCombat.Phase.RECOVER and not _pressed_in_recover:
				cmd = PlayerCommand.make(_cmd_dir, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName])
				_pressed_in_recover = true
			elif combat.phase != PlayerCombat.Phase.RECOVER:
				_pressed_in_recover = false
		_steps += 1
	_player.feed(cmd)
	_player._physics_process(DT)


var _steps: int = 0


## light_2 / light_3: the chain runs up to that light (index 1 / 2) and the strip shows only that move.
func _target() -> int:
	return {"light_2": 1, "light_3": 2}.get(arg("move", "light_1"), 0)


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
			total = maxf(combat.feel.heavy_full_s, combat.feel.heavy_hold_s + h.windup_s) + h.active_s + h.recover_s
		_:
			var index: int = {"light_1": 0, "light_2": 1, "light_3": 2}.get(mode, 0)
			var mv: MoveDef = combat.move_of(w, index)
			total = mv.windup_s + mv.active_s + mv.recover_s
	return ceili(total / DT) + 4


func _run_shots() -> void:
	_onion = arg("onion", "1") != "0"
	var count: int = maxi(arg("frames", "10").to_int(), 2)
	var views: PackedStringArray = arg("views", "fp,side").split(",", false)
	var tile_w: int = maxi(arg("tile", "480").to_int(), 16)
	var tile_h: int = int(roundf(float(tile_w) * float(size.y) / float(size.x)))
	var columns: int = count + (1 if _onion else 0)
	var strip: Image = Image.create(tile_w * columns, tile_h * views.size(), false, Image.FORMAT_RGBA8)
	var total: int = _expected_steps()
	var shot_at: PackedInt32Array = PackedInt32Array()
	for i: int in range(count):
		shot_at.append(roundi(float(total) * float(i) / float(count - 1)))
	var kk: float = float(tile_w) / float(size.x)
	var ends_wanted: int = 3 if arg("move", "light_1") == "chain" else 1
	_blows = ends_wanted
	var done: int = 0
	if _onion and _target() == 0:
		for g: int in range(12):    # guard ticks: the rig at rest, the tip sampled (the last 10 are kept)
			_step(false)
			_sample()
	if _target() > 0:
		# run the earlier lights of the chain unseen (and unsampled), up to the first tick of the wanted move
		var guard: int = 0
		while guard < 900 and not (_player.combat._move_idx == _target() and _player.combat.phase != PlayerCombat.Phase.NONE and _player.combat.chain_index == _target()):
			_step(true)
			guard += 1
			if _onion:
				_sample()    # the last 10 ticks before the wanted blow (the tail of the earlier blow) are its guard
		_was_active = false
	var next_shot: int = 0
	while next_shot < count:
		while done < shot_at[next_shot]:
			_step(true)
			done += 1
			_audit()
			if _onion:
				var active: bool = _player.combat.phase == PlayerCombat.Phase.ACTIVE
				if _was_active and not active and _player.combat.phase == PlayerCombat.Phase.RECOVER:
					_active_ends += 1
					if _active_ends == ends_wanted:
						await _take_summary(views)
				_was_active = active
		for v: int in range(views.size()):
			var img: Image = await _shoot(views[v], "%s_%02d_%s" % [arg("name", "move"), next_shot, views[v]])
			img.convert(Image.FORMAT_RGBA8)
			img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
			if _onion:
				_draw_onion(img, views[v], _steps, false, _last_cam_inv, _last_fov, kk)
			strip.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i(next_shot * tile_w, v * tile_h))
		next_shot += 1
	if _onion:
		if _summary.is_empty():
			await _take_summary(views)
		for v: int in range(views.size()):
			var sum_img: Image = _summary[views[v]]
			var cam: Dictionary = _summary_cam[views[v]]
			var cam_inv: Transform3D = cam["inv"]
			var cam_fov: float = cam["fov"]
			_draw_onion(sum_img, views[v], 1 << 30, true, cam_inv, cam_fov, kk)
			strip.blit_rect(sum_img, Rect2i(0, 0, tile_w, tile_h), Vector2i(count * tile_w, v * tile_h))
		var big: Image = Image.create(size.x, size.y * views.size(), false, Image.FORMAT_RGBA8)
		for v: int in range(views.size()):
			var full_img: Image = _summary_full[views[v]]
			var full_cam: Dictionary = _summary_cam[views[v]]
			var full_inv: Transform3D = full_cam["inv"]
			var full_fov: float = full_cam["fov"]
			_draw_onion(full_img, views[v], 1 << 30, true, full_inv, full_fov, 1.0)
			big.blit_rect(full_img, Rect2i(0, 0, size.x, size.y), Vector2i(0, v * size.y))
		if big.save_png(out_dir.path_join(arg("name", "move") + "_onion.png")) == OK:
			outputs.append(arg("name", "move") + "_onion.png")
		_arc_report(arg("name", "move"))
	var path: String = out_dir.path_join(arg("name", "move") + ".png")
	if strip.save_png(path) != OK:
		fail("could not save " + path)
	else:
		outputs.append(arg("name", "move") + ".png")
	print("[STRIP] %s max_tip_gap=%.3f m" % [arg("name", "move"), _tip_max])
	print("[STRIP] %s hits=%d max_grip_gap=%.4f m clamped_frames=%d" % [arg("name", "move"), _player.combat.hits_this_move, _gap_max, _clamped])


## The background of the summary tile: the frame at the end of the (last) active phase, one image per view.
func _take_summary(views: PackedStringArray) -> void:
	var tile_w: int = maxi(arg("tile", "480").to_int(), 16)
	var tile_h: int = int(roundf(float(tile_w) * float(size.y) / float(size.x)))
	for v: int in range(views.size()):
		var img: Image = await _shoot(views[v], "%s_sum_%s" % [arg("name", "move"), views[v]])
		img.convert(Image.FORMAT_RGBA8)
		_summary_full[views[v]] = img.duplicate()
		img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		_summary[views[v]] = img
		_summary_cam[views[v]] = {"inv": _last_cam_inv, "fov": _last_fov}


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
	if _onion:
		_sample()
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
	var rig: FpRig = _player.combat.rig
	var vm_off: bool = false
	if view == "side":
		# a true side camera of the body: from the player's right, level with the chest, the player faces the right of the picture
		var body: Basis = _player.global_transform.basis
		var focus: Vector3 = pcam.global_position + body * Vector3(0.0, -0.05, -0.6)
		_side.fov = 58.0
		_side.global_position = focus + body * Vector3(1.9, 0.0, 0.0)
		_side.look_at(focus, Vector3.UP)
		_side.make_current()
		vm_off = true
		var posts: Node3D = _arena.get_node_or_null("Posts") as Node3D
		if posts != null:
			posts.visible = false    # the dummy stands between the side camera and the hands
	elif view == "wide":
		_side.global_position = _player.global_position + Vector3(7.0, 3.2, 7.5)
		_side.look_at(_player.global_position + Vector3(-1.0, 0.9, -5.0), Vector3.UP)
		_side.make_current()
	else:
		pcam.make_current()
	if vm_off:
		_set_vm(pcam, Vector4.ZERO)    # the viewmodel projection belongs to the eye: another camera sees the arms where they really are
	if arg("hidearms", "") != "":
		_player.combat.rig.arms.visible = false
	var img: Image = await capture_image(shot_name, 2, false)
	if vm_off:
		_set_vm(pcam, rig.viewmodel_params)
		var posts_back: Node3D = _arena.get_node_or_null("Posts") as Node3D
		if posts_back != null:
			posts_back.visible = true
	var cur: Camera3D = _side if view == "side" or view == "wide" else pcam
	_last_cam_inv = cur.global_transform.affine_inverse()
	_last_fov = cur.fov
	pcam.make_current()
	return img


func _set_vm(root: Node, params: Vector4) -> void:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var cur: Node = todo.pop_back()
		for c: Node in cur.get_children():
			todo.append(c)
		var gi: GeometryInstance3D = cur as GeometryInstance3D
		if gi != null:
			gi.set_instance_shader_parameter(&"vm_params", params)


# ---- AN-4: tip onion-skin -------------------------------------------------------------------------------------------------------

## The far end of the weapon from the grip, along the haft axis (the bounds are in the grip's frame).
func _tip_point() -> Vector3:
	var rig: FpRig = _player.combat.rig
	if not _tip_local_ready:
		var bb: AABB = rig._mesh_bounds(rig.model)
		var c: Vector3 = bb.get_center()
		var y: float = bb.end.y if absf(bb.end.y) > absf(bb.position.y) else bb.position.y
		_tip_local = Vector3(c.x, y, c.z)
		_tip_local_ready = true
	return rig.anchor.global_transform * _tip_local


func _sample() -> void:
	var combat: PlayerCombat = _player.combat
	if combat.rig.model == null:
		return
	var inv: Transform3D = _player.camera.global_transform.affine_inverse()
	var s: OnionSample = OnionSample.new()
	s.step = _steps
	s.phase = combat.phase
	s.tip_w = _tip_point()
	s.hand_w = combat.rig.arms.wrist_world(FpRig.DEFAULT_HAND)
	s.off_w = combat.rig.arms.wrist_world(FpRig.OFF_HAND)
	s.tip_c = inv * s.tip_w
	s.hand_c = inv * s.hand_w
	s.off_c = inv * s.off_w
	var wanted: bool = combat.phase != PlayerCombat.Phase.NONE and (_target() == 0 or combat._move_idx == _target())
	if wanted:
		s.blow = 0 if arg("move", "light_1") == "heavy" else combat._move_idx    # a heavy is one blow: the charge hold and its release
		_samples.append(s)
	elif _samples.is_empty():
		s.phase = PlayerCombat.Phase.NONE
		_guard.append(s)    # the ticks before the blow (10 are kept): the entry pop is read against them
		if _guard.size() > 10:
			_guard.pop_front()


## Screen position (in the 960x540 render) of a sample point; Vector2(INF, INF) if behind the camera.
func _project(view: String, p_world: Vector3, p_cam: Vector3, cam_inv: Transform3D, fov: float) -> Vector2:
	var pc: Vector3 = p_cam if view == "fp" else cam_inv * p_world
	var aspect: float = float(size.x) / float(size.y)
	var tw: float = tan(deg_to_rad(fov) * 0.5)
	var nx: float = 0.0
	var ny: float = 0.0
	var vm: Vector4 = _player.combat.rig.viewmodel_params if view == "fp" else Vector4.ZERO
	if vm.x > 0.0:
		var tv: float = tan(deg_to_rad(clampf(vm.x, 10.0, 120.0) * 0.5))
		var f: float = maxf(tw / tv, 1.0)
		var zz: float = pc.z - vm.y * (f - 1.0)
		if zz >= -0.01:
			return Vector2(INF, INF)
		nx = pc.x / (tw * aspect) / -zz * f * vm.w
		ny = pc.y / tw / -zz * f * vm.w
	else:
		if pc.z >= -0.01:
			return Vector2(INF, INF)
		nx = pc.x / (-pc.z * tw * aspect)
		ny = pc.y / (-pc.z * tw)
	return Vector2((nx + 1.0) * 0.5 * float(size.x), (1.0 - ny) * 0.5 * float(size.y))


## Draws the samples up to `upto` (a step) on a tile of the render's size, scaled by `k` (tile width / render width).
func _draw_onion(img: Image, view: String, upto: int, full: bool, cam_inv: Transform3D, fov: float, k: float) -> void:
	var u: float = maxf(k * 2.0, 0.6)    # a dot's radius unit: 480 px tiles give 1.0
	var last: OnionSample = null
	var count: int = 0
	for s: OnionSample in _samples:
		if s.step > upto:
			break
		count += 1
		last = s
		if full:
			if s.step % 3 == 0:
				OnionDraw.disc(img, _project(view, s.hand_w, s.hand_c, cam_inv, fov) * k, 2.4 * u, HAND_COLOUR, 0.85)
				OnionDraw.disc(img, _project(view, s.off_w, s.off_c, cam_inv, fov) * k, 2.4 * u, OFF_COLOUR, 0.85)
	var index: int = 0
	for s: OnionSample in _samples:
		if s.step > upto:
			break
		if s.blow < 0:
			continue
		var pos: Vector2 = _project(view, s.tip_w, s.tip_c, cam_inv, fov) * k
		var colour: Color = PHASE_COLOURS.get(s.phase, Color.WHITE)
		var tints: Array[float] = [0.0, 0.3, 0.55]
		var tint: float = tints[clampi(s.blow, 0, 2)] if _blows > 1 else 0.0
		colour = colour.lerp(Color.WHITE, tint)    # a chain: each blow a lighter tint
		var active: bool = s.phase == PlayerCombat.Phase.ACTIVE
		var out_of_frame: bool = pos.x < 0.0 or pos.y < 0.0 or pos.x > float(img.get_width()) or pos.y > float(img.get_height()) or not is_finite(pos.x)
		if out_of_frame:    # the tip left the picture: shown on the edge with a white square mark
			pos = Vector2(clampf(pos.x if is_finite(pos.x) else 0.0, 4.0 * u, float(img.get_width()) - 4.0 * u), clampf(pos.y if is_finite(pos.y) else 0.0, 4.0 * u, float(img.get_height()) - 4.0 * u))
			if full:
				OnionDraw.disc(img, pos, 6.5 * u, Color.WHITE, 0.9)
		if full:
			var r: float = (3.2 if active else 2.2) * u
			OnionDraw.disc(img, pos, r + 1.2 * u, Color(0.0, 0.0, 0.0), 0.85)
			OnionDraw.disc(img, pos, r, colour, 1.0)
			if index % 6 == 0:
				OnionDraw.ring(img, pos, r + 3.2 * u, Color(1.0, 1.0, 1.0), 0.9)
		else:
			OnionDraw.disc(img, pos, 1.5 * u, colour, 0.45)
		index += 1
	if not full and last != null:
		OnionDraw.ring(img, _project(view, last.tip_w, last.tip_c, cam_inv, fov) * k, 4.5 * u, Color(1.0, 1.0, 1.0), 0.95)
	if count < 0:
		fail("never")


## The numbers behind the dots, one [ARC] line per blow (a chain has three): path, bow, peak speed and its phase, longest flat run in ms,
## largest speed jump, and the entry pop (speed of the first tick of the blow against the 10 guard ticks before it: guard_peak ~ 0 and a big
## entry speed = a real pop in the move; the guard moving too = a capture artefact such as sway).
func _arc_report(stem: String) -> void:
	var all: Array[OnionSample] = []
	all.append_array(_guard)
	all.append_array(_samples)
	_samples = all
	var order: Array[int] = []
	for smp: OnionSample in _samples:
		if smp.blow >= 0 and not order.has(smp.blow):
			order.append(smp.blow)
	for bi: int in range(order.size()):
		var list: Array[OnionSample] = []
		var lead: int = 0
		if bi == 0:
			for smp: OnionSample in _samples:
				if smp.blow < 0:
					list.append(smp)
					lead += 1
		else:
			var tail: Array[OnionSample] = []
			for smp: OnionSample in _samples:
				if smp.blow == order[bi - 1]:
					tail.append(smp)
			var from_i: int = maxi(tail.size() - 10, 0)
			for ti: int in range(from_i, tail.size()):
				list.append(tail[ti])    # the earlier blow's last 10 ticks (its recover) are this blow's guard
				lead += 1
		for smp: OnionSample in _samples:
			if smp.blow == order[bi]:
				list.append(smp)
		_blow_report("%s#%d" % [stem, bi + 1] if order.size() > 1 else stem, list, lead, bi == 0 and _target() == 0)


func _blow_report(label: String, list: Array[OnionSample], lead: int, from_rest: bool) -> void:
	var n: int = list.size()
	if n - lead < 3:
		print("[ARC] %s samples=%d" % [label, n - lead])
		return
	var speed: PackedFloat32Array = PackedFloat32Array()
	speed.resize(n)
	var peak: float = 0.0
	var peak_i: int = 0
	for i: int in range(1, n):
		speed[i] = list[i].tip_w.distance_to(list[i - 1].tip_w) / DT
		if i >= lead and speed[i] > peak:
			peak = speed[i]
			peak_i = i
	var guard_peak: float = 0.0
	for i: int in range(1, lead):
		guard_peak = maxf(guard_peak, speed[i])
	var entry: float = 0.0    # the fastest of the first 3 ticks of the blow
	for i: int in range(lead, mini(lead + 3, n)):
		entry = maxf(entry, speed[i])
	var counts: Array[int] = [0, 0, 0, 0, 0]
	var first_active: int = -1
	var last_active: int = -1
	for i: int in range(lead, n):
		var ph: int = list[i].phase
		if ph == PlayerCombat.Phase.HOLD or ph == PlayerCombat.Phase.CHARGE:
			ph = PlayerCombat.Phase.WINDUP
		counts[ph] += 1
		if ph == PlayerCombat.Phase.ACTIVE:
			if first_active < 0:
				first_active = i
			last_active = i
	var bow: float = 0.0
	var chord: float = 0.0
	var path_active: float = 0.0
	var a_peak: float = 0.0
	var flat_run: int = 0
	if first_active >= 0:
		var a: Vector3 = list[first_active].tip_w
		var b: Vector3 = list[last_active].tip_w
		chord = a.distance_to(b)
		for i: int in range(first_active, last_active + 1):
			if i > first_active:
				path_active += speed[i] * DT
				a_peak = maxf(a_peak, speed[i])
			if chord > 0.001:
				var t: Vector3 = list[i].tip_w
				var along: float = clampf((t - a).dot(b - a) / (chord * chord), 0.0, 1.0)
				bow = maxf(bow, t.distance_to(a.lerp(b, along)))
		var run: int = 0
		for i: int in range(first_active + 1, last_active + 1):
			if speed[i] < 0.15 * maxf(a_peak, 0.001):
				run += 1
				flat_run = maxi(flat_run, run)
			else:
				run = 0
	var pop: float = 0.0
	var pop_i: int = 0
	for i: int in range(maxi(lead, 2), n):
		var jump: float = absf(speed[i] - speed[i - 1])
		if jump > pop:
			pop = jump
			pop_i = i
	var kind: String = "n/a"
	if lead > 0 and entry > 8.0:
		if from_rest:
			kind = "REAL_ENTRY_POP(guard still)" if guard_peak < 0.25 * entry else "ARTEFACT?(guard moves too)"
		else:
			kind = "TRANSITION_POP(from the earlier blow's recover)"
	print("[ARC] %s samples=%d windup=%d active=%d recover=%d active_path=%.2f chord=%.2f bow=%.3f bow_ratio=%.2f peak=%.2f m/s at %d (phase %s) active_peak=%.2f longest_flat_active_ms=%.0f max_jump=%.2f m/s at %d (phase %s) entry3_speed=%.2f guard_peak=%.2f entry=%s" % [label, n - lead, counts[PlayerCombat.Phase.WINDUP], counts[PlayerCombat.Phase.ACTIVE], counts[PlayerCombat.Phase.RECOVER], path_active, chord, bow, bow / maxf(chord, 0.001), peak, peak_i - lead, PlayerCombat.Phase.keys()[list[peak_i].phase], a_peak, float(flat_run) * DT * 1000.0, pop, pop_i - lead, PlayerCombat.Phase.keys()[list[pop_i].phase], entry, guard_peak, kind])
