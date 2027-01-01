extends TestCase
## Hemlock on a body (studio/craft/plan.md): the first poisoned hit slows, the third puts down for 4 s, once each; nothing on what
## is not of flesh.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"

var _tree: SceneTree
var _root: Node
var _arena: CombatArena


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	Rng.configure(99, 1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)


func after_each() -> void:
	DismemberGuard.clear()
	_root.free()
	_root = null
	Game.new_game(1)


func _foe(id: StringName) -> CombatActor:
	var a: CombatActor = YardFights.spawn_one(_arena, id, Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.0, 4.0), 0)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	a.health = 1000.0
	return a


func _strike(a: CombatActor, tags: int) -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.LIGHT
	info.damage = 4.0
	info.tags = Enums.TAG_PIERCE | tags
	info.part = Enums.BodyPart.TORSO
	a.apply_hit(info, CombatRules.resolve(info, a.defender_state(), a.rules))


func test_slow_at_the_first_down_at_the_third_once() -> void:
	var a: CombatActor = await _foe(&"en_watchman")
	var down_s: float = Craft.tuning().hemlock_down_s
	_strike(a, 0)
	assert_false(a.slowed)
	_strike(a, Enums.TAG_HEMLOCK)
	assert_true(a.slowed, "the first")
	assert_ne(a.body, CombatActor.Body.KNOCKDOWN)
	_strike(a, Enums.TAG_HEMLOCK)
	assert_ne(a.body, CombatActor.Body.KNOCKDOWN)
	_strike(a, Enums.TAG_HEMLOCK)
	assert_eq(a.body, CombatActor.Body.KNOCKDOWN, "the third")
	assert_almost(a.body_left_s, down_s, 0.001)
	assert_true(a.slowed)
	a.body_left_s = 0.01
	a._physics_process(0.05)
	assert_eq(a.body, CombatActor.Body.LIVE)
	assert_true(a.slowed, "up again, still slow")
	_strike(a, Enums.TAG_HEMLOCK)
	assert_ne(a.body, CombatActor.Body.KNOCKDOWN, "once")


func test_nothing_on_what_is_not_of_flesh() -> void:
	for id: StringName in [&"en_shade", &"en_demon", &"en_straw_man", &"en_revived", &"en_elite_revived"]:
		var a: CombatActor = await _foe(id)
		assert_true(a.archetype.not_flesh, str(id))
		for i: int in range(3):
			_strike(a, Enums.TAG_HEMLOCK)
		assert_eq(a.poisoned_hits, 0, str(id))
		a.free()
	assert_false((load("res://content/actors/arch_watchman.tres") as ArchetypeDef).not_flesh)
