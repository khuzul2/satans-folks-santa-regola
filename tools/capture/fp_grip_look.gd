extends CaptureRunner
## P3-T: the hand on each weapon: a first-person crop around the hand (the player's own camera, viewmodel projection on), and the same hand from two side cameras.
## `python tools/gd.py capture fp_grip_look --out <dir> [--slots=0,1,2,3,4,5,6,7] [--hour=12] [--squash=0.9]`

const DT: float = 1.0 / 60.0
var _arena: CombatArena
var _player: Player
var _side: Camera3D
var _vm_on: Vector4 = Vector4.ZERO


func _ready() -> void:
	size = Vector2i(1280, 720)
	super._ready()


func _build_scene() -> void:
	hour = arg("hour", "12").to_float()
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
	_player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player.camera.make_current()
	_player.camera.near = 0.03
	var post: Node3D = _arena.get_node("Posts/Post3") as Node3D
	_player.global_position = post.global_position + Vector3(0.0, 0.05, 1.6)
	_player.set_look(0.0, deg_to_rad(-6.0))
	_side = Camera3D.new()
	_side.fov = 55.0
	_side.near = 0.03
	world_root.add_child(_side)
	for i: int in range(3):
		await get_tree().physics_frame
	_player.combat.equip_slot(0)
	_player.off_hand.grant(OffHand.Kind.TORCH)
	_player.off_hand.grant(OffHand.Kind.WARD)
	_player.off_hand.grant(OffHand.Kind.SHIELD)
	if arg("swing", "") != "":
		_player.combat.rig.feel.thumb_swing_rad = arg("swing", "").to_float()
	if arg("tcurl", "") != "":
		_player.combat.rig.feel.thumb_curl_rad = arg("tcurl", "").to_float()
	if arg("diag", "") != "":
		var m0: StandardMaterial3D = StandardMaterial3D.new()
		m0.albedo_color = Color(0.1, 0.3, 1.0)
		var m1: StandardMaterial3D = StandardMaterial3D.new()
		m1.albedo_color = Color(1.0, 0.2, 0.1)
		m1.cull_mode = BaseMaterial3D.CULL_DISABLED
		_player.combat.rig.arms.mesh.set_surface_override_material(0, m0)
		_player.combat.rig.arms.mesh.set_surface_override_material(1, m1)
	_step(50)
	_vm_on = _player.combat.rig.viewmodel_params
	if arg("curl0", "") != "":
		_player.combat.rig.feel.finger_curl_rad = 0.0
		_player.combat.rig.feel.thumb_curl_rad = 0.0
		_step(2)
	if arg("noskin", "") != "":
		_player.combat.rig.arms.mesh.visible = false
	if arg("nosleeve", "") != "":
		for side: StringName in FpArms.SIDES:
			var parts: Array = _player.combat.rig.arms.sleeves[side]
			for part: Node3D in parts:
				part.visible = false


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		_player.feed(cmd if cmd != null else PlayerCommand.new())
		_player._physics_process(DT)


## A held light moves in _process (render frames): let some pass, then tick the rig again.
func _settle_hands() -> void:
	for i: int in range(4):
		await get_tree().process_frame
	_step(20)


func _hand_shot(shot_name: String, side: String, from: Vector3) -> void:
	var rig: FpRig = _player.combat.rig
	var sk: Skeleton3D = rig.arms.skeleton
	var idx: int = sk.find_bone("hand_" + side)
	var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(idx).origin
	var basis: Basis = _player.camera.global_transform.basis
	_side.global_position = at + basis * from
	_side.look_at(at, Vector3.UP)
	_side.make_current()
	var img: Image = await capture_image(shot_name, 2, false)
	_player.camera.make_current()
	if img.save_png(out_dir.path_join(shot_name + ".png")) != OK:
		fail("could not save " + shot_name)
	else:
		outputs.append(shot_name + ".png")


## Distances (metres, world) from the thumb and finger joints of the right hand to the handle axis, over a grid of thumb settings.
func _probe() -> void:
	var rig: FpRig = _player.combat.rig
	var sk: Skeleton3D = rig.arms.skeleton
	var a: FpArms.ArmSide = rig.arms.sides[&"r"]
	var gl: Transform3D = sk.global_transform
	for sw: float in [-0.6, 0.0, 0.3, 0.6, 1.0]:
		for tc: float in [-2.0, -1.0, 0.0, 1.0, 2.0, 3.0]:
			rig.feel.thumb_swing_rad = sw
			rig.feel.thumb_curl_rad = tc
			_step(6)
			var hb: Basis = (sk.get_bone_global_pose(a.hand).basis).orthonormalized()
			var g_d: Basis = hb * a.rest_hand.basis.inverse() * a.hand_frame_rest
			var gdir: Vector3 = (gl.basis * g_d.z).normalized()
			var p0: Vector3 = rig.arms.palm_world(&"r")
			var line: PackedStringArray = PackedStringArray()
			for bn: String in ["thumb_02_r", "thumb_03_r", "thumb_04_leaf_r", "index_02_r", "index_04_leaf_r"]:
				var pos: Vector3 = gl * sk.get_bone_global_pose(sk.find_bone(bn)).origin
				var rel: Vector3 = pos - p0
				var along: float = rel.dot(gdir)
				var dist: float = (rel - gdir * along).length()
				line.append("%s d=%.3f a=%.3f" % [bn, dist, along])
			print("PROBE swing=%.1f curl=%.1f | %s" % [sw, tc, " | ".join(line)])


func _set_vm(v: Vector4) -> void:
	_player.combat.rig.viewmodel_params = v
	_player.combat.rig.mark_viewmodel(_player.camera)


## The grip seen along the handle (the weapon hidden, a bare cylinder of the handle's radius in its place): is the fist round the handle?
func _end_on(shot_name: String, radius: float, from_below: bool) -> void:
	var rig: FpRig = _player.combat.rig
	var anchor: Transform3D = rig.anchor.global_transform
	var axis: Vector3 = anchor.basis.y.normalized()
	if rig.weapon.id == &"wpn_crossbow":
		axis = -anchor.basis.z.normalized()
	rig.model.visible = false
	var cyl: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.4
	cm.radial_segments = 24
	cyl.mesh = cm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.15, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyl.material_override = mat
	world_root.add_child(cyl)
	var up: Vector3 = axis.cross(Vector3.RIGHT).normalized()
	cyl.global_transform = Transform3D(Basis(up.cross(axis).normalized(), axis, up), anchor.origin)
	var dir: Vector3 = -axis if from_below else axis
	_side.global_position = anchor.origin + dir * 0.22 + up * 0.0
	_side.look_at(anchor.origin, up)
	_side.make_current()
	var img: Image = await capture_image(shot_name, 2, false)
	_player.camera.make_current()
	cyl.queue_free()
	rig.model.visible = true
	if img.save_png(out_dir.path_join(shot_name + ".png")) != OK:
		fail("could not save " + shot_name)
	else:
		outputs.append(shot_name + ".png")


func _fp_crop(shot_name: String) -> void:
	_player.camera.make_current()
	var rig: FpRig = _player.combat.rig
	var sk: Skeleton3D = rig.arms.skeleton
	var hand: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_r")).origin
	var img: Image = await capture_image(shot_name, 2, false)
	var at: Vector2 = _player.camera.unproject_position(hand)
	var win: Vector2 = Vector2(560.0, 420.0)
	var origin: Vector2 = (at - win * 0.5).clamp(Vector2.ZERO, Vector2(img.get_width(), img.get_height()) - win)
	var crop: Image = img.get_region(Rect2i(Vector2i(origin), Vector2i(win)))
	crop.resize(1120, 840, Image.INTERPOLATE_LANCZOS)
	if crop.save_png(out_dir.path_join(shot_name + ".png")) != OK:
		fail("could not save " + shot_name)
	else:
		outputs.append(shot_name + ".png")


func _run_shots() -> void:
	var names: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing_knife"]
	if arg("squash", "") != "":
		_vm_on.z = arg("squash", "").to_float()
	for sl: String in arg("slots", "0,1,2,3,4,5,6,7").split(",", false):
		var slot: int = sl.to_int()
		_player.combat.equip_slot(slot)
		_step(70)
		await _settle_hands()
		if arg("rolls", "") != "":
			_set_vm(_vm_on)
			for rl: String in arg("rolls", "").split(",", false):
				var rig: FpRig = _player.combat.rig
				var parts: PackedStringArray = rl.split(":")
				rig._grip_main.roll_deg = parts[0].to_float()
				if parts.size() > 1:
					rig._grip_main.skew_deg = parts[1].to_float()
				_step(20)
				await _settle_hands()
				await _fp_crop("%s_roll%s" % [names[slot], rl.replace(":", "_")])
			continue
		var dbg: FpArms.ArmSide = _player.combat.rig.arms.sides[&"r"]
		print("[GRIPLOOK] %s fit=%s spec=%s swing=%.2f curl_mult=%s" % [names[slot], str(dbg.fit), str(dbg.spec != null), dbg.thumb_swing, str(dbg.curl_mult)])
		_set_vm(_vm_on)
		await _fp_crop("%s_fp" % names[slot])
		_set_vm(Vector4.ZERO)       # the side cameras have the world projection
		var gr: PackedFloat32Array = _player.combat.weapon.grip
		if gr.size() >= 1:
			await _end_on("%s_end_a" % names[slot], gr[0], true)
			await _end_on("%s_end_b" % names[slot], gr[0], false)
		await _hand_shot("%s_side_a" % names[slot], "r", Vector3(0.30, 0.10, -0.10))
		await _hand_shot("%s_side_b" % names[slot], "r", Vector3(-0.10, 0.30, -0.15))
