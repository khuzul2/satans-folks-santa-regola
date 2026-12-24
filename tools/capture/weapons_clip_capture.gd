extends "res://tools/capture/exact_cut_capture.gd"
## Review clip of every player weapon with exact cuts on, through the player's eyes and the real combat code: one segment per
## weapon and place, a blow or two, the killing blow with the fall, and a short closer look at each wound.
## Frames s<segment>_<number>.jpg at 30 per second of game time. --segments=1,4 records only those, --every=N renders every
## Nth tick only (framing stills), --light=H the hour. Needs a renderer (never --headless).
## godot <project> res://tools/capture/weapons_clip_capture.tscn -- --out=<dir> --size=960x540 --segments=1

var _clip_hour: float = 12.0
var _usual_fov: float = 75.0
var _where_now: String = ""


func _run_shots() -> void:
	ExactCuts.enabled = true
	ExactCuts.tuning().wait_ticks_max = 100000
	ExactCuts.tuning().dent_late_s = 1000.0          # a software renderer is slow: the dent still counts
	_stills_every = arg("every", "0").to_int()
	_clip_hour = arg("light", "12").to_float()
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
				await _club_leg()
			4:
				await _fork_body()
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


# ------------------------------------------------------------------------------------------ the parts of a segment
func _open_segment(number: int, text: String, id: StringName, variant: int, slot: int, distance: float) -> CombatActor:
	var foe: CombatActor = await _stage(number, text, id, variant, slot, _clip_hour, distance)
	_p.set_lantern_lit(true)
	_p.camera.fov = _usual_fov
	_step(2)
	return foe


func _point(foe: CombatActor, where: String) -> Vector3:
	match where:
		"head":
			return _bone_at(foe.skeleton, "Head") + Vector3(0.0, 0.07, 0.0)
		"neck":
			return _bone_at(foe.skeleton, "neck_01") + Vector3(0.0, 0.03, 0.0)
		"arm":
			return _bone_at(foe.skeleton, "upperarm_l").lerp(_bone_at(foe.skeleton, "lowerarm_l"), 0.5)
		"leg":
			return _bone_at(foe.skeleton, "thigh_l").lerp(_bone_at(foe.skeleton, "calf_l"), arg("legk", "0.1").to_float())
	return _bone_at(foe.skeleton, where)


func _parts(where: String) -> Array[Enums.BodyPart]:
	match where:
		"head", "neck":
			return [Enums.BodyPart.HEAD]
		"arm":
			return [Enums.BodyPart.ARM_L]
		"leg":
			return [Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]
	return [Enums.BodyPart.TORSO]


func _ready_to_strike(foe: CombatActor, layers: Dictionary[HitZone, int], where: String, distance: float) -> void:
	_where_now = where
	_open_zones(foe, layers, _parts(where))
	_aim(distance, _point(foe, where))
	_step(2)


func _log_blow(foe: CombatActor, had: int, label: String) -> void:
	print("[CAPTURE] BLOW %s hit=%s dead=%s where=%s" % [label, str(foe.hits_taken > had), str(foe.is_dead()), _where_now])
	_report(label, foe)
	print("[CAPTURE] %s stuck %d" % [label, ProjectilePool.ensure(foe).stuck_list().size()])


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
	print("[CAPTURE] %s landed after %d ticks" % [label, waited])
	await _play(after)
	_log_blow(foe, had, label)


func _slow_on(on: bool, text: String) -> void:
	_hold_every = 1 if on else 2
	_label.text = text + (", slow" if on else "")


## Nearer to the wound on a standing enemy, a still look, and back to fighting distance.
func _look_closer(foe: CombatActor, away: float, zoom: float, distance: float, fallback: String) -> void:
	var at: Vector3 = _wound_at(foe, _point(foe, fallback))
	var hidden: Array[Node] = _hide_hands()
	_climbing(foe, false)
	_fov_to = _usual_fov * zoom
	await _glide(26, Vector3(at.x + 0.06, _spawn.y, at.z + away), _point(foe, fallback), at)
	_hold_every = 12
	_look_spot = at                                  # the eyes stay on it
	await _play(42)
	_look_spot = Vector3.ZERO
	_hold_every = 2
	_fov_to = _usual_fov
	await _glide(16, Vector3(foe.global_position.x, _spawn.y, at.z + distance), at, _point(foe, fallback))
	_fov_to = 0.0
	_fov = 0.0
	_p.camera.fov = _usual_fov
	_show(hidden)
	_climbing(foe, true)


## While leaning in for a closer look the player does not step up onto the man (the eyes would rise half a metre and then
## drop off the wound); for the blows he is as solid as ever.
func _climbing(foe: CombatActor, solid: bool) -> void:
	var bodies: Array[Node] = foe.find_children("*", "PhysicsBody3D", true, false)
	bodies.append(foe)
	for node: Node in bodies:
		if solid:
			_p.remove_collision_exception_with(node as PhysicsBody3D)
		else:
			_p.add_collision_exception_with(node as PhysicsBody3D)


## The player walks to `to`, the eyes passing from one point to another on the way (never off the body between them).
func _glide(ticks: int, to: Vector3, from_look: Vector3, to_look: Vector3) -> void:
	var from: Vector3 = _p.global_position
	for i: int in range(ticks):
		var k: float = smoothstep(0.0, 1.0, float(i + 1) / float(ticks))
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
	if foe.ragdoll != null:
		for pb: PhysicalBone3D in foe.ragdoll.bones:
			_p.add_collision_exception_with(pb)
	for i: int in range(ticks):
		var at: Vector3 = _lying(foe, "spine_01")
		_look_spot = at + Vector3(0.0, 0.1, 0.0)
		var flat: Vector3 = Vector3(_p.global_position.x - at.x, 0.0, _p.global_position.z - at.z)
		if flat.length() < 1.75:
			_p.global_position += flat.normalized() * 0.014
		await _play(1)
	_look_spot = Vector3.ZERO


## Over to the body on the ground and down to the wound.
func _look_corpse(at: Vector3, away: float, zoom: float) -> void:
	var hidden: Array[Node] = _hide_hands()
	_fov_to = _usual_fov * zoom
	var from: Vector3 = Vector3(_p.global_position.x - at.x, 0.0, _p.global_position.z - at.z).normalized()
	var seen: Vector3 = _p.camera.global_position - _p.camera.global_basis.z * _p.camera.global_position.distance_to(at)
	await _glide(30, Vector3(at.x, _spawn.y, at.z) + from * away, seen, at)
	_look_spot = at
	_hold_every = 12
	await _play(48)
	_look_spot = Vector3.ZERO
	_hold_every = 2
	_fov_to = 0.0
	_fov = 0.0
	_show(hidden)


# ------------------------------------------------------------------------------------------ the segments
func _club_head() -> void:
	var name_: String = "Club - head"
	var foe: CombatActor = await _open_segment(1, name_, &"en_villager", 0, CLUB_SLOT, 1.05)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "head", 1.05)
	_record = true
	await _play(14)
	await _quick(foe, "club-head-light", 26)
	await _look_closer(foe, 0.7, 0.36, 1.05, "head")
	await _play(16)
	_ready_to_strike(foe, layers, "head", 1.05)
	foe.health = 1.0
	_slow_on(true, name_ + ", killing blow")
	await _strong(foe, "club-head-kill", 8)
	_slow_on(false, name_ + ", killing blow")
	await _watch_fall(foe, 80)
	await _look_corpse(_lying(foe, "Head"), 0.7, 0.45)


func _club_body() -> void:
	var name_: String = "Club - body"
	var foe: CombatActor = await _open_segment(2, name_, &"en_penitent", 0, CLUB_SLOT, 1.05)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_02", 1.05)
	_record = true
	await _play(14)
	await _quick(foe, "club-body-light", 26)
	await _look_closer(foe, 0.8, 0.5, 1.05, "spine_02")
	await _play(16)
	_ready_to_strike(foe, layers, "spine_02", 1.05)
	foe.health = 1.0
	_label.text = name_ + ", killing blow"
	await _strong(foe, "club-body-kill", 8)
	await _watch_fall(foe, 80)
	await _look_corpse(_lying(foe, "spine_03"), 0.7, 0.5)


func _club_leg() -> void:
	var name_: String = "Club - leg"
	var foe: CombatActor = await _open_segment(3, name_, StringName(arg("leg-id", "en_villager")), arg("leg-v", "0").to_int(), CLUB_SLOT, _leg_dist())
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "leg", _leg_dist())
	for part: Enums.BodyPart in _parts("leg"):
		foe.part_damage[part] = arg("legworn", "30").to_float()
	_record = true
	await _play(14)
	await _strong(foe, "club-leg-heavy", 24)
	_slow_on(false, name_)
	await _look_closer(foe, 1.1, 0.6, _leg_dist(), "leg")
	await _play(12)
	_ready_to_strike(foe, layers, "leg", _leg_dist())
	foe.health = 1.0
	_label.text = name_ + ", killing blow"
	await _strong(foe, "club-leg-kill", 8)
	await _watch_fall(foe, 90)
	await _look_corpse(_lying(foe, "calf_l"), 0.9, 0.55)


func _leg_dist() -> float:
	return arg("leg-d", "0.9").to_float()


func _fork_body() -> void:
	var name_: String = "Pitchfork - body"
	var foe: CombatActor = await _open_segment(4, name_, &"en_watchman", 0, FORK_SLOT, 1.55)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_02", 1.55)
	_record = true
	await _play(14)
	await _quick(foe, "fork-light", 30)
	await _look_closer(foe, 0.75, 0.45, 1.55, "spine_02")
	await _play(16)
	_ready_to_strike(foe, layers, "spine_02", 1.55)
	foe.health = 1.0
	_label.text = name_ + ", killing blow"
	await _strong(foe, "fork-kill", 8)
	await _watch_fall(foe, 80)
	await _look_corpse(_lying(foe, "spine_03"), 0.65, 0.45)


func _knife_two() -> void:
	var name_: String = "Knife - head and neck"
	var foe: CombatActor = await _open_segment(5, name_, &"en_villager", 0, KNIFE_SLOT, 0.85)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, arg("knife-at", "neck"), 0.85)
	var exact: ExactBody = ExactBody.of(foe)
	_record = true
	await _play(12)
	for i: int in range(3):
		await _quick(foe, "knife-neck-%d" % i, 14)
		if exact.last_wound != null and exact.last_wound.kind == ExactWound.Kind.GASH:
			break
	await _play(10)
	await _look_closer(foe, 0.65, 0.42, 0.85, arg("knife-at", "neck"))
	await _play(20)
	name_ = "Knife - stab to the chest"
	# from a step further back: the heavy knife's lunge from 0.85 m carries the eyes up into his head
	var stab_from: float = arg("stab-d", "1.3").to_float()
	_aim(stab_from, _point(foe, "spine_03"))
	await _play(10)
	_ready_to_strike(foe, layers, "spine_03", stab_from)
	foe.health = 1.0
	_label.text = name_
	await _strong(foe, "knife-chest-kill", 8)
	await _watch_fall(foe, 76)
	await _look_corpse(_lying(foe, "spine_03"), 0.65, 0.45)


func _sword_thrust() -> void:
	var name_: String = "Arming sword - thrust to the body"
	var foe: CombatActor = await _open_segment(7, name_, &"en_brigand", 1, SWORD_SLOT, 1.15)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_02", 1.15)
	await _thrust(foe, layers, "sword-thrust", false)
	await _look_closer(foe, 0.75, 0.45, 1.15, "spine_02")
	await _play(16)
	_ready_to_strike(foe, layers, "spine_02", 1.15)
	foe.health = 1.0
	_label.text = name_ + ", killing"
	await _thrust(foe, layers, "sword-thrust-kill", true)
	await _watch_fall(foe, 80)
	await _look_corpse(_lying(foe, "spine_02"), 0.7, 0.5)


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
			_record = true
			_open_zones(foe, layers, _parts(_where_now))
		if foe.hits_taken > had:
			break
	_record = true
	await _play(8 if recording else 30)
	_log_blow(foe, had, label)


func _sword_arm() -> void:
	var name_: String = "Arming sword - cut to the arm"
	var foe: CombatActor = await _open_segment(8, name_, &"en_brigand", 0, SWORD_SLOT, 1.15)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "arm", 1.15)
	_record = true
	await _play(14)
	await _quick(foe, "sword-arm-light", 24)
	await _look_closer(foe, 0.8, 0.5, 1.15, "arm")
	await _play(16)
	_ready_to_strike(foe, layers, "arm", 1.15)
	foe.health = 1.0
	_slow_on(true, name_ + ", killing blow")
	var exact: ExactBody = ExactBody.of(foe)
	await _strong(foe, "sword-arm-kill", 10)
	_slow_on(false, name_ + ", killing blow")
	await _watch_fall(foe, 90)
	var part: Node3D = exact.last_piece
	if part != null and is_instance_valid(part):
		var piece: Vector3 = part.global_position
		await _look_corpse(piece.lerp(_lying(foe, "upperarm_l"), 0.5), 0.9, 0.6)
	else:
		print("[CAPTURE] FAIL no piece")


func _axe() -> void:
	var name_: String = "Hand axe - body"
	var foe: CombatActor = await _open_segment(9, name_, &"en_watchman", 1, AXE_SLOT, 1.1)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_03", 1.1)
	_record = true
	await _play(14)
	await _quick(foe, "axe-body", 26)
	await _look_closer(foe, 0.75, 0.48, 1.1, "spine_03")
	await _play(16)
	name_ = "Hand axe - neck"
	_ready_to_strike(foe, layers, "neck", 1.1)
	foe.health = 1.0
	_label.text = name_ + ", killing blow"
	var exact: ExactBody = ExactBody.of(foe)
	await _strong(foe, "axe-neck-kill", 8)
	await _watch_fall(foe, 85)
	var part: Node3D = exact.last_piece
	var at: Vector3 = _lying(foe, "neck_01")
	if part != null and is_instance_valid(part) and part.global_position.distance_to(at) < 1.2:
		at = at.lerp(part.global_position, 0.5)
	await _look_corpse(at, 0.85, 0.55)


## One arrow or thrown knife with the body before the player: true once it has struck.
func _loose(foe: CombatActor, label: String, draw_ticks: int) -> void:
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
	for i: int in range(60):
		await _cmd(aim if foe.hits_taken == had else none, none)
		if foe.hits_taken > had and i > 8:
			break
	_log_blow(foe, had, label)


func _ranged_segment(number: int, name_: String, id: StringName, variant: int, slot: int, away: float) -> void:
	var foe: CombatActor = await _open_segment(number, name_, id, variant, slot, away)
	var layers: Dictionary[HitZone, int] = {}
	_ready_to_strike(foe, layers, "spine_03", away)
	await _play(20)
	_record = true
	await _loose(foe, name_, 26)
	await _look_closer(foe, 0.9, 0.45, away, "spine_03")
	for i: int in range(50):
		_record = false
		_step(1)
		await get_tree().physics_frame
	_record = true
	_ready_to_strike(foe, layers, arg("second-%d" % number, "spine_02"), away)
	foe.health = 1.0
	_label.text = name_ + ", killing"
	await _loose(foe, name_ + " kill", 24)
	await _watch_fall(foe, 80)
	await _look_corpse(_lying(foe, "spine_02"), 0.7, 0.45)


func _thrown() -> void:
	await _ranged_segment(6, "Throwing knife - body", &"en_villager", 4, THROWN_SLOT, 2.3)


func _bow() -> void:
	await _ranged_segment(10, "Bow - body", &"en_penitent", 1, BOW_SLOT, 3.4)
