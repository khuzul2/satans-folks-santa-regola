extends TestCase
## P3-V: the work of one tick of the first-person arms, counted in two-bone IK solves (a time would depend on the PC): the lantern lit, going down, out and
## coming up, beside each melee weapon. Aiming an arm is one solve, asking whether its wrist is in range is one more; a search of the elbow's swing is about
## sixty, and it is made only for an input not yet searched, and not at all for the lantern hand once it is out of sight.
## The player's own body (legs and shadow) solves its limbs with the same tool and is counted by itself.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const NAMES: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword"]
const SETTLED: int = 4          # two arms: the aim and the wrist check
const OUT: int = 3              # the lantern hand is not searched
const MOVING: int = 2 + 2 + 57  # one arm may search while the lantern travels: best_swivel is 41 coarse and 15 fine steps after the first
const OWN_BODY: int = 4         # the arms of its shadow and its feet, one solve each, no search

var _root: Node
var _tree: SceneTree
var _p: Player


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(slot: int, own_body: bool = false) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	_p.combat.rig.interpolate_bones = false
	if not own_body:
		_p.own_body.process_mode = Node.PROCESS_MODE_DISABLED
	for i: int in range(50):
		await _tree.physics_frame


## The most and the total of the solves of one tick over `ticks` ticks.
func _solves(ticks: int) -> Vector2i:
	var most: int = 0
	var total: int = 0
	var last: int = TwoBoneIk.solves
	for i: int in range(ticks):
		await _tree.physics_frame
		var n: int = TwoBoneIk.solves - last
		last = TwoBoneIk.solves
		most = maxi(most, n)
		total += n
	return Vector2i(most, total)


func test_the_solves_of_a_tick_with_the_lantern_lit_out_and_moving() -> void:
	for slot: int in range(NAMES.size()):
		await _setup(slot)
		var out_cap: int = SETTLED if _p.combat.weapon.hands >= 2 else OUT       # a two-handed weapon keeps both hands on its haft
		var lit: Vector2i = await _solves(30)
		_p.set_lantern_lit(false)
		var down: Vector2i = await _solves(30)
		var out: Vector2i = await _solves(30)
		_p.feed(PlayerCommand.make(Vector2(0.0, 1.0), [], []))
		var walking: Vector2i = await _solves(30)
		_p.feed(PlayerCommand.new())
		await _solves(30)
		_p.set_lantern_lit(true)
		var up: Vector2i = await _solves(30)
		print("[IK] %-10s most (total of 30 ticks): lit %d (%d), down %d (%d), out %d (%d), out walking %d (%d), up %d (%d)" % [NAMES[slot],
				lit.x, lit.y, down.x, down.y, out.x, out.y, walking.x, walking.y, up.x, up.y])
		assert_true(lit.x <= SETTLED, "%s, lit: %d solves in a tick" % [NAMES[slot], lit.x])
		assert_true(out.x <= out_cap, "%s, out: %d solves in a tick" % [NAMES[slot], out.x])
		assert_true(walking.x <= out_cap, "%s, out and walking: %d solves in a tick" % [NAMES[slot], walking.x])
		assert_true(down.x <= MOVING, "%s, going down: %d solves in a tick" % [NAMES[slot], down.x])
		assert_true(up.x <= MOVING, "%s, coming up: %d solves in a tick" % [NAMES[slot], up.x])
		after_each()
		await _tree.physics_frame


func test_the_own_body_searches_nothing() -> void:
	await _setup(0)
	var arms: Vector2i = await _solves(30)
	after_each()
	await _tree.physics_frame
	await _setup(0, true)
	var both: Vector2i = await _solves(30)
	assert_true(both.y > arms.y, "it is counted")
	assert_true(both.x <= SETTLED + OWN_BODY, "standing: %d solves in a tick" % both.x)
	_p.feed(PlayerCommand.make(Vector2(0.0, 1.0), [], []))
	var walking: Vector2i = await _solves(60)
	assert_true(walking.x <= SETTLED + OWN_BODY, "walking: %d solves in a tick" % walking.x)


## A place the wrist cannot be brought into range for is searched once, not every tick.
func test_an_input_out_of_reach_of_the_range_is_searched_once() -> void:
	await _setup(4)
	var arms: FpArms = _p.combat.rig.arms
	var tf: Transform3D = arms.skeleton.global_transform * arms.sides[&"l"].grip_skel
	var grip: Transform3D = Transform3D(tf.basis.orthonormalized() * Basis(Vector3.UP, PI), tf.origin)     # the fist turned half round: no elbow swing mends it
	var pole: Vector3 = _p.combat.rig.global_transform.basis * Vector3(-1.0, -1.0, 0.0)
	var before: int = TwoBoneIk.solves
	arms.wrist_pole(&"l", grip, pole)
	var first: int = TwoBoneIk.solves - before
	for i: int in range(10):
		arms.wrist_pole(&"l", grip, pole)
	assert_true(first > 1, "the first ask searches: %d solves" % first)
	assert_eq(TwoBoneIk.solves - before, first, "ten more asks search nothing")
	arms.wrist_pole(&"l", Transform3D(grip.basis, grip.origin + Vector3(0.02, 0.0, 0.0)), pole)
	assert_true(TwoBoneIk.solves - before > first, "a new place is searched")
