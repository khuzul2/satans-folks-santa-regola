class_name ExactCase
extends TestCase
## The yard, the player and a foe for the exact-cuts tests, driven by the player's own commands.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const KNIFE: int = 0
const FORK: int = 1
const CLUB: int = 2
const AXE: int = 3
const SWORD: int = 4
const BOW: int = 5
const CROSSBOW: int = 6
const THROWN: int = 7
const AT_M: Array[float] = [0.8, 1.5, 0.95, 0.95, 1.0, 4.0, 4.0, 4.0]
const NAMES: Array[String] = ["knife", "pitchfork", "club", "handaxe", "sword", "bow", "crossbow", "throwing knife"]

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _was_enabled: bool = false


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	ExactCuts.enabled = true


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	_end()
	Game.new_game(1)
	Soul.update_effects()


func _end() -> void:
	ProjectilePool.reset()
	if _root != null:
		DismemberGuard.clear()
		_root.free()
		_root = null


func _setup(slot: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_end()
	Game.new_game(1)
	Rng.configure(99, 1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.12)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	for i: int in range(3):
		await _tree.physics_frame
	_step(40)


func _step(n: int, held: Array[StringName] = [], pressed: Array[StringName] = []) -> void:
	var none: Array[StringName] = []
	for i: int in range(n):
		Clock.advance(DT)
		Soul.update_effects()
		var now: Array[StringName] = pressed if i == 0 else none
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, now))
		_p._physics_process(DT)


func _foe(id: StringName, distance: float, parts: Array[Enums.BodyPart], variant: int = 0) -> CombatActor:
	var a: CombatActor = YardFights.spawn_one(_arena, id, _p.global_position + Vector3(0.0, 0.0, -distance), _p.global_position, variant)
	await _tree.physics_frame
	await _tree.physics_frame
	a.set_physics_process(false)
	a.health = 1000.0
	if not parts.is_empty():
		for z: HitZone in a.zones:
			if not parts.has(z.part):
				z.collision_layer = 0
	await _tree.physics_frame
	return a


## One attack with the weapon in hand, by the player's own commands; true when `a` took a blow.
func _attack(slot: int, a: CombatActor) -> bool:
	var had: int = a.hits_taken
	for i: int in range(6):
		_p.stamina.value = 100.0
		_p.stamina.winded_left = 0.0
		var attack: Array[StringName] = [InputActions.ATTACK]
		if slot < BOW:
			_step(1, attack, attack)
			_step(45)
		else:
			var aim: Array[StringName] = [InputActions.BLOCK]
			var both: Array[StringName] = [InputActions.BLOCK, InputActions.ATTACK]
			_step(20, aim, aim)
			_step(1, both, attack)
			_step(80 if slot == BOW else 30, both)
			_step(5, aim)
		for k: int in range(40):
			await _tree.physics_frame
			if a.hits_taken > had:
				break
		if a.hits_taken > had:
			var exact: ExactBody = _exact(a)
			if exact != null and slot == CLUB:
				exact.flush()                          # a club's blow is shown a few ticks later: not waited for by the clock
			return true
		_step(150)
	return false


func _exact(a: CombatActor) -> ExactBody:
	return a.get_node_or_null(ExactBody.NAME) as ExactBody
