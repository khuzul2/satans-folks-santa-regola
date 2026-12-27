extends TestCase
## LORE-1: the stones in the world and Pontirol's moving (game-design.md 3): never while the player could notice it,
## never in a fight, waiting until it can, dropped at dawn, carried by a save.

const SEED: int = 11
const CAMERAS: int = 500

var _stones: NamedStones
var _extra: Array[Node] = []
var _moves: Array[Vector2i] = []


func before_each() -> void:
	Game.new_game(SEED)
	Audio.combat.set_combat(false)      # a fight in the test file before this one counts for some seconds more
	_moves = []
	_stones = (load("res://scenes/world/poi/poi_named_stones.tscn") as PackedScene).instantiate() as NamedStones
	(Engine.get_main_loop() as SceneTree).root.add_child(_stones)
	_stones.tuning = _stones.tuning.duplicate() as NamedStonesTuning
	_stones.tuning.move_chance = 1.0
	_stones.moved.connect(func(from: int, to: int) -> void: _moves.append(Vector2i(from, to)))
	Bus.bell_rang.connect(_stones._on_bell)


func after_each() -> void:
	for n: Node in _extra:
		n.free()
	_extra.clear()
	if is_instance_valid(_stones):
		_stones.free()


func _compline() -> void:
	Clock.set_hour(20.0)
	Bus.bell_rang.emit(Enums.Bell.COMPLINE)


## A camera that looks from `from` at `at`.
static func _looking(from: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, from).looking_at(at)


## A camera far from both places that looks away from everything: straight up.
func _blind() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3(600.0, 30.0, -600.0))


func _step(eye: Transform3D, blocked: bool = false) -> void:
	_stones.step(eye, 1.0, 0.6, blocked)


func _pontirol_bodies() -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for child: Node in _stones.get_children():
		if str(child.name).begins_with("stone_pontirol"):
			out.append(child as StaticBody3D)
	return out


func test_five_bodies_stand_on_the_ground_and_the_bake_gets_four_of_pontirol() -> void:
	assert_eq(_stones.bodies.size(), 5)
	var field: HeightField = HeightField.shared()
	for id: StringName in _stones.bodies:
		var body: StaticBody3D = _stones.bodies[id]
		assert_eq(body.collision_layer, Layers.WORLD, String(id))
		var shapes: Array[Node] = body.find_children("Solid_*", "CollisionShape3D", false, false)
		assert_true(shapes.size() > 0, "%s has no solid" % id)
		for s: Node in shapes:
			assert_true((s as CollisionShape3D).shape is ConvexPolygonShape3D)
		var at: Vector3 = body.global_position
		assert_almost(at.y, field.height_at(at.x, at.z) - _stones.tuning.sink_m, 0.01, String(id))
		assert_true(body.global_basis.y.angle_to(Vector3.UP) <= deg_to_rad(_stones.tuning.tilt_max_deg) + 0.001, "leans too far")
	assert_eq(_pontirol_bodies().size(), 1, "in the game only the present place has a body")
	_stones.prepare_nav_bake()
	_stones.prepare_nav_bake()
	var places: Dictionary[Vector2i, bool] = {}
	for body: StaticBody3D in _pontirol_bodies():
		places[Vector2i(roundi(body.global_position.x), roundi(body.global_position.z))] = true
	assert_eq(places.size(), 4, "the bake sees all four")


func test_the_start_place_takes_no_stream() -> void:
	Rng.save_states()
	var streams: Dictionary = Game.state.rng.duplicate()
	assert_eq(_stones.place_index(), PontirolRules.start_place(SEED))
	_step(_blind())
	Rng.save_states()
	assert_eq(Game.state.rng.duplicate(), streams)
	assert_false(Game.state.run.flags.has(NamedStones.PLACE_FLAG), "reading writes nothing")


func test_he_waits_while_in_view_and_then_moves_whole() -> void:
	var from: int = _stones.place_index()
	_compline()
	var to: int = _stones.pending_place()
	assert_true(to >= 0 and to != from)
	var here: Vector3 = _stones.middle_of(from)
	_step(_looking(here + Vector3(0.0, 2.0, 40.0), here))
	var there: Vector3 = _stones.middle_of(to)
	_step(_looking(there + Vector3(0.0, 2.0, 40.0), there))
	_step(_looking(here + Vector3(0.0, 0.0, 5.0), here + Vector3(0.0, 0.0, 50.0)))     # back turned, but very near
	_step(_looking(there + Vector3(0.0, 0.0, 5.0), there + Vector3(0.0, 0.0, 50.0)))
	assert_eq(_stones.place_index(), from, "not while he could be noticed")
	assert_eq(_moves.size(), 0)
	_step(_blind())
	assert_eq(_stones.place_index(), to)
	assert_eq(_stones.pending_place(), -1)
	assert_eq(_moves, [Vector2i(from, to)] as Array[Vector2i], "one move, one step")
	assert_eq(_pontirol_bodies().size(), 1)
	var at: Vector3 = _pontirol_bodies()[0].global_position
	assert_true(Vector2(at.x - there.x, at.z - there.z).length() < 0.01, "the body is there")


func test_never_moved_in_view_of_random_cameras() -> void:
	var tan_v: float = tan(deg_to_rad(35.0))
	var tan_h: float = tan_v * 16.0 / 9.0
	var picture: Projection = Projection.create_perspective(70.0, 16.0 / 9.0, 0.1, 1000.0)     # the engine's own, not the rule's sums
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	var moved: int = 0
	var held: int = 0
	for i: int in range(CAMERAS):
		_compline()
		var from: int = _stones.place_index()
		var to: int = _stones.pending_place()
		var spots: Array[Vector3] = [_stones.middle_of(from), _stones.middle_of(to)]
		var near: Vector3 = spots[rng.randi_range(0, 1)]
		var eye: Vector3 = near + Vector3(rng.randf_range(-150.0, 150.0), rng.randf_range(1.0, 4.0), rng.randf_range(-150.0, 150.0))
		var view: Transform3D = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.3), rng.randf_range(-PI, PI), 0.0)), eye)
		_stones.step(view, tan_h, tan_v, false)
		if _stones.place_index() == from:
			held += 1
			continue
		moved += 1
		for spot: Vector3 in spots:
			assert_true(eye.distance_to(spot) > _stones.tuning.near_m, "moved beside the player (camera %d)" % i)
			if eye.distance_to(spot) < _stones.tuning.sight_max_m:
				for off: Vector3 in [Vector3.ZERO, Vector3.UP * 1.5, Vector3.DOWN * 1.4, Vector3(2.0, 0.0, 0.0), Vector3(-2.0, 0.0, 0.0),
						Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -2.0)]:
					var local: Vector3 = view.affine_inverse() * (spot + off)
					var clip: Vector4 = picture * Vector4(local.x, local.y, local.z, 1.0)
					assert_false(clip.w > 0.0 and absf(clip.x) <= clip.w and absf(clip.y) <= clip.w, "moved in view of camera %d" % i)
	assert_true(moved > 100 and held > 100, "both happen: moved %d, held %d" % [moved, held])


func test_blocked_in_a_fight_an_ambush_and_a_talk() -> void:
	var player: Player = (load(GameMain.PLAYER_SCENE) as PackedScene).instantiate() as Player
	player.process_mode = Node.PROCESS_MODE_DISABLED
	(Engine.get_main_loop() as SceneTree).root.add_child(player)
	_extra.append(player)
	player.global_position = Vector3(600.0, 30.0, -600.0)
	_stones.player = player
	assert_false(_stones.is_blocked(), "quiet")
	player.note_targeted()
	assert_true(_stones.is_blocked(), "in a fight")
	_stones.player = null
	var wave: WaveDirector = WaveDirector.new()
	wave.process_mode = Node.PROCESS_MODE_DISABLED
	(Engine.get_main_loop() as SceneTree).root.add_child(wave)
	assert_true(_stones.is_blocked(), "an ambush from its tell on")
	wave.free()
	assert_false(_stones.is_blocked())
	_stones._on_talk(&"npc_priest", true)
	assert_true(_stones.is_blocked(), "in a talk")
	_stones._on_talk(&"npc_priest", false)
	Clock.hold(&"test_dream", true)
	assert_true(_stones.is_blocked(), "the clock is held")
	Clock.hold(&"test_dream", false)
	var from: int = _stones.place_index()
	_compline()
	_step(_blind(), true)
	assert_eq(_stones.place_index(), from)
	assert_true(_stones.pending_place() >= 0, "he waits")
	_step(_blind())
	assert_ne(_stones.place_index(), from)


func test_never_onto_somebody_or_something() -> void:
	var from: int = _stones.place_index()
	_compline()
	var to: int = _stones.pending_place()
	var thing: Node3D = Node3D.new()
	thing.add_to_group(&"pickup")
	(Engine.get_main_loop() as SceneTree).root.add_child(thing)
	_extra.append(thing)
	thing.global_position = _stones.middle_of(to) + Vector3(1.0, 0.0, 0.0)
	_step(_blind())
	assert_eq(_stones.place_index(), from, "a dropped weapon lies there")
	thing.global_position += Vector3(30.0, 0.0, 0.0)
	var at: Vector3 = _stones.middle_of(to)
	Game.state.world.dropped_lights.append({"item_id": "itm_torch", "position": [at.x, at.y, at.z], "lit": true})
	_step(_blind())
	assert_eq(_stones.place_index(), from, "a torch lies there")
	Game.state.world.dropped_lights.clear()
	_step(_blind())
	assert_eq(_stones.place_index(), to)


func test_dawn_drops_a_waiting_move_and_a_clock_jump_is_safe() -> void:
	var from: int = _stones.place_index()
	_compline()
	var day: int = Clock.day()
	Clock.set_hour(4.0)
	assert_eq(Clock.day(), day)
	_step(_blind(), true)
	assert_true(_stones.pending_place() >= 0, "still the same night")
	Clock.set_hour(5.5)
	_step(_blind())
	assert_eq(_stones.pending_place(), -1, "dropped at dawn")
	assert_eq(_stones.place_index(), from)
	_compline()
	Clock.wake_to_dawn()
	Clock.set_hour(22.0)
	_step(_blind())
	assert_eq(_stones.pending_place(), -1, "a night later it is stale")
	assert_eq(_stones.place_index(), from)


func test_the_map_learns_where_he_was_seen() -> void:
	var here: Vector3 = _stones.middle_of(_stones.place_index())
	_step(_blind())
	assert_false(Game.state.run.flags.has(NamedStones.SEEN_FLAG))
	_step(_looking(here + Vector3(0.0, 2.0, 200.0), here))
	assert_false(Game.state.run.flags.has(NamedStones.SEEN_FLAG), "too far")
	_step(_looking(here + Vector3(0.0, 2.0, 40.0), here))
	var seen: int = _stones.place_index()
	assert_eq(Game.state.run.flags[NamedStones.SEEN_FLAG], seen)
	_compline()
	_step(_blind())
	assert_eq(Game.state.run.flags[NamedStones.SEEN_FLAG], seen, "the map keeps the last place seen")


func test_a_save_carries_it_and_the_next_run_starts_afresh() -> void:
	_compline()
	_step(_blind())
	var at: int = _stones.place_index()
	_compline()
	var waiting: int = _stones.pending_place()
	var text: String = JSON.stringify(Game.state.run.to_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	Game.state.run = RunState.from_dict(parsed)
	assert_eq(_stones.place_index(), at)
	assert_eq(_stones.pending_place(), waiting)
	Game.state.run.flags.erase(NamedStones.PENDING_FLAG)
	Game.state.run.flags[NamedStones.PLACE_FLAG] = 0
	var again: Dictionary = JSON.parse_string(JSON.stringify(Game.state.run.to_dict()))
	Game.state.run = RunState.from_dict(again)
	_step(_blind(), true)
	assert_eq(_stones.place_index(), 0, "place 0 survives a save")
	var next: GameState = NextRun.make(Game.state, 18.5)
	Game.state = next
	assert_eq(_stones.place_index(), PontirolRules.start_place(SEED), "the valley's own place again")


func test_the_slice_has_the_stones() -> void:
	_stones.free()     # it stands where the world's own will
	var world: Node3D = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(world)
	await tree.physics_frame
	var placed: NamedStones = NamedStones.current(tree)
	assert_not_null(placed, "PlaceLoader puts them in")
	if placed != null:
		assert_eq(placed.bodies.size(), 5)
		var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
		for id: StringName in placed.bodies:
			var at: Vector3 = placed.bodies[id].global_position
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.UP * 0.5, Layers.WORLD))
			assert_false(hit.is_empty(), "%s is solid" % id)
			if not hit.is_empty():
				assert_eq(hit["collider"], placed.bodies[id], String(id))
	world.free()
