extends TestCase
## M2-R: the moves reach what game-design.md 8.5 says. For every melee weapon, at the active frames of every light and heavy
## move the farthest the tip gets from the camera (PlayerCombat.strike_reach) is the table reach within 10 cm.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const TOLERANCE_M: float = 0.10

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func test_every_move_reaches_its_weapons_table_reach() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	for i: int in range(3):
		await _tree.physics_frame
	for slot: int in range(5):
		_p.combat.equip_slot(slot)
		await _tree.physics_frame
		await _tree.physics_frame
		var w: WeaponDef = _p.combat.weapon
		assert_eq(w.move_ids.size(), 4, "%s has four moves" % w.id)
		for m: int in range(w.move_ids.size()):
			var r: float = _p.combat.strike_reach(m)
			print("[REACH] %s %s %.3f (table %.2f)" % [w.id, w.move_ids[m], r, w.reach])
			assert_almost(r, w.reach, TOLERANCE_M, "%s reaches %.2f m, table %.2f" % [w.move_ids[m], r, w.reach])


## The arms cannot stretch further than they reach: with the IK fitting the hands, the blade's tip still gets near the table reach.
func test_the_tip_really_gets_there_with_the_arms_on() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, 0.0)
	for i: int in range(3):
		await _tree.physics_frame
	for slot: int in range(5):
		_p.combat.equip_slot(slot)
		for i: int in range(40):
			_p.feed(PlayerCommand.new())
			_p._physics_process(1.0 / 60.0)
		var w: WeaponDef = _p.combat.weapon
		var rg: FpRig = _p.combat.rig
		var top: float = rg.sweep.centre.y + rg.sweep.box.size.y * 0.5
		var best: float = 0.0
		for sd: StringName in [FpRig.DEFAULT_HAND, FpRig.OFF_HAND]:
			var a: FpArms.ArmSide = rg.arms.sides[sd]
			var sh: Vector3 = rg.arms.transform * a.rest_upper.origin
			assert_almost(absf(sh.x - rg.feel.shoulder_mid.x), BuildCombatContent.SHOULDER_X, 0.002, "the builder knows the shoulders")
			assert_almost(sh.y, rg.feel.shoulder_mid.y, 0.002)
			assert_almost(a.upper_len + a.lower_len, BuildCombatContent.ARM_LENGTH_M, 0.002, "the builder knows the arm length")
		var held: Array[StringName] = [InputActions.ATTACK]
		_p.stamina.value = 100.0
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, held))
		for i: int in range(80):
			if i == 1:
				_p.feed(PlayerCommand.make(Vector2.ZERO))
			_p._physics_process(1.0 / 60.0)
			var tip: Vector3 = rg.anchor.global_transform * Vector3(0.0, top, 0.0)
			var d: Vector3 = tip - _p.camera.global_position
			best = maxf(best, Vector2(d.x, d.z).length())
		print("[REACH] live %s %.3f (table %.2f)" % [w.id, best, w.reach])
		assert_true(best > w.reach - 0.2 and best < w.reach + 0.15, "%s: the tip really reaches %.2f m (table %.2f)" % [w.id, best, w.reach])
