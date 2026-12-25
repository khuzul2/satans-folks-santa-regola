extends Node3D
@warning_ignore_start("unsafe_cast", "unsafe_method_access", "unsafe_call_argument", "unsafe_property_access")
## Review probe: measures how enemies collapse when they die (headless). Writes collapse.json.
## godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tools/capture/exact_collapse_probe.tscn -- --out=<dir>

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const BODIES: Array[StringName] = [&"en_brigand", &"en_villager", &"en_watchman", &"en_penitent", &"en_struck", &"en_sister"]
const PAIRS_SKIP: Dictionary = {}

var _arena: CombatArena
var _p: Player
var _spawn: Vector3
var _out: String = "/tmp/x/review"


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_spawn = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.global_position = _spawn
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _run() -> void:
	await _frames(20)
	var all: Array = []
	var props: Dictionary = {}
	var list: Array[StringName] = BODIES
	if OS.get_cmdline_user_args().has("--axis"):
		list = [&"en_brigand"]
	for id: StringName in list:
		for dir: String in ["front", "side", "back"]:
			for state: String in ["stand", "walk", "attack", "stand_b"]:
				var r: Dictionary = await _death(id, dir, state, &"sword", Enums.TAG_SLASH, Enums.BodyPart.TORSO, props)
				if not r.is_empty():
					all.append(r)
					print("[P] %s %s %s t35=%.2f rest=%.2f ext=%.2f out=%d" % [id, dir, state, r.t_pelvis_035, r.t_still, r.extent, r.outside_count])
	# same body, same pose, three different weapons and places
	var same: Array = []
	for w: Array in [["club_head", Enums.TAG_BLUNT, Enums.BodyPart.HEAD], ["sword_chest", Enums.TAG_SLASH, Enums.BodyPart.TORSO],
			["fork_belly", Enums.TAG_PIERCE, Enums.BodyPart.TORSO], ["sword_leg", Enums.TAG_SLASH, Enums.BodyPart.LEG_L]]:
		var r: Dictionary = await _death(&"en_brigand", "front", "stand", StringName(w[0]), w[1], w[2], props)
		same.append(r)
	var f: FileAccess = FileAccess.open(_out + "/collapse.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"deaths": all, "same_pose_weapons": same, "joint_properties": props}, " "))
	f.close()
	print("[P] done %d" % all.size())
	get_tree().quit()


func _death(id: StringName, dir: String, state: String, weapon: StringName, tags: int, part: Enums.BodyPart, props: Dictionary) -> Dictionary:
	seed(hash("%s%s" % [id, state]))
	var far: float = 6.0 if state == "walk" or state == "attack" else 2.5
	var foe: CombatActor = YardFights.spawn_one(_arena, id, _spawn + Vector3(0.0, 0.0, -far), _spawn, 0)
	if foe == null:
		return {}
	await _frames(40 if state == "stand_b" else 20)
	var reached: bool = true
	if state.begins_with("stand"):
		foe.set_physics_process(false)
		if state == "stand_b":
			await _frames(1)
	else:
		reached = false
		for i: int in range(900):
			await get_tree().physics_frame
			if state == "walk" and foe.horizontal_speed() > 0.8:
				reached = true
				break
			if state == "attack" and foe.brain.is_attacking():
				await _frames(12)
				reached = true
				break
	if not reached:
		print("[P] skip %s %s: state not reached" % [id, state])
		foe.queue_free()
		await _frames(3)
		return {}
	var yaw: float = foe.rotation.y
	var fwd: Vector3 = foe.forward()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.tags = tags
	info.damage = 999.0
	info.direction = -fwd if dir == "front" else (fwd if dir == "back" else right)
	var ground: float = foe.global_position.y
	var speed: float = foe.horizontal_speed()
	foe.set_physics_process(true)
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = part
	result.killed = true
	result.damage_dealt = 999.0
	foe.health = 0.0
	foe.die(info)
	if foe.ragdoll == null:
		print("[P] no ragdoll %s (body %d)" % [id, foe.body])
		foe.queue_free()
		await _frames(3)
		return {}
	var sk: Skeleton3D = foe.skeleton
	var pbs: Dictionary = {}
	for pb: PhysicalBone3D in foe.ragdoll.bones:
		pbs[String(pb.get(&"bone_name"))] = pb
	var model_fwd: Vector3 = _model_forward(sk)
	var start: Dictionary = _snapshot(pbs)
	if props.is_empty():
		_read_props(pbs, sk, model_fwd, props, fwd)
	var series: Array = []
	var t35: float = -1.0
	var still_from: int = -1
	var t_still: float = -1.0
	var peak_lin: float = 0.0
	var peak_ang: float = 0.0
	var peak_rel: Dictionary = {}
	var first_vel: float = 0.0
	var p0: Vector3 = (pbs["pelvis"] as PhysicalBone3D).global_position
	var travel: float = 0.0
	var drop25: float = 0.0
	for i: int in range(480):
		await get_tree().physics_frame
		var pelvis: Vector3 = (pbs["pelvis"] as PhysicalBone3D).global_position
		var head: Vector3 = (pbs["Head"] as PhysicalBone3D).global_position
		var feet: Vector3 = (_end(pbs["calf_l"]) + _end(pbs["calf_r"])) * 0.5
		var lin: float = 0.0
		var ang: float = 0.0
		for n: String in pbs:
			var pb: PhysicalBone3D = pbs[n]
			lin = maxf(lin, pb.linear_velocity.length())
			ang = maxf(ang, pb.angular_velocity.length())
		if i == 0:
			first_vel = Vector2((pbs["pelvis"] as PhysicalBone3D).linear_velocity.x, (pbs["pelvis"] as PhysicalBone3D).linear_velocity.z).length()
		peak_lin = maxf(peak_lin, lin)
		peak_ang = maxf(peak_ang, ang)
		var t: float = float(i + 1) / 60.0
		if i == 14:
			drop25 = p0.y - pelvis.y
		travel = maxf(travel, Vector2(pelvis.x - p0.x, pelvis.z - p0.z).length())
		series.append([snappedf(head.y - ground, 0.001), snappedf(pelvis.y - ground, 0.001),
				snappedf(Vector2(head.x - pelvis.x, head.z - pelvis.z).length(), 0.001),
				snappedf(Vector2(pelvis.x - feet.x, pelvis.z - feet.z).length(), 0.001), snappedf(lin, 0.01), snappedf(ang, 0.01)])
		if t35 < 0.0 and pelvis.y - ground < 0.35:
			t35 = t
		if lin < 0.08 and ang < 0.3:
			if still_from < 0:
				still_from = i
			if i - still_from >= 30:
				t_still = float(still_from) / 60.0
				break
		else:
			still_from = -1
	var h0: float = p0.y - ground
	var ff: float = 0.0
	if t35 > 0.0:
		ff = 0.5 * 9.8 * t35 * t35
	var rest: Dictionary = _snapshot(pbs)
	for pair: Array in [["thigh_l", "calf_l"], ["thigh_r", "calf_r"], ["upperarm_l", "lowerarm_l"], ["upperarm_r", "lowerarm_r"]]:
		var p: String = pair[0]
		var c: String = pair[1]
		var r0: Basis = (start[p][0].basis.orthonormalized() as Basis).inverse() * (start[c][0].basis.orthonormalized() as Basis)
		var r1: Basis = (rest[p][0].basis.orthonormalized() as Basis).inverse() * (rest[c][0].basis.orthonormalized() as Basis)
		var q: Quaternion = (r0.inverse() * r1).get_rotation_quaternion()
		if q.get_angle() > 0.3:
			var ax: Vector3 = q.get_axis()
			print("[AXIS] %s turned %.0f deg about child-local axis (%.2f, %.2f, %.2f)" % [c, rad_to_deg(q.get_angle()), ax.x, ax.y, ax.z])
	var joints: Dictionary = _joints(rest, sk, model_fwd)
	var joints0: Dictionary = _joints(start, sk, model_fwd)
	var cone_dev: Dictionary = _cone_dev(start, rest)
	var outside: Array = _outside(joints)
	var pen: Dictionary = _penetration(pbs)
	var pts: Array[Vector3] = []
	for n: String in pbs:
		pts.append((pbs[n] as PhysicalBone3D).global_position)
		pts.append(_end(pbs[n]))
	var extent: float = 0.0
	for a: Vector3 in pts:
		for b: Vector3 in pts:
			extent = maxf(extent, a.distance_to(b))
	var origin: Vector3 = (pbs["pelvis"] as PhysicalBone3D).global_position
	var pose: Array = []
	for v: Vector3 in pts:
		var q: Vector3 = (v - origin).rotated(Vector3.UP, -yaw)
		pose.append([q.x, q.y, q.z])
	var lowest: float = INF
	for v: Vector3 in pts:
		lowest = minf(lowest, v.y - ground)
	var rest_head_y: float = (pbs["Head"] as PhysicalBone3D).global_position.y - ground
	var out: Dictionary = {"body": String(id), "dir": dir, "state": state, "weapon": String(weapon), "speed_before": speed,
			"pelvis_speed_first_tick": first_vel, "h0_pelvis": h0, "t_pelvis_035": t35, "freefall_m_in_t35": ff,
			"drop_to_035_m": h0 - 0.35, "drop_at_025s": drop25, "t_still": t_still, "travel": travel, "peak_lin": peak_lin,
			"peak_ang": peak_ang, "rest_pelvis_y": (pbs["pelvis"] as PhysicalBone3D).global_position.y - ground, "rest_head_y": rest_head_y,
			"joints_rest": joints, "joints_death": joints0, "cone_dev_from_death": cone_dev, "outside": outside,
			"outside_count": outside.size(), "penetration": pen, "extent": extent, "lowest": lowest, "pose": pose, "series": series}
	foe.queue_free()
	await _frames(5)
	return out


func _end(pb: PhysicalBone3D) -> Vector3:
	var shape: CollisionShape3D = pb.get_child(0) as CollisionShape3D
	return pb.global_transform * (shape.transform.origin * 2.0)


func _snapshot(pbs: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for n: String in pbs:
		out[n] = [(pbs[n] as PhysicalBone3D).global_transform, _end(pbs[n])]
	return out


func _model_forward(sk: Skeleton3D) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for s: String in ["l", "r"]:
		var foot: int = sk.find_bone("foot_" + s)
		var ball: int = sk.find_bone("ball_" + s)
		if foot >= 0 and ball >= 0:
			var d: Vector3 = sk.get_bone_global_rest(ball).origin - sk.get_bone_global_rest(foot).origin
			d.y = 0.0
			sum += d.normalized()
	return sum.normalized()


func _rest_basis(sk: Skeleton3D, bone: String) -> Basis:
	return sk.get_bone_global_rest(sk.find_bone(bone)).basis.orthonormalized()


## Flexion (deg, positive the natural way) and sideways bend of `child` on `parent`; `forward_way` +1: bends forward (elbow), -1: back (knee).
func _hinge(snap: Dictionary, sk: Skeleton3D, fwd: Vector3, parent: String, child: String, forward_way: float) -> Array:
	var pt: Transform3D = snap[parent][0]
	var p: Vector3 = (snap[child][0].origin - pt.origin).normalized()
	var c: Vector3 = (snap[child][1] - snap[child][0].origin).normalized()
	var bend: Vector3 = pt.basis.orthonormalized() * (_rest_basis(sk, parent).inverse() * fwd) * forward_way
	bend = (bend - p * bend.dot(p)).normalized()
	var lat: Vector3 = p.cross(bend).normalized()
	return [rad_to_deg(atan2(c.dot(bend), c.dot(p))), rad_to_deg(asin(clampf(c.dot(lat), -1.0, 1.0))), rad_to_deg(p.angle_to(c))]


## Swing of the child's long axis and twist about it, from the rest relation of the two bones.
func _swing_twist(snap: Dictionary, sk: Skeleton3D, parent: String, child: String) -> Array:
	var rest_rel: Basis = _rest_basis(sk, parent).inverse() * _rest_basis(sk, child)
	var now_rel: Basis = (snap[parent][0].basis.orthonormalized() as Basis).inverse() * (snap[child][0].basis.orthonormalized() as Basis)
	var d: Quaternion = (rest_rel.inverse() * now_rel).get_rotation_quaternion()
	var tw: Quaternion = Quaternion(0.0, d.y, 0.0, d.w)
	var twist: float = 0.0
	if tw.length() > 0.0001:
		tw = tw.normalized()
		twist = rad_to_deg(2.0 * atan2(tw.y, tw.w))
		twist = wrapf(twist, -180.0, 180.0)
	var axis: Vector3 = d * Vector3.UP
	return [rad_to_deg(axis.angle_to(Vector3.UP)), twist]


func _joints(snap: Dictionary, sk: Skeleton3D, fwd: Vector3) -> Dictionary:
	var out: Dictionary = {}
	for s: String in ["l", "r"]:
		out["knee_" + s] = _hinge(snap, sk, fwd, "thigh_" + s, "calf_" + s, -1.0)
		out["elbow_" + s] = _hinge(snap, sk, fwd, "upperarm_" + s, "lowerarm_" + s, 1.0)
		out["hip_" + s] = _swing_twist(snap, sk, "pelvis", "thigh_" + s)
		out["shoulder_" + s] = _swing_twist(snap, sk, "spine_03", "upperarm_" + s)
	out["neck"] = _swing_twist(snap, sk, "spine_03", "Head")
	out["spine_low"] = _swing_twist(snap, sk, "pelvis", "spine_01")
	out["spine_up"] = _swing_twist(snap, sk, "spine_01", "spine_03")
	return out


## Human limits used: knee and elbow flexion -10..150 and no sideways bend over 25; hip swing 120, twist 50; shoulder twist 100;
## neck swing 60, twist 80; each spine joint swing 45, twist 40.
func _outside(j: Dictionary) -> Array:
	var out: Array = []
	for n: String in j:
		var v: Array = j[n]
		var bad: bool = false
		if n.begins_with("knee") or n.begins_with("elbow"):
			bad = v[2] > 155.0 or (v[2] > 25.0 and (v[0] < -10.0 or absf(v[1]) > 25.0))
		elif n.begins_with("hip"):
			bad = v[0] > 120.0 or absf(v[1]) > 50.0
		elif n.begins_with("shoulder"):
			bad = absf(v[1]) > 100.0
		elif n == "neck":
			bad = v[0] > 60.0 or absf(v[1]) > 80.0
		else:
			bad = v[0] > 45.0 or absf(v[1]) > 40.0
		if bad:
			out.append(n)
	return out


## How far each cone joint has turned from the pose at death: swing of the joint's own X axis (the engine's cone axis) and of the bone.
func _cone_dev(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for pair: Array in [["pelvis", "spine_01"], ["spine_01", "spine_03"], ["spine_03", "Head"], ["spine_03", "upperarm_l"],
			["spine_03", "upperarm_r"], ["pelvis", "thigh_l"], ["pelvis", "thigh_r"]]:
		var p: String = pair[0]
		var c: String = pair[1]
		var r0: Basis = (a[p][0].basis.orthonormalized() as Basis).inverse() * (a[c][0].basis.orthonormalized() as Basis)
		var r1: Basis = (b[p][0].basis.orthonormalized() as Basis).inverse() * (b[c][0].basis.orthonormalized() as Basis)
		var d: Basis = r0.inverse() * r1
		out[c] = [rad_to_deg((d * Vector3.RIGHT).angle_to(Vector3.RIGHT)), rad_to_deg((d * Vector3.UP).angle_to(Vector3.UP))]
	return out


func _penetration(pbs: Dictionary) -> Dictionary:
	var torso: Array = ["pelvis", "spine_01", "spine_03"]
	var adjacent: Array = [["pelvis", "spine_01"], ["spine_01", "spine_03"], ["spine_03", "Head"], ["spine_03", "upperarm_l"],
			["spine_03", "upperarm_r"], ["pelvis", "thigh_l"], ["pelvis", "thigh_r"], ["upperarm_l", "lowerarm_l"],
			["upperarm_r", "lowerarm_r"], ["thigh_l", "calf_l"], ["thigh_r", "calf_r"], ["pelvis", "spine_03"],
			["spine_01", "thigh_l"], ["spine_01", "thigh_r"], ["spine_01", "upperarm_l"], ["spine_01", "upperarm_r"],
			["thigh_l", "thigh_r"], ["spine_01", "Head"]]
	var names: Array = pbs.keys()
	var limb_torso: float = 0.0
	var limb_limb: float = 0.0
	var worst: String = ""
	var count: int = 0
	for i: int in range(names.size()):
		for k: int in range(i + 1, names.size()):
			var a: String = names[i]
			var b: String = names[k]
			if adjacent.has([a, b]) or adjacent.has([b, a]) or (torso.has(a) and torso.has(b)):
				continue
			var pa: PhysicalBone3D = pbs[a]
			var pb: PhysicalBone3D = pbs[b]
			var seg: PackedVector3Array = Geometry3D.get_closest_points_between_segments(pa.global_position, _end(pa), pb.global_position, _end(pb))
			var ra: float = ((pa.get_child(0) as CollisionShape3D).shape as CapsuleShape3D).radius
			var rb: float = ((pb.get_child(0) as CollisionShape3D).shape as CapsuleShape3D).radius
			var depth: float = ra + rb - seg[0].distance_to(seg[1])
			if depth > 0.02:
				count += 1
				if torso.has(a) or torso.has(b):
					if depth > limb_torso:
						limb_torso = depth
						worst = a + "/" + b
				else:
					limb_limb = maxf(limb_limb, depth)
	return {"limb_torso_m": limb_torso, "limb_limb_m": limb_limb, "pairs_over_2cm": count, "worst": worst}


func _read_props(pbs: Dictionary, sk: Skeleton3D, model_fwd: Vector3, props: Dictionary, actor_fwd: Vector3) -> void:
	for n: String in pbs:
		var pb: PhysicalBone3D = pbs[n]
		var d: Dictionary = {"joint_type": pb.joint_type, "mass": pb.mass, "gravity_scale": pb.gravity_scale, "linear_damp": pb.linear_damp,
				"angular_damp": pb.angular_damp, "linear_damp_mode": pb.linear_damp_mode, "angular_damp_mode": pb.angular_damp_mode,
				"friction": pb.friction, "bounce": pb.bounce, "layer": pb.collision_layer, "mask": pb.collision_mask,
				"can_sleep": pb.can_sleep, "joint_offset": str(pb.joint_offset), "body_offset": str(pb.body_offset)}
		for pl: Dictionary in pb.get_property_list():
			var pname: String = pl["name"]
			if pname.begins_with("joint_constraints/"):
				d[pname] = pb.get(pname)
		var basis: Basis = pb.global_transform.basis.orthonormalized()
		var bone_axis: Vector3 = (_end(pb) - pb.global_position)
		if bone_axis.length() > 0.01:
			d["cone_axis_X_vs_bone_deg"] = rad_to_deg(basis.x.angle_to(bone_axis.normalized()))
			d["hinge_axis_Z_vs_bone_deg"] = rad_to_deg(basis.z.angle_to(bone_axis.normalized()))
		var lateral: Vector3 = actor_fwd.cross(Vector3.UP).normalized()
		d["joint_Z_world_vs_body_side_deg"] = rad_to_deg(acos(absf(basis.z.dot(lateral))))
		d["joint_Z_rest_vs_side_deg"] = rad_to_deg(acos(absf(_rest_basis(sk, n).z.dot(model_fwd.cross(Vector3.UP).normalized()))))
		d["joint_Z_rest_vs_forward_deg"] = rad_to_deg(acos(absf(_rest_basis(sk, n).z.dot(model_fwd))))
		props[n] = d
	props["_engine"] = {"gravity": ProjectSettings.get_setting("physics/3d/default_gravity"),
			"default_linear_damp": ProjectSettings.get_setting("physics/3d/default_linear_damp"),
			"default_angular_damp": ProjectSettings.get_setting("physics/3d/default_angular_damp"), "model_forward": str(model_fwd)}
