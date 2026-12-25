extends "res://tools/capture/exact_cut_capture.gd"
## Review clip of every player weapon with exact cuts on, through the player's eyes and the real combat code: one segment per
## weapon and place, a blow or two, the killing blow with the fall, and after each a steady close look ON the wound (on the
## living man from where one fights, on the corpse from the side the wound faces). Bodies keep their physics.
## Frames s<segment>_<number>.jpg at 30 per second of game time. --segments=1,4 records only those, --stills=1 renders only
## one picture per close look (look_<segment>_<n>.png, to find framing), --light=H the hour. Needs a renderer.
## godot <project> res://tools/capture/weapons_clip_capture.tscn -- --out=<dir> --size=960x540 --segments=1

var _clip_hour: float = 12.0
var _usual_fov: float = 75.0
var _where_now: String = ""
var _stills: bool = false
var _look_index: int = 0

const HOLD_TICKS: int = 66              # a close look: 1.1 s, after the walk up to it
const CORPSE_TICKS: int = 72
const HOLD_EVERY: int = 6               # a still look renders every sixth tick and writes it three times


func _run_shots() -> void:
	ExactCuts.enabled = true
	DismemberGuard.gore_level = maxi(["normal", "high", "extreme"].find(arg("gore", "normal")), 0) as DismemberGuard.Gore
	ExactCuts.tuning().wait_ticks_max = 100000
	ExactCuts.tuning().dent_late_s = 1000.0          # a software renderer is slow: the dent still counts
	_stills = arg("stills", "") != ""
	_clip_hour = arg("light", "9").to_float()
	camera.current = false
	var layer: CanvasLayer = CanvasLayer.new()
	viewport.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(0.0, float(size.y) - float(size.y) / 10.0)
	_label.size = Vector2(float(size.x), float(size.y) / 12.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", maxi(floori(float(size.y) / 19.0), 14))
	_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_usual_fov = _p.camera.fov
	for n: String in arg("segments", "1,2,3,4,5,6,7,8,9,10").split(",", false):
		match n.to_int():
			1:
				await _club_head()
			2:
				await _club_body()
			3:
				await _club_arm()
			4:
				await _fork()
			5:
				await _knife_two()
			6:
				await _thrown()
			7:
				await _sword_thrust()
			8:
				await _sword_arm()
			9:
				await _axe()
			10:
				await _bow()
			11:
				await _gore_blow(11, "club", &"en_villager", 0, CLUB_SLOT, 1.05, "head")
			12:
				await _gore_blow(12, "sword", &"en_brigand", 0, SWORD_SLOT, 1.15, "arm")
			13:
				await _gore_blow(13, "pitchfork", &"en_villager", 0, FORK_SLOT, 1.45, "spine_02")


# ------------------------------------------------------------------------------------------ the parts of a segment
func _open_segment(number: int, text: String, id: StringName, variant: int, slot: int, distance: float) -> CombatActor:
	print("[CAPTURE] frames so far in segment %d: %d" % [_segment_index, _frame])
	var foe: CombatActor = await _stage(number, text, id, variant, slot, _clip_hour, distance)
	_p.set_lantern_lit(true)
	_p.camera.fov = _usual_fov
	_look_index = 0
	_step(2)
	return foe


func _rec() -> void:
	_record = not _stills


func _point(foe: CombatActor, where: String) -> Vector3:
	match where:
		"head":
			return _bone_at(foe.skeleton, "Head") + Vector3(0.0, 0.07, 0.0)
		"neck":
			return _bone_at(foe.skeleton, "neck_01") + Vector3(0.0, 0.03, 0.0)
		"arm":
			return _bone_at(foe.skeleton, "upperarm_l").lerp(_bone_at(foe.skeleton, "lowerarm_l"), 0.5)
	return _bone_at(foe.skeleton, where)


func _parts(where: String) -> Array[Enums.BodyPart]:
	match where:
		"head", "neck":
			return [Enums.BodyPart.HEAD]
		"arm":
			return [Enums.BodyPart.ARM_L]
	return [Enums.BodyPart.TORSO]


func _ready_to_strike(foe: CombatActor, layers: Dictionary[HitZone, int], where: String, distance: float) -> void:
	_where_now = where
	_open_zones(foe, layers, _parts(where))
	_aim(distance, _point(foe, where))
	_step(60)                                       # after a walk up to him the eyes are still coming back to their height
	_aim(distance, _point(foe, where))
	_step(2)


func _log_blow(foe: CombatActor, had: int, label: String) -> void:
	print("[CAPTURE] BLOW %s hit=%s dead=%s where=%s" % [label, str(foe.hits_taken > had), str(foe.is_dead()), _where_now])
	_report(label, foe)
	var exact: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if exact != null:
		print("[CAPTURE] %s dents=%d broken=%d piece=%s stuck=%d" % [label, exact.dents, exact.broken.size(),
				str(exact.last_piece != null), ProjectilePool.ensure(foe).stuck_list().size()])


func _quick(foe: CombatActor, label: String, after: int) -> void:
	var had: int = foe.hits_taken
	await _light_blow(after)
	_log_blow(foe, had, label)


func _strong(foe: CombatActor, label: String, after: int) -> void:
	var had: int = foe.hits_taken
	await _heavy_blow(1)
	var waited: int = 0
	while foe.hits_taken == had and waited < 70:
		await _play(1)
		waited += 1
	await _play(after)
	_log_blow(foe, had, label)


func _slow_on(on: bool, text: String) -> void:
	_hold_every = 1 if on else 2
	_label.text = text + (", slow" if on else "")


## Where the last wound is now (world) and which way it faces, on the body as it is drawn, standing or lying.
func _wound_spot(foe: CombatActor, fallback: Vector3) -> Array[Vector3]:
	var toward: Vector3 = (_p.camera.global_position - fallback).normalized()
	var out: Array[Vector3] = [fallback, toward]
	var exact: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if exact == null or exact.last_wound == null:
		print("[CAPTURE] FAIL no wound to look at")
		return out
	var sk: Skeleton3D = foe.skeleton
	var cutter: Dismemberment = foe.get_node("Dismemberment") as Dismemberment
	var map: SegmentMap = cutter.segment_map()
	var poses: Array[Transform3D] = []
	var breaks: Array[Vector3] = []
	var grab: Callable = func() -> void:
		poses.assign(ExactBody.pose_of(sk, map))
		breaks.clear()
		for limb: ExactBrokenLimb in exact.broken:
			breaks.append(sk.get_bone_global_pose(limb.bone) * limb.point)
	sk.skeleton_updated.connect(grab)
	await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().process_frame
	sk.skeleton_updated.disconnect(grab)
	if poses.is_empty():
		poses.assign(ExactBody.pose_of(sk, map))
	var w: ExactWound = exact.last_wound
	var rests: PackedVector3Array = PackedVector3Array()
	if w.kind == ExactWound.Kind.STAB:
		rests = w.points
	elif w.kind == ExactWound.Kind.CRUSH:
		rests = PackedVector3Array([w.points[0].lerp(w.way, 0.6) if w.way != Vector3.ZERO else w.points[0]])
	else:
		rests = PackedVector3Array([w.points[floori(float(w.points.size()) / 2.0)]])
	var src: MeshSlicer.Source = MeshSlicer.read(cutter.body_mesh().mesh as ArrayMesh)
	var posed: PackedVector3Array = MeshSlicer.skin(src, poses)
	var at: Vector3 = Vector3.ZERO
	var facing: Vector3 = Vector3.ZERO
	for rest: Vector3 in rests:
		var best: int = 0
		for v: int in range(src.verts.size()):
			if src.verts[v].distance_squared_to(rest) < src.verts[best].distance_squared_to(rest):
				best = v
		at += posed[best]
		var basis: Vector3 = Vector3.ZERO
		for j: int in range(src.stride):
			var weight: float = src.weights[best * src.stride + j]
			if weight > 0.0:
				basis += poses[src.bones[best * src.stride + j]].basis * w.normals[0] * weight
		facing += basis
	out[0] = sk.global_transform * (at / float(rests.size()))
	out[1] = (sk.global_transform.basis * facing).normalized()
	if not exact.broken.is_empty():                      # a broken limb is looked at at its break
		var limb: ExactBrokenLimb = exact.broken[0]
		out[0] = sk.global_transform * (breaks[0] if not breaks.is_empty() else sk.get_bone_global_pose(limb.bone) * limb.point)
		out[1] = Vector3(0.0, 1.0, 0.0) if foe.is_dead() else out[1]
	print("[CAPTURE] wound at %s facing %s" % [out[0], out[1]])
	return out


## The player walks to where the wound is seen from the side it faces, the eyes going onto it and narrowing on it.
func _walk_to_wound(spot: Vector3, facing: Vector3, away: float, fov: float, living: bool) -> void:
	var to_me: Vector3 = Vector3(_p.global_position.x - spot.x, 0.0, _p.global_position.z - spot.z).normalized()
	var side: Vector3 = Vector3(facing.x, 0.0, facing.z)
	var dir: Vector3 = side.normalized() if side.length() > 0.35 else to_me
	if living and dir.dot(to_me) < 0.6:                  # he still faces the player: no walking round his back
		dir = (dir + to_me * 1.5).normalized()
	_fov_to = fov
	var seen: Vector3 = _p.camera.global_position - _p.camera.global_basis.z * _p.camera.global_position.distance_to(spot)
	await _glide(30, Vector3(spot.x, _spawn.y, spot.z) + dir * away, seen, spot)


## A steady look at `spot`.
func _hold(spot: Vector3, ticks: int) -> void:
	_look_spot = spot
	_hold_every = HOLD_EVERY
	await _play(ticks)
	_look_spot = Vector3.ZERO
	_hold_every = 2
	if _stills:
		_look_index += 1
		var v: Vector3 = spot - _p.camera.global_position
		_p.set_look(atan2(-v.x, -v.z), atan2(v.y, Vector2(v.x, v.z).length()))
		_p.camera.fov = _fov_to if _fov_to > 0.0 else _usual_fov
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		viewport.get_texture().get_image().save_png(out_dir.path_join("look_%02d_%d.png" % [_segment_index, _look_index]))


## The close look at the wound of a standing man, and back to fighting distance.
func _look_closer(foe: CombatActor, away: float, fov: float, distance: float, fallback: String) -> void:
	var hidden: Array[Node] = _hide_hands()
	var spot: Array[Vector3] = await _wound_spot(foe, _point(foe, fallback))
	await _walk_to_wound(spot[0], spot[1], away, fov, true)
	spot = await _wound_spot(foe, _point(foe, fallback))
	await _hold(spot[0], HOLD_TICKS)
	_fov_to = _usual_fov
	await _glide(18, Vector3(foe.global_position.x, _spawn.y, foe.global_position.z + distance), spot[0], _point(foe, fallback))
	_fov_to = 0.0
	_fov = 0.0
	_p.camera.fov = _usual_fov
	_show(hidden)


## The picture held just after a blow (the game stopped, the man still on his feet) and a close look: for a wound that he
## then falls onto, or a break that the fall turns out of sight.
func _held_look(foe: CombatActor, fallback: String, text: String, away: float, fov: float) -> void:
	get_tree().paused = true
	_label.text = text
	var hidden: Array[Node] = _hide_hands()
	var spot: Array[Vector3] = await _wound_spot(foe, _point(foe, fallback))
	await _walk_to_wound(spot[0], Vector3.ZERO, away, fov, true)
	await _hold(spot[0], HOLD_TICKS)
	_fov_to = 0.0
	_fov = 0.0
	_p.camera.fov = _usual_fov
	_show(hidden)
	get_tree().paused = false


## The player walks to `to`, the eyes passing from one point to another on the way (never off the body between them).
func _glide(ticks: int, to: Vector3, from_look: Vector3, to_look: Vector3) -> void:
	var from: Vector3 = _p.global_position
	var wide: float = _p.camera.fov
	for i: int in range(ticks):
		var k: float = smoothstep(0.0, 1.0, float(i + 1) / float(ticks))
		if _fov_to > 0.0:
			_fov = lerpf(wide, _fov_to, k)
			_p.camera.fov = _fov
		_p.global_position = from.lerp(to, k)
		var v: Vector3 = from_look.lerp(to_look, k) - _p.camera.global_position
		_yaw = atan2(-v.x, -v.z)
		_pitch = atan2(v.y, Vector2(v.x, v.z).length())
		_p.set_look(_yaw, _pitch)
		await _play(1)


## Where a bone of the fallen body is (the ragdoll's own bone once he is down).
func _lying(foe: CombatActor, bone: String) -> Vector3:
	if foe.ragdoll != null:
		for pb: PhysicalBone3D in foe.ragdoll.bones:
			var named: String = pb.get(&"bone_name")
			if named == bone:
				return pb.global_position
		return foe.ragdoll.bones[0].global_position
	return foe.global_position + Vector3(0.0, 0.3, 0.0)


## The eyes go down with him while the player gives ground.
func _watch_fall(foe: CombatActor, ticks: int) -> void:
	if not foe.is_dead():
		print("[CAPTURE] FAIL not dead")
	foe.set_physics_process(true)
	for i: int in range(ticks):
		var at: Vector3 = _lying(foe, "spine_01")
		_look_spot = at + Vector3(0.0, 0.1, 0.0)
		var flat: Vector3 = Vector3(_p.global_position.x - at.x, 0.0, _p.global_position.z - at.z)
		if flat.length() < 1.75:
			_p.global_position += flat.normalized() * 0.014
		await _play(1)
	_look_spot = Vector3.ZERO


## Over to the side of the body the wound is on, and down to it.
func _look_corpse(foe: CombatActor, fov: float, fallback: String, away: float = 0.75) -> void:
	var hidden: Array[Node] = _hide_hands()
	var spot: Array[Vector3] = await _wound_spot(foe, _lying(foe, fallback))
	if spot[1].y < -0.5:
		print("[CAPTURE] NOTE the wound faces the ground")
	await _walk_to_wound(spot[0], spot[1], away, fov, false)
	spot = await _wound_spot(foe, _lying(foe, fallback))
	await _hold(spot[0], CORPSE_TICKS)
	_fov_to = 0.0
	_fov = 0.0
	_show(hidden)


## The look at the corpse only where the wound has not landed underneath him.
func _look_corpse_if_up(foe: CombatActor, fov: float, fallback: String) -> void:
	var spot: Array[Vector3] = await _wound_spot(foe, _lying(foe, fallback))
	if spot[1].y > 0.3:
		await _look_corpse(foe, fov, fallback)
	else:
		print("[CAPTURE] NOTE no corpse look, the wound faces %s" % spot[1])


## As _look_corpse, at a place given (a parted limb and its stump).
func _look_at_place(at: Vector3, away: float, fov: float, from_side: Vector3 = Vector3.ZERO) -> void:
	var hidden: Array[Node] = _hide_hands()
	await _walk_to_wound(at, from_side.normalized(), away, fov, false)
	await _hold(at, CORPSE_TICKS)
	_fov_to = 0.0
	_fov = 0.0
	_show(hidden)


## One killing blow at the gore level asked for, for comparing the levels: the blow, the fall, a close look. Short.
func _gore_blow(number: int, weapon: String, id: StringName, variant: int, slot: int, distance: float, where: String) -> void:
	if BloodFx.instance() != null:
		BloodFx.instance().free()                  # (nothing left of the blow before)
	BloodFx.ensure(world_root)
	var name_: String = "%s - %s" % [arg("gore", "normal").to_upper(), weapon]
	var foe: CombatActor = await _open_segment(number, name_, id, variant, slot, distance)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, where, distance)
	foe.health = 1.0
	_rec()
	await _play(10)
	await _strong(foe, weapon, 6)
	await _watch_fall(foe, 58)
	var at: Vector3 = _lying(foe, "spine_02")
	var exact: ExactBody = foe.get_node_or_null(ExactBody.NAME) as ExactBody
	if slot == SWORD_SLOT and exact != null and exact.last_piece != null and is_instance_valid(exact.last_piece):
		at = at.lerp(exact.last_piece.global_position, 0.3)
	await _short_look(at, 1.15, 42.0)


## As _look_at_place, held shorter.
func _short_look(at: Vector3, away: float, fov: float) -> void:
	var hidden: Array[Node] = _hide_hands()
	await _walk_to_wound(at, Vector3.ZERO, away, fov, false)
	await _hold(at, 36)
	_fov_to = 0.0
	_fov = 0.0
	_show(hidden)


# ------------------------------------------------------------------------------------------ the segments
func _club_head() -> void:
	var name_: String = "Club - head"
	var foe: CombatActor = await _open_segment(1, name_, &"en_villager", 0, CLUB_SLOT, 1.05)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "head", 1.05)
	_rec()
	await _play(12)
	await _quick(foe, "club-head-light", 22)
	await _look_closer(foe, 0.95, 22.0, 1.05, "head")
	_ready_to_strike(foe, layers, "head", 1.05)
	foe.health = 1.0
	_slow_on(true, name_ + ", killing blow")
	await _strong(foe, "club-head-kill", 8)
	_slow_on(false, name_ + ", killing blow")
	await _watch_fall(foe, 60)
	await _look_corpse(foe, 19.0, "Head")


func _club_body() -> void:
	var name_: String = "Club - body"
	var foe: CombatActor = await _open_segment(2, name_, &"en_penitent", 0, CLUB_SLOT, 1.05)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_02", 1.05)
	_rec()
	await _play(12)
	await _quick(foe, "club-body-light", 22)
	await _look_closer(foe, 1.05, 28.0, 1.05, "spine_02")
	_ready_to_strike(foe, layers, "spine_02", 1.05)
	foe.health = 1.0
	_label.text = name_ + ", killing blow"
	await _strong(foe, "club-body-kill", 8)
	await _watch_fall(foe, 60)
	await _look_corpse(foe, 28.0, "spine_03")


func _club_arm() -> void:
	var name_: String = "Club - arm"
	var foe: CombatActor = await _open_segment(3, name_, StringName(arg("arm-id", "en_villager")), 0, CLUB_SLOT, 1.05)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "arm", 1.05)
	for part: Enums.BodyPart in _parts("arm"):
		foe.part_damage[part] = 100.0
	foe.health = 1.0
	_rec()
	await _play(14)
	_label.text = name_ + ", killing blow that breaks it"
	_slow_on(true, _label.text)
	await _strong(foe, "club-arm-kill", 6)
	_slow_on(false, name_ + ", killing blow that breaks it")
	await _held_look(foe, "arm", name_ + ", the break, held still", 1.0, 30.0)
	_label.text = name_ + ", killing blow that breaks it"
	_p.global_position = Vector3(foe.global_position.x, _spawn.y, foe.global_position.z + 1.6)
	await _watch_fall(foe, 62)
	await _look_corpse(foe, 24.0, "lowerarm_l", 0.7)


func _fork() -> void:
	var name_: String = "Pitchfork - body"
	var foe: CombatActor = await _open_segment(4, name_, StringName(arg("fork-id", "en_watchman")), arg("fork-v", "0").to_int(), FORK_SLOT, 1.55)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, arg("fork-at", "spine_03"), 1.55)
	_rec()
	await _play(12)
	await _quick(foe, "fork-light", 26)
	await _look_closer(foe, 0.9, 24.0, 1.55, "spine_03")
	var frame: int = _frame
	foe = await _stage(4, name_ + ", killing blow", StringName(arg("fork2-id", "en_villager")), arg("fork2-v", "0").to_int(), FORK_SLOT, _clip_hour, 1.55)
	_frame = frame
	_p.set_lantern_lit(true)
	_p.camera.fov = _usual_fov
	layers = {}
	_ready_to_strike(foe, layers, "spine_02", 1.55)
	foe.health = 1.0
	_rec()
	await _play(10)
	await _strong(foe, "fork-kill", 8)
	await _watch_fall(foe, 84)                      # (he falls on his front, the holes under him: no look at the corpse)


func _knife_two() -> void:
	var name_: String = "Knife - cut under the chin"
	var foe: CombatActor = await _open_segment(5, name_, &"en_villager", 0, KNIFE_SLOT, 0.85)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, arg("knife-at", "neck"), 0.85)
	var exact: ExactBody = ExactBody.of(foe)
	_rec()
	await _play(12)
	for i: int in range(3):
		await _quick(foe, "knife-neck-%d" % i, 14)
		if exact.last_wound != null and exact.last_wound.kind == ExactWound.Kind.GASH:
			break
	await _play(6)
	await _look_closer(foe, 0.9, 22.0, 0.95, arg("knife-at", "neck"))
	name_ = "Knife - stab to the chest"
	# from a step further back: the heavy knife's lunge from 0.85 m carries the eyes up into his head
	var stab_from: float = arg("stab-d", "1.3").to_float()
	_aim(stab_from, _point(foe, "spine_03"))
	_ready_to_strike(foe, layers, "spine_03", stab_from)
	_label.text = name_
	await _play(8)
	await _strong(foe, "knife-chest", 20)
	await _look_closer(foe, 0.95, 24.0, stab_from, "spine_03")
	await _play(10)


func _sword_thrust() -> void:
	var name_: String = "Arming sword - thrust to the body"
	var foe: CombatActor = await _open_segment(7, name_, StringName(arg("thrust-id", "en_villager")), arg("thrust-v", "0").to_int(), SWORD_SLOT, 1.15)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_02", 1.15)
	await _thrust(foe, layers, "sword-thrust", false)
	await _look_closer(foe, 0.95, 26.0, 1.15, "spine_02")
	_ready_to_strike(foe, layers, "spine_02", 1.15)
	foe.health = 1.0
	_label.text = name_ + ", killing"
	await _thrust(foe, layers, "sword-thrust-kill", true)
	await _watch_fall(foe, 60)
	await _look_corpse(foe, 22.0, "spine_02")


## The sword's third light move is its thrust: two cuts at the air (nothing can be struck), then the thrust lands.
func _thrust(foe: CombatActor, layers: Dictionary[HitZone, int], label: String, recording: bool) -> void:
	_step(100)
	_open_zones(foe, layers, [Enums.BodyPart.ARM_R] as Array[Enums.BodyPart])
	for z: HitZone in foe.zones:
		z.collision_layer = 0
	await _frames(1)
	_record = false
	_p.stamina.value = 100.0
	await _play(1, false, true)
	var presses: int = 0
	var on: bool = false
	var had: int = foe.hits_taken
	for i: int in range(200):
		_p.stamina.value = 100.0
		var press: bool = i % 6 == 2 and presses < 2
		if press:
			presses += 1
		await _play(1, false, press)
		var move: MoveDef = _p.combat.move
		if not on and move != null and String(move.id) == "mv_sword_light_3":
			on = true
			_rec()
			_open_zones(foe, layers, _parts(_where_now))
		if foe.hits_taken > had:
			break
	_rec()
	await _play(8 if recording else 24)
	_log_blow(foe, had, label)


func _sword_arm() -> void:
	var name_: String = "Arming sword - cut to the arm"
	var foe: CombatActor = await _open_segment(8, name_, &"en_brigand", 0, SWORD_SLOT, 1.15)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "arm", 1.15)
	_rec()
	await _play(12)
	await _quick(foe, "sword-arm-light", 22)
	await _look_closer(foe, 1.0, 28.0, 1.15, "arm")
	_ready_to_strike(foe, layers, "arm", 1.15)
	foe.health = 1.0
	_slow_on(true, "Arming sword - the arm comes off")
	var exact: ExactBody = ExactBody.of(foe)
	await _strong(foe, "sword-arm-kill", 8)
	_slow_on(false, "Arming sword - the arm comes off")
	await _held_look(foe, "arm", "Arming sword - the arm comes off, held still", 1.4, 40.0)
	_label.text = "Arming sword - the arm comes off"
	await _watch_fall(foe, 80)
	var part: Node3D = exact.last_piece
	if part != null and is_instance_valid(part):
		var bit: MeshInstance3D = part as MeshInstance3D
		var at: Vector3 = bit.global_transform * bit.get_aabb().get_center() if bit != null else part.global_position
		await _look_at_place(at, 0.8, 30.0)
	else:
		print("[CAPTURE] FAIL no piece")


func _axe() -> void:
	var name_: String = "Hand axe - chop to the body"
	var foe: CombatActor = await _open_segment(9, name_, StringName(arg("axe-id", "en_villager")), arg("axe-v", "1").to_int(), AXE_SLOT, 1.1)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_03", 1.1)
	_rec()
	await _play(12)
	await _quick(foe, "axe-body", 22)
	await _look_closer(foe, 1.0, 26.0, 1.1, "spine_03")
	_ready_to_strike(foe, layers, "neck", 1.1)
	foe.health = 1.0
	_label.text = "Hand axe - killing blow to the neck"
	var exact: ExactBody = ExactBody.of(foe)
	await _strong(foe, "axe-neck-kill", 8)
	await _watch_fall(foe, 66)
	var part: Node3D = exact.last_piece
	if part != null and is_instance_valid(part):
		var at: Vector3 = _lying(foe, "neck_01")
		if part.global_position.distance_to(at) < 0.8:
			at = at.lerp(part.global_position, 0.5)
		await _look_at_place(at, 0.8, 34.0)
	else:
		await _look_corpse(foe, 26.0, "neck_01")


## One arrow or thrown knife with the body before the player: true once it has struck.
func _loose(foe: CombatActor, label: String, draw_ticks: int, after: int = 30) -> void:
	var aim: Array[StringName] = [InputActions.BLOCK]
	var both: Array[StringName] = [InputActions.BLOCK, InputActions.ATTACK]
	var none: Array[StringName] = []
	var had: int = foe.hits_taken
	_p.stamina.value = 100.0
	for i: int in range(draw_ticks):
		await _cmd(aim, aim if i == 0 else none)
	await _cmd(both, [InputActions.ATTACK] as Array[StringName])
	for i: int in range(80 if _p.combat.weapon.id == &"wpn_bow" else 30):
		if foe.hits_taken > had:
			break
		await _cmd(both, none)
	for i: int in range(after):
		await _cmd(aim if foe.hits_taken == had else none, none)
		if foe.hits_taken > had and i > 8:
			break
	_log_blow(foe, had, label)


func _ranged_segment(number: int, name_: String, id: StringName, variant: int, slot: int, away: float) -> void:
	var foe: CombatActor = await _open_segment(number, name_, id, variant, slot, away)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_03", away)
	await _play(20)
	_rec()
	await _loose(foe, name_, 26)
	await _look_closer(foe, 1.0, 24.0, away, "spine_03")
	for i: int in range(50):
		_record = false
		_step(1)
		await get_tree().physics_frame
	_rec()
	_ready_to_strike(foe, layers, arg("second-%d" % number, "spine_02"), away)
	foe.health = 1.0
	_label.text = name_ + ", killing"
	await _loose(foe, name_ + " kill", 24, 10)
	# which way a shot man falls is chance: both wounds are looked at before he drops
	await _held_look(foe, "spine_02", name_ + ", killing, held still", 1.3, 26.0)
	_label.text = name_ + ", killing"
	await _watch_fall(foe, 60)
	await _look_corpse_if_up(foe, 26.0, "spine_02")


func _thrown() -> void:
	await _ranged_segment(6, "Throwing knife - body", StringName(arg("thrown-id", "en_villager")), arg("thrown-v", "0").to_int(), THROWN_SLOT, 2.3)


func _bow() -> void:
	await _ranged_segment(10, "Bow - body", &"en_penitent", 1, BOW_SLOT, 3.0)
