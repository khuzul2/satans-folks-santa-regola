extends TestCase
## The night's tests: chunks of the built valley with a player and a NightDirector, and what they do with them.

const CHUNK_IX: Array[int] = [6, 7, 8, 9]
const CHUNK_IZ: Array[int] = [6, 7, 8, 9, 10, 11]
const SOUTH: Vector2 = Vector2(0.0, 165.0)
const VILLAGE: Vector2 = Vector2(0.0, 40.0)
const HOUR: float = 21.0

var tree: SceneTree
var world: Node3D
var player: Player
var night: NightDirector
var ended: Array[StringName] = []
var endings: Array[StringName] = []


func after_each() -> void:
	ProjectilePool.reset()
	Clock.reset_to_start()
	if world != null:
		world.queue_free()
		world = null
	var coord: Node = tree.get_first_node_in_group(AttackCoordinator.GROUP) if tree != null else null
	if coord != null:
		coord.remove_from_group(AttackCoordinator.GROUP)
		coord.queue_free()
	Game.new_game(1)


func _on_ground(at: Vector2) -> Vector3:
	return Vector3(at.x, HeightField.shared().height_at(at.x, at.y), at.y)


func _world(seed_value: int = 5, at: Vector2 = SOUTH, shadow: int = 1) -> void:
	tree = Engine.get_main_loop() as SceneTree
	Game.new_game(seed_value)
	Clock.reset_to_start()
	Clock.set_hour(HOUR)
	Game.state.time.weather = Enums.Weather.CLEAR
	Game.state.miclet.opening_over = true
	Soul.debug_set_shadow(shadow)
	AmbushReveal.mark_all_seen()
	world = Node3D.new()
	tree.root.add_child(world)
	for ix: int in CHUNK_IX:
		for iz: int in CHUNK_IZ:
			var chunk: Node3D = (load(TerrainConsts.CHUNK_DIR + TerrainConsts.chunk_name(ix, iz) + ".tscn") as PackedScene).instantiate() as Node3D
			chunk.position = TerrainConsts.chunk_origin(ix, iz)
			world.add_child(chunk)
	TerrainConsts.tune_nav_map(tree.root.world_3d)
	var map: RID = tree.root.world_3d.navigation_map
	NavigationServer3D.map_set_use_async_iterations(map, false)
	for i: int in range(600):
		NavigationServer3D.map_force_update(map)
		await tree.physics_frame
		var spot: Vector3 = _on_ground(at)
		if NavigationServer3D.map_get_closest_point(map, spot).distance_to(spot) < 1.5:
			break
	player = (load(CombatArena.PLAYER_SCENE) as PackedScene).instantiate() as Player
	world.add_child(player)
	player.combat.set_loadout(CombatArena.loadout(), 0)
	_put_player(at)
	player.set_lantern_lit(false)
	AttackCoordinator.of(player).reset()
	ValleyGround.prepare()
	ended = []
	endings = []
	await _frames(5)
	_make()


func _make() -> void:
	night = NightDirector.make(world, player)
	night.prewarming = false
	night.tell_scale = 0.05
	night.post_scale = 0.05
	night.wave_ended.connect(func(type_id: StringName, reason: StringName) -> void:
		ended.append(type_id)
		endings.append(reason))


## The director's own timer off: the test calls what it wants.
func _still() -> void:
	night._timer.stop()


func _put_player(at: Vector2) -> void:
	player.global_position = _on_ground(at) + Vector3(0.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO
	player.feed(PlayerCommand.new())


func _frames(n: int) -> void:
	for i: int in range(n):
		await tree.physics_frame
		if i % 20 == 0 and not Game.state.run.flags.has(NextRun.RUN_OVER) and player != null:
			Game.set_wounds(0, 0.0)
			player.wounds.since_combat_s = 999.0


func _wait(cond: Callable, max_frames: int = 1800) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _frames(1)
	return false


## Tonight's slots set by hand.
func _slots(moments: Array[float]) -> void:
	var state: NightState = Game.state.night
	state.key = AmbushRules.night_key(Game.state.valley.run_number, Game.state.time.day)
	state.count = moments.size()
	state.slots = moments.duplicate()
	state.next = 0
	state.last_end_s = 0.0


func _now_slot() -> void:
	_slots([night.now_s()] as Array[float])


func _in_tell() -> bool:
	return night.wave != null and night.wave.phase == WaveDirector.Phase.TELL


## Opens the wave of the slot and waits for its mist and tell.
func _open() -> WaveDirector:
	_now_slot()
	assert_true(await _wait(func() -> bool: return night.wave != null, 120), "a wave opens: %s" % night.blocker())
	return night.wave


func _fight() -> bool:
	return await _wait(func() -> bool: return night.wave != null and night.wave.phase == WaveDirector.Phase.FIGHT)


func _kill_all() -> void:
	for a: CombatActor in night.wave.actors:
		if is_instance_valid(a) and a.is_alive() and not a.is_rising():
			a.die(null, null, &"player")


func _relax() -> bool:
	return await _wait(func() -> bool: return night.wave == null, 2400)
