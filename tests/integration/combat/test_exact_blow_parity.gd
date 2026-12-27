extends ExactCase
## What the ordinary blow does that an exact one must not lose or do twice: the skull's crack, one fall for one death, and
## blood when the holes of a fork find no place.

const HEAD_M: float = 1.62       # where the head of the Revived and the brigand sits as they stand


## A killing blow with the sword at `part`, by move `index` of the chain, stepped by hand so that a cut stays on its way.
func _kill(id: StringName, part: Enums.BodyPart, height_m: float, index: int) -> CombatActor:
	await _setup(SWORD)
	var only: Array[Enums.BodyPart] = [part]
	var a: CombatActor = await _foe(id, AT_M[SWORD], only)
	a.health = 1.0
	_p.set_look(0.0, -atan2(_p.camera.global_position.y - height_m, AT_M[SWORD]))
	_step(45)
	_p.stamina.value = 100.0
	_p.combat.cue_log.clear()
	_p.request_state(PlayerFsm.Id.ATTACK)
	_p.combat._start_move(index, Vector2.ZERO)
	var guard: int = 0
	while _p.combat.is_busy() and guard < 300:
		_step(1)
		guard += 1
	return a


## Sounds the cut adds when it is applied: the blood's splash, and the bone only when the blow has not rung it.
func _cut_sounds(a: CombatActor) -> int:
	var before: int = Audio.combat.plays
	_exact(a).flush()
	return Audio.combat.plays - before


func test_a_head_taken_exactly_cracks_once() -> void:
	# [foe, move of the chain, sounds the cut adds, hit_bone among the player's own cues]
	var cases: Array[Array] = [
		[&"en_revived", 2, 1, 1],        # the light third cut ends a Revived: the blow rings it
		[&"en_revived", 3, 1, 1],        # a heavy blow rings bone as it lands: not again from the stump
		[&"en_brigand", 3, 1, 1],
		[&"en_brigand", 2, 2, 0],        # a light blow that rings none: the stump does
	]
	for c: Array in cases:
		var id: StringName = c[0]
		var index: int = c[1]
		var a: CombatActor = await _kill(id, Enums.BodyPart.HEAD, HEAD_M, index)
		assert_true(a.is_dead() and a.is_beheaded(), "%s move %d takes the head" % [id, index])
		assert_eq(_p.combat.cue_log.count(&"hit_bone"), c[3], "%s move %d: %s" % [id, index, str(_p.combat.cue_log)])
		assert_eq(_cut_sounds(a), c[2], "%s move %d: sounds of the cut" % [id, index])


## The switch off: the head stays on outside Ire, and the light cut that ends a Revived rings its skull once too.
func test_with_the_switch_off_the_skull_that_ends_a_revived_rings_once() -> void:
	ExactCuts.enabled = false
	var a: CombatActor = await _kill(&"en_revived", Enums.BodyPart.HEAD, HEAD_M, 2)
	assert_true(a.is_dead() and a.ended_by_head_blow and not a.is_beheaded(), "ended, whole")
	assert_null(_exact(a), "nothing exact")
	assert_eq(_p.combat.cue_log.count(&"hit_bone"), 1, str(_p.combat.cue_log))


func test_a_leg_taken_by_the_killing_blow_does_not_knock_down_first() -> void:
	await _setup(SWORD)
	var only: Array[Enums.BodyPart] = [Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R]
	var a: CombatActor = await _foe(&"en_brigand", AT_M[SWORD], only)
	a.health = 1.0
	var reacted: Array[StringName] = []
	a.reacted.connect(func(what: StringName) -> void: reacted.append(what))
	_p.set_look(0.0, -atan2(_p.camera.global_position.y - 0.55, AT_M[SWORD]))
	_step(45)
	_p.stamina.value = 100.0
	_p.request_state(PlayerFsm.Id.ATTACK)
	_p.combat._start_move(3, Vector2.ZERO)
	var guard: int = 0
	while _p.combat.is_busy() and guard < 300:
		_step(1)
		guard += 1
	assert_true(a.is_dead(), "killed")
	assert_eq(a.legs_lost, 1, "the leg is off")
	assert_false(reacted.has(&"knockdown"), "one fall, the death's: %s" % str(reacted))
	assert_true(reacted.has(&"sever"), str(reacted))


func test_a_fork_that_finds_no_place_leaves_the_usual_blood() -> void:
	await _setup(FORK)
	var none: Array[Enums.BodyPart] = []
	var a: CombatActor = await _foe(&"en_brigand", AT_M[FORK], none)
	_p.stamina.value = 100.0
	var attack: Array[StringName] = [InputActions.ATTACK]
	_step(1, attack, attack)
	_step(45)
	var body: ExactBody = _exact(a)
	assert_true(body != null and body._fork_blows.size() == 1, "a fork's blow waits for the drawn fork")
	if body == null or body._fork_blows.is_empty():
		return
	var posed: PackedVector3Array = body._fork_blows[0].posed
	for i: int in range(posed.size()):
		posed[i] += Vector3(100.0, 0.0, 0.0)                  # nothing where the tines go
	body._fork_blows[0].posed = posed
	var mesh: MeshInstance3D = a.skeleton.get_child(0) as MeshInstance3D
	var fx: BloodFx = BloodFx.instance()
	var before: float = fx.stain_amount(mesh)
	body.flush()
	assert_eq(body.wounds.count(), 0, "no wound")
	assert_true(fx.stain_amount(mesh) > before, "the round stain instead")
