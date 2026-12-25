extends AiTestBase
## P3-74: a swing aimed at a head that the written path would pass under is turned up to it (HeadReach). Each case is swung twice on a
## Revived held still, without the turn and with it: with it the blow counts on the head, the drawn weapon comes no nearer the eye, moves
## no faster and keeps the wrist in range, and the turn is gone again after the swing. A chest aim takes no turn at all.

const WEAPONS: Dictionary[String, int] = {"knife": 0, "club": 2}
const POSES: Dictionary[String, StringName] = {"upright": &"Revived_Idle", "stooped": &"Revived_Walk_Rec"}
const POSE_AT_S: Dictionary[String, float] = {"upright": 0.3, "stooped": 0.5}
const NEAR_MARGIN_M: float = 0.03
const SPEED_SHARE: float = 1.25          # the fastest tick of the drawn tip against the swing as written ...
const SPEED_MARGIN_M: float = 0.03       # ... plus this
## weapon, move, pose, distance, offset to the side
const CASES: Array[Array] = [
	["knife", 3, "upright", 1.2, 0.0],
	["knife", 3, "upright", 1.5, 0.0],
	["knife", 3, "stooped", 1.5, 0.3],
	["club", 0, "upright", 1.2, 0.3],
	["club", 3, "stooped", 1.6, 0.3],
]

var _part: int = -1


## What one swing did: the part counted, the largest turn, the nearest the drawn weapon came to the eye, the fastest tick of its tip,
## the worst excess of the weapon wrist and the turn left when it ended.
class Run:
	var part: int = -1
	var turn: Vector3 = Vector3.ZERO
	var near: float = 1.0e9
	var speed: float = 0.0
	var wrist: float = 0.0
	var left: Vector3 = Vector3.ZERO


func _on_hit(info: HitInfo, _result: HitResult, _point: Vector3) -> void:
	if _part < 0:
		_part = info.part


func _feed() -> void:
	player.feed(PlayerCommand.new())
	player._physics_process(DT)


## A world whose player takes turns or does not.
func _world(turns_on: bool) -> void:
	await make_world(91)
	player.hit_landed.connect(_on_hit)
	if not turns_on:
		var bare: HeadReachTuning = player.combat.head_reach.tuning.duplicate() as HeadReachTuning
		bare.turns = {}
		player.combat.head_reach.tuning = bare


func _swing(row: Array, bone: String) -> Run:
	var weapon: String = row[0]
	var index: int = row[1]
	var pose_name: String = row[2]
	var dist: float = row[3]
	var offset: float = row[4]
	player.set_physics_process(true)
	player.combat.equip_slot(WEAPONS[weapon])
	await frames(30)
	player.set_physics_process(false)
	player.combat.rig.interpolate_bones = false
	var v: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -3.0), false)
	v.set_physics_process(false)
	v.health = 9999.0
	await frames(3)
	v.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	v.animator.play(POSES[pose_name], 1.0, true)
	for i: int in range(roundi(POSE_AT_S[pose_name] / DT)):
		v.animator.tick(DT)
		v.animator.tree.advance(DT)
	await frames(3)
	var at: Vector3 = v.global_position
	var target: Vector3 = v.chest()
	for z: HitZone in v.zones:
		if (z.get_parent() as ZoneMount).bone_name == bone:
			target = (z.get_child(0) as CollisionShape3D).global_position
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	for k: int in range(2):
		var to: Vector3 = target - player.camera.global_position
		player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	for i: int in range(45):
		_feed()
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	player.velocity = Vector3.ZERO
	player.stamina.value = player.tuning.stamina_max
	player.request_state(PlayerFsm.Id.ATTACK)
	player.combat._start_move(index, Vector2.ZERO)
	var rig: FpRig = player.combat.rig
	var side: FpArms.ArmSide = rig.arms.sides[rig.main_hand()]
	var top: Vector3 = Vector3(0.0, rig.sweep.centre.y + rig.sweep.box.size.y * 0.5, 0.0)
	var out: Run = Run.new()
	_part = -1
	var last: Vector3 = rig.anchor.transform * top
	var guard: int = 0
	while player.combat.is_busy() and guard < 300:
		_feed()
		guard += 1
		var turn: Vector3 = player.combat.head_reach.turn
		if turn.length() > out.turn.length():
			out.turn = turn
		var tip: Vector3 = rig.anchor.transform * top
		out.speed = maxf(out.speed, tip.distance_to(last))
		last = tip
		out.near = minf(out.near, rig.near_eye(rig.anchor.transform, 0.0))
		var up: Vector3 = rig.arms.skeleton.global_transform.basis.inverse() * rig.arms.global_transform.basis.y
		out.wrist = maxf(out.wrist, FpWrist.excess(FpWrist.measure(side, up.normalized())))
	out.part = _part
	out.left = player.combat.head_reach.turn
	v.global_position += Vector3(0.0, -50.0, 0.0)
	v.queue_free()
	await frames(2)
	return out


func test_a_head_aim_is_reached_by_turning_the_swing() -> void:
	var runs: Array[Array] = []
	for turns_on: bool in [false, true]:
		await _world(turns_on)
		var run: Array = []
		for row: Array in CASES:
			run.append(await _swing(row, "Head"))
		runs.append(run)
	for i: int in range(CASES.size()):
		var row: Array = CASES[i]
		var bare: Run = runs[0][i]
		var got: Run = runs[1][i]
		var what: String = str(row)
		print("[HEADREACH] %s part %d -> %d turn %s near %.3f -> %.3f tip/tick %.3f -> %.3f wrist %.1f -> %.1f" % [what, bare.part, got.part,
				str(got.turn), bare.near, got.near, bare.speed, got.speed, bare.wrist, got.wrist])
		assert_true(bare.part != Enums.BodyPart.HEAD, "%s: the written path misses the head" % what)
		assert_eq(got.part, Enums.BodyPart.HEAD, "%s: the turned swing counts on the head" % what)
		assert_true(got.turn != Vector3.ZERO, "%s: the swing was turned" % what)
		assert_eq(got.left, Vector3.ZERO, "%s: nothing of the turn is left after the swing" % what)
		assert_true(got.near >= bare.near - NEAR_MARGIN_M, "%s: the weapon came nearer the eye, %.3f against %.3f" % [what, got.near, bare.near])
		assert_true(got.speed <= bare.speed * SPEED_SHARE + SPEED_MARGIN_M, "%s: a tick of %.3f m against %.3f" % [what, got.speed, bare.speed])
		assert_true(got.wrist <= bare.wrist + 0.5, "%s: the wrist %.1f past its range against %.1f" % [what, got.wrist, bare.wrist])


func test_a_chest_aim_takes_no_turn() -> void:
	await _world(true)
	for row: Array in CASES:
		var got: Run = await _swing(row, "spine_03")
		assert_eq(got.turn, Vector3.ZERO, "%s: a chest aim turned the swing" % str(row))
