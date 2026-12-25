extends TestCase
## MOOD-8: the player and a villager walk round the market cross on every side, and nobody hangs on its steps.

const MAIN: String = "res://scenes/main.tscn"
const CROSS: Vector2 = Vector2(-5.8, -1.4)
const RADIUS: float = 3.4              # the middle of the free ring round the steps
const POINTS: int = 8
const ARRIVED: float = 0.5
const FRAMES: int = 360
const VILLAGER_SPEED: float = 1.8


## Walks straight to a point and does nothing else (the navigation mesh knows the terrain only, no cross and no stall).
class WalkBrain:
	extends Brain
	var to: Vector3 = Vector3.ZERO

	func tick(_delta: float) -> void:
		actor.wish(to - actor.global_position, VILLAGER_SPEED)


var _tree: SceneTree
var _main: GameMain
var _port: SubViewport
var _p: Player
var _field: HeightField


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_field = HeightField.shared()
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	for i: int in range(3000):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	_p = _main.player


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		_p = null
		for i: int in range(3):
			await _tree.physics_frame


func _at(k: int) -> Vector2:
	return CROSS + Vector2.from_angle(TAU * k / POINTS) * RADIUS


func _ground(at: Vector2) -> Vector3:
	return Vector3(at.x, _field.height_at(at.x, at.y) + 0.1, at.y)


func _flat(node: Node3D) -> Vector2:
	return Vector2(node.global_position.x, node.global_position.z)


func test_the_player_walks_round_the_cross() -> void:
	_p.velocity = Vector3.ZERO
	_p.global_position = _ground(_at(0))
	for i: int in range(20):
		await _tree.physics_frame
	for k: int in range(1, POINTS + 1):
		var to: Vector2 = _at(k)
		for f: int in range(FRAMES):
			var d: Vector2 = to - _flat(_p)
			if d.length() < ARRIVED:
				break
			_p.rotation.y = atan2(-d.x, -d.y)
			_p.head.rotation.x = 0.0
			_p.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
			await _tree.physics_frame
		assert_true(to.distance_to(_flat(_p)) < ARRIVED * 2.0, "the player reaches side %d, %.1f m short" % [k, to.distance_to(_flat(_p))])
	_p.feed(PlayerCommand.new())


func test_a_villager_walks_round_the_cross() -> void:
	_p.global_position = _ground(Vector2(14.0, 14.0))
	var body: CombatActor = EnemySpawner.spawn(_main, &"en_villager", _ground(_at(0)))
	assert_true(body != null, "a villager stands there")
	var walk: WalkBrain = WalkBrain.new()   # only the walk is tested
	walk.setup(body)
	body.brain = walk
	for i: int in range(20):
		await _tree.physics_frame
	var stops: Array[Vector2] = []
	for k: int in range(1, POINTS + 1):
		stops.append(_at(k))
	for i: int in range(stops.size()):
		var to: Vector2 = stops[i]
		for f: int in range(FRAMES * 2):
			if to.distance_to(_flat(body)) < ARRIVED:
				break
			walk.to = _ground(to)
			await _tree.physics_frame
		assert_true(to.distance_to(_flat(body)) < ARRIVED * 2.0, "the villager reaches stop %d, %.1f m short" % [i, to.distance_to(_flat(body))])
