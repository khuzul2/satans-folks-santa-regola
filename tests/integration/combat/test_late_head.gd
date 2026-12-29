extends AiTestBase
## P3-83: a head blow that first meets another part of the body waits until the hit path gets to the head. Exactly one blow, on the head, on
## every way out of the wait.

const ARRIVES: int = 0
const CANCELLED: int = 1
const WALKS_AWAY: int = 2
const ANOTHER_BODY: int = 3
const FREED: int = 4
const WALL: int = 5
const DIST: float = 1.2
const OFFSET: float = 0.3

var _hits: Array[Enums.BodyPart] = []
var _hit_tick: int = -1
var _tick: int = 0
var _struck: Array[CombatActor] = []      # the aimed body, then the other one


func _on_hit(info: HitInfo, _result: HitResult, _point: Vector3) -> void:
	_hits.append(info.part)
	_hit_tick = _tick


func _feed() -> void:
	player.feed(PlayerCommand.new())
	player._physics_process(DT)


func _posed(where: Vector3) -> CombatActor:
	var v: CombatActor = spawn(&"en_revived", where, false)
	v.set_physics_process(false)
	v.health = 9999.0
	var feet: FeetOnGround = FeetOnGround.of(v)
	if feet != null:
		feet.free()                    # only who is calm sets a hanging foot down, 4 cm lower: here it stands as in a fight
	await frames(3)
	v.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	v.animator.play(&"Revived_Idle", 1.0, true)
	for i: int in range(18):
		v.animator.tick(DT)
		v.animator.tree.advance(DT)
	await frames(3)
	return v


## A wall put where the weapon is, across the view.
func _wall(where: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.1)
	shape.shape = box
	body.add_child(shape)
	player.get_parent().add_child(body)
	body.global_position = where


## A light club blow aimed at the head, with `event` happening on the first tick of the wait. Out: the tick the wait began (-1: none).
func _swing(event: int, limit: float) -> int:
	await make_world(91)
	player.combat.equip_slot(2)
	await frames(30)
	player.set_physics_process(false)
	player.combat.rig.interpolate_bones = false
	player.combat.feel = player.combat.feel.duplicate() as CombatFeel
	player.combat.feel.head_wait_depth_m = limit
	player.hit_landed.connect(_on_hit)
	var v: CombatActor = await _posed(Vector3(0.0, 0.05, -3.0))
	var other: CombatActor = await _posed(Vector3(6.0, 0.05, -3.0))
	var target: Vector3 = v.chest()
	for z: HitZone in v.zones:
		if (z.get_parent() as ZoneMount).bone_name == "Head":
			target = (z.get_child(0) as CollisionShape3D).global_position
	var at: Vector3 = v.global_position
	_struck = [v, other]
	player.global_position = Vector3(at.x + OFFSET, 0.05, at.z + DIST)
	for k: int in range(2):
		var to: Vector3 = target - player.camera.global_position
		player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	for i: int in range(45):
		_feed()
	player.global_position = Vector3(at.x + OFFSET, 0.05, at.z + DIST)
	player.velocity = Vector3.ZERO
	player.stamina.value = player.tuning.stamina_max
	player.request_state(PlayerFsm.Id.ATTACK)
	player.combat._start_move(0, Vector2.ZERO)
	_hits.clear()
	_hit_tick = -1
	_tick = 0
	var began: int = -1
	while player.combat.is_busy() and _tick < 300:
		_feed()
		if began < 0 and player.combat.late_head.waiting():
			began = _tick
			assert_eq(_hits.size(), 0, "nothing is dealt while the blow waits")
			match event:
				CANCELLED:
					player.combat.cancel()
				WALKS_AWAY:
					v.global_position += Vector3(0.0, 0.0, -4.0)
				ANOTHER_BODY:
					other.global_position = v.global_position
				FREED:
					v.free()
				WALL:
					_wall(player.camera.global_position + Vector3(0.0, -0.3, -0.6))
			await frames(2)
		_tick += 1
	assert_true(not player.combat.late_head.waiting(), "nothing is left waiting after the swing")
	return began


func test_the_blow_waits_for_the_weapon_and_is_dealt_once() -> void:
	var began: int = await _swing(ARRIVES, 0.1)
	assert_true(began >= 0, "the blow waited")
	assert_eq(_hits, [Enums.BodyPart.HEAD] as Array[Enums.BodyPart], "one blow, on the head")
	assert_true(_hit_tick > began, "dealt after the first touch")


func test_with_no_depth_allowed_it_is_dealt_at_the_first_touch() -> void:
	var began: int = await _swing(ARRIVES, 0.0)
	assert_eq(began, -1, "nothing waited")
	assert_eq(_hits, [Enums.BodyPart.HEAD] as Array[Enums.BodyPart], "one blow, on the head")


func test_a_cancelled_swing_still_deals_the_waiting_blow() -> void:
	var began: int = await _swing(CANCELLED, 0.1)
	assert_true(began >= 0, "the blow waited")
	assert_eq(_hits, [Enums.BodyPart.HEAD] as Array[Enums.BodyPart], "one blow, on the head")
	assert_eq(_hit_tick, began, "dealt at the cancel")


func test_a_body_that_leaves_is_still_struck_on_the_head() -> void:
	assert_true(await _swing(WALKS_AWAY, 0.1) >= 0, "the blow waited")
	assert_eq(_hits, [Enums.BodyPart.HEAD] as Array[Enums.BodyPart], "one blow, on the head")


func test_another_body_in_the_way_does_not_take_the_blow() -> void:
	assert_true(await _swing(ANOTHER_BODY, 0.1) >= 0, "the blow waited")
	assert_true(not _hits.is_empty() and _hits[0] == Enums.BodyPart.HEAD, "the waiting blow comes first, on the head")
	assert_true(_struck[0].health < 9999.0, "the aimed body took it")
	assert_almost(9999.0 - _struck[0].health, 26.0, 0.1, "once")
	# the Revived are fodder: a swing may take a second one, as before
	assert_true(_hits.size() <= 2, "no body is struck twice")


func test_a_body_gone_while_the_blow_waits_is_dropped() -> void:
	assert_true(await _swing(FREED, 0.1) >= 0, "the blow waited")
	assert_eq(_hits.size(), 0, "no blow on what is not there")


func test_a_wall_met_while_the_blow_waits_does_not_take_it() -> void:
	assert_true(await _swing(WALL, 0.1) >= 0, "the blow waited")
	assert_eq(player.combat.solid_hits, 1, "the swing met the wall")
	assert_eq(_hits, [Enums.BodyPart.HEAD] as Array[Enums.BodyPart], "one blow, on the head")
