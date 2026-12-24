extends AiTestBase
## A blow aimed at the head that touches the head counts as HEAD (CombatFeel.head_wait_s). Real blows of the player on a Revived held still
## in a pose, the swing stepped by hand. By default a small matrix per weapon; with the environment variable SFSR_HEAD_REPORT=1 the full one
## (and SFSR_HEAD_BASELINE=1 with head_wait_s 0, the behaviour before), one line per
## blow ([HEADAIM]) and a table ([HEADSUM]): what the hit path's sweep touches, in which order, and which part counted.

const WEAPONS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4}
const POSES: Dictionary[String, StringName] = {"upright": &"Revived_Idle", "stooped_walk": &"Revived_Walk", "stooped_strike": &"Revived_Smite", "staggered": &"Revived_Hit"}
const POSE_AT_S: Dictionary[String, float] = {"upright": 0.3, "stooped_walk": 0.5, "stooped_strike": 1.0, "staggered": 0.3}
const AIMS: Dictionary[String, String] = {"head": "Head", "headbone": "", "chest": "spine_03"}
const HEALTH: float = 9999.0

var _part: int = -1
var _tick: int = 0
var _hit_tick: int = -1


func _step_one() -> void:
	player.feed(PlayerCommand.new())
	player._physics_process(DT)


func _full() -> bool:
	return OS.get_environment("SFSR_HEAD_REPORT") == "1"


## The middle of the hit zone on `bone`; bone "" = the Head bone itself (low in the skull: where the b4 playtest held the view).
func _aim_point(v: CombatActor, bone: String) -> Vector3:
	if bone == "":
		return v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(&"Head")).origin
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


## One blow. {"part": counted Enums.BodyPart or -1, "wait": ticks from the first touch of the body to the hit, "head": touched by the sweep, "order": String}.
func _blow(index: int, pose_name: String, dist: float, offset: float, bone: String) -> Dictionary:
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
	_part = -1
	_hit_tick = -1
	_tick = 0
	var order: PackedStringArray = []
	var seen: Dictionary[int, bool] = {}
	var first_touch: int = -1
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var first: bool = true
	var guard: int = 0
	while player.combat.is_busy() and guard < 300:
		var prev: Transform3D = player.combat._prev_frame
		_step_one()
		guard += 1
		if player.combat.phase == PlayerCombat.Phase.ACTIVE and not prev.is_equal_approx(player.combat._prev_frame):
			for c: WeaponSweep.Contact in player.combat.rig.sweep.cast(space, prev, player.combat._prev_frame, [player.get_rid()], Layers.HURTBOX, first):
				if c.zone != null and not seen.has(c.zone.part):
					seen[c.zone.part] = true
					order.append("%s@%d" % [Enums.BodyPart.keys()[c.zone.part], _tick])
					if first_touch < 0:
						first_touch = _tick
			first = false
			_tick += 1
	var out: Dictionary = {"part": _part, "wait": _hit_tick - first_touch if _hit_tick >= 0 else 0, "head": seen.has(Enums.BodyPart.HEAD), "order": ",".join(order)}
	v.global_position += Vector3(0.0, -50.0, 0.0)
	v.queue_free()
	await frames(2)
	return out


func _weapon(name: String) -> void:
	await make_world(91)
	player.combat.equip_slot(WEAPONS[name])
	await frames(30)
	player.set_physics_process(false)
	player.combat.rig.interpolate_bones = false
	player.hit_landed.connect(_on_hit)
	var waits: float = player.combat.feel.head_wait_s
	if OS.get_environment("SFSR_HEAD_BASELINE") == "1":     # the rule off: the first contact decides, for the "before" table
		player.combat.feel.head_wait_s = 0.0
	var full: bool = _full()
	var dists: Array[float] = [1.2]
	var offsets: Array[float] = [0.0]
	var poses: Array = ["upright", "stooped_walk"]
	if full:
		dists = [0.9, 1.2, 1.5, 1.8]
		offsets = [-0.3, 0.0, 0.3]
		poses = POSES.keys()
	var sum: Dictionary[String, Array] = {}       # key -> [blows, landed, sweep touched head, counted head, counted head of touched, longest wait]
	var wrong: Array[String] = []
	var head_blows: int = 0
	for index: int in range(4):
		for pose_name: String in poses:
			for dist: float in dists:
				for offset: float in offsets:
					for aim: String in AIMS:
						var got: Dictionary = await _blow(index, pose_name, dist, offset, AIMS[aim])
						var part: int = got["part"]
						var head: bool = got["head"]
						var line: String = "%s m%d %s d=%.1f o=%.1f %s" % [name, index, pose_name, dist, offset, aim]
						if full:
							print("[HEADAIM] %s part=%s wait=%d touched=[%s]" % [line, "-" if part < 0 else str(Enums.BodyPart.keys()[part]), got["wait"], got["order"]])
						var key: String = "%s %s %s" % [name, "heavy" if index == 3 else "light", aim]
						var row: Array = sum.get(key, [0, 0, 0, 0, 0, 0])
						row[0] += 1
						row[1] += 1 if part >= 0 else 0
						row[2] += 1 if head else 0
						row[3] += 1 if part == Enums.BodyPart.HEAD else 0
						row[4] += 1 if head and part == Enums.BodyPart.HEAD else 0
						var waited: int = got["wait"]
						var worst: int = row[5]
						row[5] = maxi(worst, waited)
						sum[key] = row
						if aim != "chest" and head and part >= 0:
							head_blows += 1
							if part != Enums.BodyPart.HEAD:
								wrong.append("%s counted %s, touched %s" % [line, Enums.BodyPart.keys()[part], got["order"]])
	player.combat.feel.head_wait_s = waits
	if full:
		for key: String in sum:
			print("[HEADSUM] %s blows=%d landed=%d touched_head=%d counted_head=%d head_of_touched=%d max_wait_ticks=%d" % ([key] + sum[key]))
		print("[HEADSUM] %s head aims that touched the head and did not count: %d of %d" % [name, wrong.size(), head_blows])
	else:
		assert_true(head_blows > 0, "%s: the head was touched" % name)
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
