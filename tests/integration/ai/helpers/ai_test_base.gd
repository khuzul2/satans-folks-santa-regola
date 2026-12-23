class_name AiTestBase
extends TestCase
## Shared set-up of the enemy tests: the combat arena with the scripted player at the origin, facing -Z, lantern out.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0

var root: Node
var arena: CombatArena
var player: Player
var tree: SceneTree


func make_world(seed_value: int = 1) -> void:
	tree = Engine.get_main_loop() as SceneTree
	_free_world()
	Game.new_game(seed_value)
	root = Node.new()
	tree.root.add_child(root)
	var packed: PackedScene = load(ARENA) as PackedScene
	arena = packed.instantiate() as CombatArena
	arena.spawn_player = false
	root.add_child(arena)
	player = arena.spawn()
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.set_look(0.0, 0.0)
	player.feed(PlayerCommand.new())
	player.set_lantern_lit(false)
	var coord: AttackCoordinator = AttackCoordinator.of(player)
	coord.reset()
	await frames(5)


func after_each() -> void:
	_free_world()


## Frees the world of a previous make_world call (a test may build several), and the coordinator and the arrows in flight that would otherwise
## outlive it (the game frees the arrows on a scene change, game_main.gd): an arrow shot in one test wounded the player of the next.
func _free_world() -> void:
	ProjectilePool.reset()
	if root != null:
		root.queue_free()
		root = null
	var coord: Node = tree.get_first_node_in_group(AttackCoordinator.GROUP) if tree != null else null
	if coord != null:
		coord.remove_from_group(AttackCoordinator.GROUP)      # a coordinator that only waits to be freed must not be found by the next test's make_world
		coord.queue_free()


func frames(n: int) -> void:
	for i: int in range(n):
		await tree.physics_frame


func spawn(id: StringName, where: Vector3, aware: bool = false) -> CombatActor:
	return EnemySpawner.spawn(arena, id, where, aware, player.global_position)


## Frames until `cond` is true, at most `max_frames`; the frame count, or -1.
func wait_for(cond: Callable, max_frames: int) -> int:
	for i: int in range(max_frames):
		if cond.call():
			return i
		await tree.physics_frame
	return -1


func hit_info(damage: float, stagger: float, part: Enums.BodyPart, kind: Enums.MoveKind = Enums.MoveKind.LIGHT,
		tags: int = Enums.TAG_SLASH, ire: bool = false) -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.attacker_id = &"player"
	h.kind = kind
	h.damage = damage
	h.stagger = stagger
	h.part = part
	h.tags = tags
	h.is_ire = ire
	h.direction = Vector3(0.0, 0.0, 1.0)
	return h


## Lands a blow on `a` through the same call the player's sweep ends in.
func blow(a: CombatActor, info: HitInfo) -> HitResult:
	info.point = a.global_position + Vector3(0.0, 1.2, 0.0)
	return EnemyHit.land(info, a, player, a.rules)
