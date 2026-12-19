extends TestCase
## M2-03: the blade is swept, so nothing is passed through at 30 physics ticks per second. First the sweep alone (a fast
## jump across a 1 cm plate), then a real swing of the player at 30 Hz against a plate placed where the swing goes.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"

var _root: Node
var _tree: SceneTree
var _saved_tps: int = 60


func before_each() -> void:
	_saved_tps = Engine.physics_ticks_per_second


func after_each() -> void:
	Engine.physics_ticks_per_second = _saved_tps
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _plate(at: Vector3, size: Vector3) -> TrainingPost:
	var post: TrainingPost = TrainingPost.new()
	post.collision_layer = 0
	var zone: HitZone = HitZone.new()
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	col.shape = box
	zone.add_child(col)
	post.add_child(zone)
	_root.add_child(post)
	post.global_position = at
	return post


func test_sweep_cannot_skip_a_thin_plate() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	_tree.root.add_child(_root)
	var plate: TrainingPost = _plate(Vector3(0.0, 1.0, -1.0), Vector3(0.4, 0.4, 0.01))
	await _frames(3)
	var feel: CombatFeel = load("res://content/moves/combat_feel.tres") as CombatFeel
	var sweep: WeaponSweep = WeaponSweep.for_bounds(AABB(Vector3(-0.1, -0.1, -0.02), Vector3(0.2, 1.0, 0.04)), feel)
	var space: PhysicsDirectSpaceState3D = (_root as Node3D).get_world_3d().direct_space_state
	# One tick of a 30 Hz game: the grip jumps 0.9 m forward and the blade turns 80 degrees; start and end are on either side.
	var from: Transform3D = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(10.0)), Vector3(0.0, 1.0, -0.4))
	var to: Transform3D = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-70.0)), Vector3(0.0, 1.0, -1.3))
	var contacts: Array[WeaponSweep.Contact] = sweep.cast(space, from, to, [], Layers.HURTBOX, true)
	assert_true(not contacts.is_empty(), "the plate is touched (%d sub-steps)" % sweep.steps_last)
	assert_true(sweep.steps_last > 10, "the tick is cut into sub-steps")
	# One query at the end alone would miss it: the plate is neither at the start nor at the end frame.
	var end_only: Array[WeaponSweep.Contact] = sweep.cast(space, to, to, [], Layers.HURTBOX, true)
	assert_true(end_only.is_empty(), "a snapshot at the end misses the plate, which is the bug the sweep prevents")
	plate.queue_free()


func _swing_once(post_free: bool) -> Dictionary:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	var p: Player = arena.spawn()
	var post: TrainingPost = arena.get_node("Posts/Post3") as TrainingPost
	p.global_position = post.global_position + Vector3(0.0, 0.05, 0.85)
	p.set_look(0.0, 0.0)
	p.feed(PlayerCommand.new())
	p.combat.equip_slot(4)
	await _frames(40)
	return {"arena": arena, "player": p, "post": post}


func test_swing_at_30_fps_hits_a_thin_plate() -> void:
	# 60 Hz run: where does the sword go?
	var run: Dictionary = await _swing_once(false)
	var p: Player = run["player"]
	var post: TrainingPost = run["post"]
	var held: Array[StringName] = [InputActions.ATTACK]
	p.feed(PlayerCommand.make(Vector2.ZERO, held, held))
	await _frames(1)
	p.feed(PlayerCommand.make(Vector2.ZERO))
	for i: int in range(40):
		if post.hit_count > 0:
			break
		await _frames(1)
	assert_true(post.hit_count > 0, "reference swing at 60 Hz hits")
	var point: Vector3 = post.last_info.point
	_root.queue_free()
	await _frames(2)
	# 30 Hz run: the post is gone, a 1 cm plate stands on the contact point.
	Engine.physics_ticks_per_second = 30
	run = await _swing_once(true)
	p = run["player"]
	var arena: CombatArena = run["arena"]
	(arena.get_node("Posts") as Node).queue_free()
	await _frames(2)
	var plate: TrainingPost = _plate(point, Vector3(0.5, 0.5, 0.01))
	p.feed(PlayerCommand.make(Vector2.ZERO, held, held))
	await _frames(1)
	p.feed(PlayerCommand.make(Vector2.ZERO))
	for i: int in range(40):
		if plate.hit_count > 0:
			break
		await _frames(1)
	assert_true(plate.hit_count > 0, "30 Hz swing hits the 1 cm plate")
