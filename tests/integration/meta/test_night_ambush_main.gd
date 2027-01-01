extends TestCase
## M3-27: the real main scene at 23:00, on the street between the inn, the square and the gate: the wave that the tell announces
## comes. Its gates are found, bodies stand up, and none of them in bright lamp light or in a house.

const MAIN: String = "res://scenes/main.tscn"
const PLACES: Array[Vector2] = [Vector2(0.0, 60.0), Vector2(0.0, 100.0)]
const TYPES: Array[StringName] = [&"brigands", &"penitents", &"revived"]
const MOST_FRAMES: int = 1500

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_night_ambush_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	Game.new_game(1)


func after_each() -> void:
	_tree.paused = false
	ProjectilePool.reset()
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		for i: int in range(3):
			await _tree.physics_frame
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	Clock.reset_to_start()
	Game.new_game(1)


func _open() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	assert_true(_main.is_ready_to_play, "the valley is up")


func _indoors(at: Vector3) -> bool:
	for n: Node in _main.find_children("*", "Area3D", true, false):
		if n is IndoorZone:
			for c: Node in n.get_children():
				var shape: CollisionShape3D = c as CollisionShape3D
				if shape != null and shape.shape is BoxShape3D:
					var half: Vector3 = (shape.shape as BoxShape3D).size * 0.5
					var local: Vector3 = shape.global_transform.affine_inverse() * (at + Vector3.UP)
					if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
						return true
	return false


func _stand(player: Player, at: Vector2) -> void:
	player.global_position = Vector3(at.x, HeightField.shared().height_at(at.x, at.y) + 0.1, at.y)
	player.velocity = Vector3.ZERO
	player.feed(PlayerCommand.new())
	Game.set_wounds(0, 0.0)
	player.wounds.since_combat_s = 999.0


## Runs the wave until its first burst stands; every body's place is judged as it comes. Returns how many came.
func _watch(night: NightDirector, at: Vector2, label: String) -> int:
	var lit_min: float = night.tuning.lamp_lit_min
	var faults: PackedStringArray = PackedStringArray()
	var came: Array[int] = [0]
	var wave: WaveDirector = night.wave
	var space_of: Node3D = night.arena
	wave.burst_spawned.connect(func(_i: int, made: Array[CombatActor]) -> void:
		for a: CombatActor in made:
			if not is_instance_valid(a) or a.staged:
				continue
			came[0] += 1
			var light: float = LightProbeSampler.lamps_at(a.global_position, space_of)
			if light >= lit_min:
				faults.append("%s in lamp light %.2f at %s" % [a.actor_id, light, a.global_position])
			if _indoors(a.global_position):
				faults.append("%s in a house at %s" % [a.actor_id, a.global_position]))
	var gates: int = 0
	for i: int in range(MOST_FRAMES):
		await _tree.physics_frame
		_stand(night.player, at)
		if night.wave == null or came[0] > 0:
			break
	if night.wave != null:
		for g: Vector3 in wave.spawn_gates():
			if g != Vector3.INF:
				gates += 1
	print("[AMBUSH] %s at %s: gates=%d came=%d" % [label, at, gates, came[0]])
	assert_true(gates > 0, "%s at %s: a gate is found" % [label, at])
	assert_true(came[0] > 0, "%s at %s: bodies come" % [label, at])
	assert_eq(faults.size(), 0, "; ".join(faults))
	return came[0]


func _clear(night: NightDirector) -> void:
	if night.wave != null:
		night.wave.dismiss()
	for i: int in range(20):
		await _tree.physics_frame


func test_the_wave_comes_near_the_inn_and_the_gate() -> void:
	await _open()
	var night: NightDirector = NightDirector.current(_tree)
	night.prewarming = false
	night.tell_scale = 0.05
	Game.state.miclet.opening_over = true
	Clock.set_hour(23.0)
	Game.state.time.weather = Enums.Weather.CLEAR
	Soul.debug_set_shadow(3)
	AmbushReveal.mark_all_seen()
	var player: Player = night.player
	player.set_lantern_lit(false)
	var state: NightState = Game.state.night
	for at: Vector2 in PLACES:
		# the night's own slot first
		_stand(player, at)
		for i: int in range(30):
			await _tree.physics_frame
			_stand(player, at)
		await _clear(night)
		night._since_end_s = INF
		state.key = AmbushRules.night_key(Game.state.valley.run_number, Game.state.time.day)
		state.count = 1
		state.slots = [night.now_s()] as Array[float]
		state.next = 0
		state.last_end_s = 0.0
		state.last_type = &""
		for i: int in range(120):
			await _tree.physics_frame
			_stand(player, at)
			if night.wave != null:
				break
		assert_not_null(night.wave, "a wave opens at %s: %s" % [at, night.blocker()])
		if night.wave != null:
			assert_eq(state.next, 0, "not spent while it is planned")
			await _watch(night, at, "slot " + String(night.wave.type_id))
			assert_eq(state.next, 1, "spent")
		await _clear(night)
		for type_id: StringName in TYPES:
			assert_true(night.start_now(type_id))
			await _watch(night, at, String(type_id))
			await _clear(night)


## Right after a load or a jump the chunks are not there yet: the wave waits for them instead of finding no ground.
func test_a_wave_waits_for_the_chunks() -> void:
	await _open()
	Soul.debug_set_shadow(5)
	Game.state.miclet.opening_over = true
	Clock.set_hour(23.0)
	var state: NightState = Game.state.night              # no wave of the night's own
	state.key = AmbushRules.night_key(Game.state.valley.run_number, Game.state.time.day)
	state.slots = [] as Array[float]
	state.count = 0
	_stand(_main.player, Vector2(0.0, 300.0))
	for i: int in range(600):
		await _tree.physics_frame
	_stand(_main.player, Vector2(-20.0, -90.0))
	var night: NightDirector = NightDirector.current(_tree)
	assert_true(night.start_now(&"revived"), "started")
	assert_false(_main.streamer.is_settled(), "the chunks are still on their way")
	var reasons: Array[StringName] = []
	night.wave.dissolved.connect(func(reason: StringName) -> void: reasons.append(reason))
	for i: int in range(900):
		if not reasons.is_empty() or night.wave == null or night.wave.phase == WaveDirector.Phase.TELL and night.wave.tell != null:
			break
		await _tree.physics_frame
	assert_true(reasons.is_empty() and night.wave != null and night.wave.tell != null, "its tell begins: %s" % str(reasons))
