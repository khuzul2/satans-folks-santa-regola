extends AiTestBase
## A blow aimed at a head that touches the head counts as HEAD (CombatFeel.head_aim_on); one aimed at the chest counts as before. Blows of the
## player on a Revived held still in a pose, the swing stepped by hand. Every blow of the matrix is made three times in the same world:
## "geo" with no blow landing (what the hit path touches, when, and how far the tip travels in between), "off" with head_aim_on false (the
## first contact decides, as before) and "on" with the rule. By default a small matrix; with SFSR_HEAD_REPORT=1 the full one, with a line
## per blow ([HEADAIM]) and the table ([HEADSUM]).

const WEAPONS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4}
const POSES: Dictionary[String, StringName] = {"upright": &"Revived_Idle", "stooped": &"Revived_Walk_Rec"}
const POSE_AT_S: Dictionary[String, float] = {"upright": 0.3, "stooped": 0.5}
const AIMS: Dictionary[String, String] = {"head": "Head", "chest": "spine_03"}
const MOVES: Array[int] = [0, 3]                       # the first light move, the heavy
const HEALTH: float = 9999.0

enum Pass { GEO, OFF, ON }

var _part: int = -1
var _tick: int = 0
var _hit_tick: int = -1


func _step_one() -> void:
	player.feed(PlayerCommand.new())
	player._physics_process(DT)


## The middle of the hit zone on `bone`.
func _aim_point(v: CombatActor, bone: String) -> Vector3:
	for z: HitZone in v.zones:
		if (z.get_parent() as ZoneMount).bone_name == bone:
			return (z.get_child(0) as CollisionShape3D).global_position
	return v.chest()


func _posed(pose_name: String) -> CombatActor:
	var v: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -3.0), false)
	v.set_physics_process(false)
	v.health = HEALTH
	await frames(3)
	v.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	v.animator.play(POSES[pose_name], 1.0, true)
	for i: int in range(roundi(POSE_AT_S[pose_name] / DT)):
		v.animator.tick(DT)
		v.animator.tree.advance(DT)
	await frames(3)
	return v


func _on_hit(info: HitInfo, _result: HitResult, _point: Vector3) -> void:
	if _part < 0:
		_part = info.part
		_hit_tick = _tick


## The far end of the drawn weapon, world space.
func _tip() -> Vector3:
	var sweep: WeaponSweep = player.combat.rig.sweep
	return player.combat.rig.weapon_frame() * Vector3(0.0, sweep.centre.y + sweep.box.size.y * 0.5, 0.0)


## One blow: "part" counted (-1 = none), "wait" ticks from the body's first touch to the hit, "gap" ticks from it to the head's touch
## (-1 = the head is never touched), "travel_cm" of the drawn tip over that gap, "speed_cm" the tip's fastest tick, "order".
func _blow(index: int, pose_name: String, dist: float, offset: float, bone: String, kind: Pass) -> Dictionary:
	var v: CombatActor = await _posed(pose_name)
	var at: Vector3 = v.global_position
	var target: Vector3 = _aim_point(v, bone)
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	player.velocity = Vector3.ZERO
	for k: int in range(2):
		var to: Vector3 = target - player.camera.global_position
		player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	player.combat.cancel()
	for i: int in range(45):
		_step_one()
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	player.velocity = Vector3.ZERO
	player.stamina.value = player.tuning.stamina_max
	player.stamina.winded_left = 0.0
	player.request_state(PlayerFsm.Id.ATTACK)
	player.combat._start_move(index, Vector2.ZERO)
	if kind == Pass.GEO:
		player.combat._single_hits = 99
		player.combat._fodder_hits = 99
	_part = -1
	_hit_tick = -1
	_tick = 0
	var order: PackedStringArray = []
	var seen: Dictionary[int, bool] = {}
	var first_touch: int = -1
	var head_touch: int = -1
	var travel: float = 0.0
	var speed: float = 0.0
	var tip_last: Vector3 = _tip()
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var first: bool = true
	var guard: int = 0
	while player.combat.is_busy() and guard < 300:
		var prev: Transform3D = player.combat._prev_frame
		_step_one()
		guard += 1
		var tip: Vector3 = _tip()
		var moved: float = tip.distance_to(tip_last)
		tip_last = tip
		if player.combat.phase == PlayerCombat.Phase.ACTIVE and not prev.is_equal_approx(player.combat._prev_frame):
			speed = maxf(speed, moved)
			if first_touch >= 0 and head_touch < 0:
				travel += moved
			for c: WeaponSweep.Contact in player.combat.rig.sweep.cast(space, prev, player.combat._prev_frame, [player.get_rid()], Layers.HURTBOX, first):
				if c.zone != null and not seen.has(c.zone.part):
					seen[c.zone.part] = true
					order.append("%s@%d" % [Enums.BodyPart.keys()[c.zone.part], _tick])
					if first_touch < 0:
						first_touch = _tick
						if kind == Pass.GEO:
							player.combat.hits_this_move = 1     # the lunge stops at the body, as it does when a blow lands
					if c.zone.part == Enums.BodyPart.HEAD:
						head_touch = _tick
			first = false
			_tick += 1
	var out: Dictionary = {"part": _part, "wait": _hit_tick - first_touch if _hit_tick >= 0 else 0, "gap": head_touch - first_touch if head_touch >= 0 else -1,
			"travel_cm": travel * 100.0 if head_touch >= 0 else 0.0, "speed_cm": speed * 100.0, "order": ",".join(order)}
	v.global_position += Vector3(0.0, -50.0, 0.0)
	v.queue_free()
	await frames(2)
	return out


func _weapon(name: String) -> void:
	var full: bool = OS.get_environment("SFSR_HEAD_REPORT") == "1"
	var dists: Array[float] = [0.9, 1.2]
	var offsets: Array[float] = [0.0]
	var poses: Array[String] = ["upright"]
	if full:
		dists = [0.9, 1.2, 1.5, 1.7, 1.9, 2.1]
		offsets = [0.0, 0.3]
		poses = ["upright", "stooped"]
	var runs: Array[Array] = []               # by pass: the blows in the same order, each in a world of the same seed
	for kind: Pass in [Pass.GEO, Pass.OFF, Pass.ON]:
		await make_world(91)
		player.combat.equip_slot(WEAPONS[name])
		await frames(30)
		player.set_physics_process(false)
		player.combat.rig.interpolate_bones = false
		player.hit_landed.connect(_on_hit)
		player.combat.feel.head_aim_on = kind != Pass.OFF
		var run: Array = []
		for index: int in MOVES:
			for pose_name: String in poses:
				for dist: float in dists:
					for offset: float in offsets:
						for aim: String in AIMS:
							var got: Dictionary = await _blow(index, pose_name, dist, offset, AIMS[aim], kind)
							got["move"] = "heavy" if index == 3 else "light"
							got["aim"] = aim
							got["what"] = "%s %s d=%.1f o=%.1f %s" % [got["move"], pose_name, dist, offset, aim]
							run.append(got)
		player.combat.feel.head_aim_on = true
		runs.append(run)
	var sum: Dictionary[String, Dictionary] = {}
	var wrong: Array[String] = []
	var head_blows: int = 0
	for i: int in range(runs[0].size()):
		var geo: Dictionary = runs[0][i]
		var off: Dictionary = runs[1][i]
		var on: Dictionary = runs[2][i]
		var aim: String = geo["aim"]
		var gap: int = geo["gap"]
		var part_off: int = off["part"]
		var part_on: int = on["part"]
		var waited: int = on["wait"]
		var line: String = "%s %s" % [name, geo["what"]]
		if full:
			print("[HEADAIM] %s before=%s after=%s waited=%d gap=%d travel_cm=%.0f touched=[%s]" % [line,
					"-" if part_off < 0 else str(Enums.BodyPart.keys()[part_off]), "-" if part_on < 0 else str(Enums.BodyPart.keys()[part_on]),
					waited, gap, geo["travel_cm"], geo["order"]])
		var key: String = "%s %s %s" % [name, geo["move"], aim]
		if not sum.has(key):
			sum[key] = {"blows": 0, "landed": 0, "touch": 0, "before": 0, "after": 0, "never": 0, "gaps": [], "travel": [], "speed": 0.0, "changed": 0}
		var row: Dictionary = sum[key]
		var landed: bool = part_on >= 0
		row["blows"] += 1
		row["landed"] += 1 if landed else 0
		row["changed"] += 1 if part_on != part_off else 0
		var fastest: float = row["speed"]
		var tick_cm: float = geo["speed_cm"]
		row["speed"] = maxf(fastest, tick_cm)
		if landed and gap >= 0:
			row["touch"] += 1
			row["before"] += 1 if part_off == Enums.BodyPart.HEAD else 0
			row["after"] += 1 if part_on == Enums.BodyPart.HEAD else 0
			var gaps: Array = row["gaps"]
			gaps.append(gap)
			var travels: Array = row["travel"]
			var cm: float = geo["travel_cm"]
			travels.append(roundi(cm))
		elif landed:
			row["never"] += 1
		# at the first touch, or (P3-83) with a head blow that waited, when the path gets to the head
		if landed and waited != 0 and not (part_on == Enums.BodyPart.HEAD and waited > 0 and waited <= gap):
			wrong.append("%s: hit %d ticks after the first touch, the head %d" % [line, waited, gap])
		if aim == "head" and landed and gap >= 0:
			head_blows += 1
			if part_on != Enums.BodyPart.HEAD:
				wrong.append("%s counted %s, touched %s" % [line, Enums.BodyPart.keys()[part_on], geo["order"]])
		if aim == "chest" and part_on != part_off:
			wrong.append("%s: a chest aim changed, %d -> %d" % [line, part_off, part_on])
	if full:
		for key: String in sum:
			var row: Dictionary = sum[key]
			print("[HEADSUM] %s blows=%d landed=%d touched_head=%d counted_head_before=%d after=%d never_touched=%d parts_changed=%d tip_cm_per_tick=%.0f gaps=%s travel_cm=%s" % [
					key, row["blows"], row["landed"], row["touch"], row["before"], row["after"], row["never"], row["changed"], row["speed"], str(row["gaps"]), str(row["travel"])])
	assert_true(head_blows > 0, "%s: a head aim touched the head" % name)
	assert_true(wrong.is_empty(), "%s: %s" % [name, str(wrong.slice(0, 8))])


func test_head_aim_knife() -> void:
	await _weapon("knife")


func test_head_aim_pitchfork() -> void:
	await _weapon("pitchfork")


func test_head_aim_club() -> void:
	await _weapon("club")


func test_head_aim_handaxe() -> void:
	await _weapon("handaxe")


func test_head_aim_sword() -> void:
	await _weapon("sword")
