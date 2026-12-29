extends ExactCase
## A heavy blow held at the top of its charge (P3-98) while the player turns away and back onto another line: the blade was
## at rest and trembling when let go, and nothing of where it was before may turn the cut. The wound lies where the drawn
## blade then passes, and runs the way it runs after a charge that was not held.

const AHEAD_M: float = 1.0
const HELD_TICKS: int = 90          # 1.5 s
const FULL_TICKS: int = 34
const TURN_TICKS: int = 60
const PITCH: float = 0.03           # level: at -0.12 the sword's sweep passes some 0.15 m under where these taller bodies are wounded;
                                    # at 0.0 it grazes a face turned to the player where cheek or nose is a hair's breadth

var _mid: Vector3 = Vector3.ZERO    # the wound's middle and way, world
var _way: Vector3 = Vector3.ZERO
var _off_blade: float = INF         # from the wound's middle to the nearest the drawn blade came in the swing


## One heavy blow on a brigand standing to the player's left, held for `hold` ticks; `turn`: the player starts facing
## away from him and turns onto him while holding.
func _blow(hold: int, turn: bool) -> void:
	await _setup(SWORD)
	var a: CombatActor = YardFights.spawn_one(_arena, &"en_brigand", _p.global_position + Vector3(-AHEAD_M, 0.0, 0.0), _p.global_position, 0)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	a.health = 1000.0
	var from: float = 0.0 if turn else PI * 0.5
	_p.set_look(from, PITCH)
	_step(40)
	_p.stamina.value = 100.0
	var attack: Array[StringName] = [InputActions.ATTACK]
	_step(1, attack, attack)
	for i: int in range(hold):
		_p.set_look(lerpf(from, PI * 0.5, minf(float(i + 1) / float(TURN_TICKS), 1.0)), PITCH)
		_step(1, attack)
		await _tree.physics_frame
	assert_eq(a.hits_taken, 0, "nothing lands while it is held")
	assert_eq(_p.combat.phase, PlayerCombat.Phase.CHARGE)
	var blades: Array[PackedVector3Array] = []
	for i: int in range(30):
		_step(1)
		if _p.combat.phase == PlayerCombat.Phase.ACTIVE and not _p.combat._seen.is_empty():
			var xf: Transform3D = _p.camera.global_transform
			blades.append(PackedVector3Array([xf * _p.combat._seen[-1][0], xf * _p.combat._seen[-1][1]]))
		await _tree.physics_frame
	assert_eq(a.hits_taken, 1, "the blow lands once")
	var e: ExactBody = _exact(a)
	assert_not_null(e)
	e.flush()
	assert_not_null(e.last_wound, "a wound")
	assert_false(e.last_posed.is_empty())
	_mid = a.skeleton.global_transform * e.last_posed[floori(e.last_posed.size() / 2.0)]
	var rest: PackedVector3Array = e.last_wound.points          # (rest space: the same body, the same pose)
	_way = (rest[-1] - rest[0]).normalized()
	_off_blade = INF
	for line: PackedVector3Array in blades:
		_off_blade = minf(_off_blade, Geometry3D.get_closest_point_to_segment(_mid, line[0], line[1]).distance_to(_mid))


func test_a_long_held_blow_cuts_where_and_how_the_blade_passes() -> void:
	await _blow(FULL_TICKS, false)
	var mid: Vector3 = _mid
	var way: Vector3 = _way
	var off: float = _off_blade
	await _blow(HELD_TICKS, true)
	print("[HELD] wound to blade: %.3f m plain, %.3f m held; middles %.3f m apart; ways %.2f" % [off, _off_blade,
			mid.distance_to(_mid), way.dot(_way)])
	assert_true(_off_blade < 0.12, "the wound is %.3f m from where the drawn blade passes" % _off_blade)
	assert_true(mid.distance_to(_mid) < 0.08, "%.3f m from the wound of an unheld blow" % mid.distance_to(_mid))
	assert_true(way.dot(_way) > 0.85, "it runs as that one does (%.2f)" % absf(way.dot(_way)))
