class_name TestVillageFlock
extends TestCase
## The flock in the real village: a whole day, fright and gathering, a shot, the player far off, the cost. Both switches on.

const SPOT: Vector2 = Vector2(-45.0, -45.0)
const AWAY: Vector3 = Vector3(600.0, 0.0, 9.0)
const BUILD_TICKS: int = 240
const DAY_SCALE: float = 3.0
const NOOK: Vector3 = Vector3(-67.796, 3.9435, -63.248)          # by the fold: free ground, with something solid before it and beside it
const PAST_THE_NOOK: Vector3 = Vector3(-63.556, 3.9435, -58.933)

var _tree: SceneTree
var _slice: VillageSlice
var _cam: Camera3D
var _flock: VillageFlockTuning = load(VillageFlockTuning.PATH) as VillageFlockTuning
var _village: VillageTuning = load(VillageTuning.PATH) as VillageTuning
var _flock_was: bool = false
var _children_was: bool = false


func before_each() -> void:
	_flock_was = _flock.flock_present
	_children_was = _village.children_present
	_tree = Engine.get_main_loop() as SceneTree
	_flock.flock_present = true
	_village.children_present = true
	Game.new_game(1)


func after_each() -> void:
	Engine.time_scale = 1.0
	if _slice != null:
		_slice.queue_free()
		_slice = null
	await _ticks(5)
	_flock.flock_present = _flock_was
	_village.children_present = _children_was
	Game.new_game(1)


func _ticks(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _village_at(hour: float) -> VillageDirector:
	_slice = VillageSlice.build(_tree.root, hour, SPOT)
	# nobody stirs and no time passes while the ground streams in: how many ticks that takes differs from run to run, and the whole
	# day after it would too
	Clock.hold(&"loading", true)
	_slice.director.process_mode = Node.PROCESS_MODE_DISABLED
	await _slice.settle()
	_slice.director.process_mode = Node.PROCESS_MODE_INHERIT
	Clock.hold(&"loading", false)
	_cam = Camera3D.new()
	_slice.add_child(_cam)
	_cam.global_position = AWAY
	_cam.make_current()
	_slice.player.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(BUILD_TICKS)
	return _slice.director


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## What is wrong with where an animal stands ("" = nothing).
func _wrong(a: VillageFlock.Animal) -> String:
	var space: PhysicsDirectSpaceState3D = _slice.world.get_world_3d().direct_space_state
	var ground: float = HeightField.shared().height_at(a.at.x, a.at.z)
	if a.at.y < ground - 0.1:
		return "under the ground"
	var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a.at + Vector3.UP * 0.6, a.at + Vector3.DOWN * 0.4, Layers.WORLD)
	if space.intersect_ray(down).is_empty():
		return "in the air"
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 0.15
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = Layers.WORLD | Layers.DOOR
	q.transform = Transform3D(Basis.IDENTITY, a.at + Vector3.UP * 0.55)
	if not space.intersect_shape(q, 1).is_empty():
		return "in something solid"
	var up: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a.at + Vector3.UP * 0.6, a.at + Vector3.UP * 3.0, Layers.WORLD)
	if not space.intersect_ray(up).is_empty():
		return "under a roof"
	return ""


func _middle(f: VillageFlock) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for a: VillageFlock.Animal in f.living():
		sum += a.at
	return sum / float(f.living().size())


func _spread(f: VillageFlock) -> float:
	var m: Vector3 = _middle(f)
	var out: float = 0.0
	for a: VillageFlock.Animal in f.living():
		out = maxf(out, _flat(a.at, m))
	return out


func test_a_whole_day() -> void:
	var d: VillageDirector = await _village_at(5.5)
	var f: VillageFlock = d.flock
	assert_true(f.present, "bodies near the player")
	Engine.time_scale = DAY_SCALE
	var wrongs: Dictionary[String, int] = {}
	var first: Dictionary[String, String] = {}
	var still: Dictionary[StringName, float] = {}
	var from: Dictionary[StringName, Vector3] = {}
	var worst_stuck: float = 0.0
	var herd_far: float = 0.0
	var herd_off_rule: float = 0.0
	var posts_moved: float = 0.0
	var at_field: Dictionary[StringName, Vector3] = {}
	var reported: Dictionary[int, bool] = {}
	while Clock.now_hours() < 21.0 and Clock.now_hours() >= 5.0:
		await _ticks(20)
		var hour: float = Clock.now_hours()
		var dt: float = 20.0 / 60.0 * DAY_SCALE
		for a: VillageFlock.Animal in f.animals:
			if a.body == null:
				continue
			var w: String = _wrong(a)
			if w != "":
				wrongs[w] = wrongs.get(w, 0) + 1
				first[w] = "%s at %s, %.2f h" % [a.id, a.at, hour]
			if a.speed > 0.0 and _flat(a.at, a.target) > 1.5 and _flat(a.at, from[a.id] if from.has(a.id) else Vector3.INF) < 0.5:
				still[a.id] = still.get(a.id, 0.0) + dt
				worst_stuck = maxf(worst_stuck, still[a.id])
			else:
				still[a.id] = 0.0
				from[a.id] = a.at
		if f.rule.mode == FlockRules.Mode.GRAZE:
			for id: StringName in f.rule.herders:
				var p: Vector3 = d.position_of(id)
				herd_far = maxf(herd_far, _flat(p, f.anchor))
				if at_field.has(id):
					posts_moved = maxf(posts_moved, _flat(p, at_field[id]))
				else:
					at_field[id] = p
		elif f.rule.mode == FlockRules.Mode.DRIVE:
			for id: StringName in f.rule.herders:
				var slot: PlaceSlot = d.slot_of(id)
				if slot.from_place != slot.to_place and slot.progress > 0.3 and d.body_of(id) != null:
					herd_off_rule = maxf(herd_off_rule, _flat(d.position_of(id), d.rule_position(id)))
		var key: int = int(hour * 2.0)
		if not reported.has(key):
			reported[key] = true
			print("[FLOCK] %.1f h mode=%s anchor=(%.0f, %.0f) off=%.1f spread=%.1f herders=%d" % [hour,
					FlockRules.Mode.keys()[f.rule.mode], f.anchor.x, f.anchor.z, _flat(_middle(f), f.anchor), _spread(f), f.rule.herders.size()])
		var at_rest: bool = (hour > 7.0 and hour < 9.0) or (hour > 12.0 and hour < 14.0) or hour > 20.0
		if at_rest:
			assert_true(_flat(_middle(f), f.anchor) < 5.0, "%.2f h: the flock is %.1f m from its ground" % [hour, _flat(_middle(f), f.anchor)])
	Engine.time_scale = 1.0
	print("[FLOCK] wrong=%s first=%s worst_stuck=%.1f s relocations=%d cells=%d herders: far=%.1f m moved=%.1f m off_rule=%.1f m" % [
			wrongs, first, worst_stuck, f.relocations, f.ground.asked, herd_far, posts_moved, herd_off_rule])
	assert_true(wrongs.is_empty(), str(wrongs) + str(first))
	assert_true(worst_stuck < 10.0, "stuck %.1f s" % worst_stuck)
	assert_eq(f.relocations, 0)
	assert_true(herd_far < 12.0, "a herder %.1f m from the flock at the field" % herd_far)
	assert_true(posts_moved > 1.5, "the herders walk about the flock")
	assert_true(herd_off_rule < 3.0, "a driving herder %.1f m off their way" % herd_off_rule)


func test_fright_and_gathering() -> void:
	var d: VillageDirector = await _village_at(11.6)
	var f: VillageFlock = d.flock
	await _ticks(600)
	var checks: Array[String] = ["noise", "running player", "torch", "enemy", "crossbow shot"]
	for what: String in checks:
		var middle: Vector3 = _middle(f)
		var threat: Vector3 = middle + Vector3(3.0, 0.0, 3.0)
		var home: Vector3 = _slice.player.global_position
		var foe: Node3D = null
		match what:
			"noise":
				Bus.noise_made.emit(threat, 25.0, &"player")
			"running player":
				_slice.player.global_position = threat
				_slice.player.velocity = Vector3(5.5, 0.0, 0.0)
				await _ticks(8)
				_slice.player.velocity = Vector3.ZERO
			"torch":
				_slice.player.lantern.kind = PlayerLantern.KIND_TORCH
				_slice.player.lantern.lit = true
				_slice.player.global_position = f.living()[0].at + Vector3(2.0, 0.0, 2.0)
				threat = _slice.player.global_position
				await _ticks(8)
				_slice.player.lantern.kind = PlayerLantern.KIND_LANTERN
			"enemy":
				foe = (load("res://scenes/actors/en_wolf.tscn") as PackedScene).instantiate() as Node3D
				foe.process_mode = Node.PROCESS_MODE_DISABLED
				_slice.world.add_child(foe)
				foe.add_to_group(GroupNames.HOSTILE)
				foe.global_position = threat
				await _ticks(8)
				foe.queue_free()
			"crossbow shot":
				_slice.player.global_position = threat
				_slice.player.ranged.shot.emit(&"proj_bolt", 1.0, 1.0)
		_slice.player.global_position = home
		assert_eq(f.fright, VillageFlock.Fright.FLEE, what)
		var before: float = _flat(middle, threat)
		await _ticks(330)
		var fled: float = _flat(_middle(f), threat)
		assert_true(fled > before + 2.5, "%s: ran from %.1f to %.1f m" % [what, before, fled])
		for a: VillageFlock.Animal in f.living():
			assert_eq(_wrong(a), "", "%s: %s at %s" % [what, a.id, a.at])
		await _ticks(150)
		assert_eq(f.fright, VillageFlock.Fright.HALT, "%s: halted" % what)
		assert_true(_spread(f) < 6.0, "%s: bunched, spread %.1f" % [what, _spread(f)])
		await _ticks(1500)
		assert_eq(f.fright, VillageFlock.Fright.NONE, "%s: calm again" % what)
		var back: float = _flat(_middle(f), f.anchor)
		print("[FLOCK] %s: ran %.1f -> %.1f m, gathered %.1f m from its ground" % [what, before, fled, back])
		assert_true(back < 5.0, "%s: gathered, %.1f m" % [what, back])


func test_struck_by_a_bolt_and_far_off() -> void:
	Game.state.valley.dead_npcs[&"flock_sheep_1"] = 1          # killed before the valley was loaded
	var d: VillageDirector = await _village_at(8.0)
	var f: VillageFlock = d.flock
	assert_true(f.animal_of(&"flock_sheep_1").dead)
	assert_null(f.animal_of(&"flock_sheep_1").body, "no body out of nowhere")
	var goat: VillageFlock.Animal = f.animals[0]
	assert_not_null(goat.body)
	var tries: int = 0
	while not goat.dead and tries < 6:
		var at: Vector3 = goat.body.zones()[0].global_position
		var from: Vector3 = at + Vector3(0.0, 2.5, 0.0)
		var info: HitInfo = Projectile.default_hit(&"proj_bolt", &"player", Enums.Faction.VILLAGE)
		var health: float = goat.health
		Projectile.fire(_slice.world, &"proj_bolt", from, Vector3.DOWN * 40.0, info, _slice.player)
		await _ticks(20)
		if tries == 0:
			assert_true(goat.health < health, "the bolt struck: %.1f" % goat.health)
		tries += 1
	assert_true(goat.dead, "killed after %d bolts" % tries)
	assert_true(Game.state.valley.dead_npcs.has(goat.id))
	assert_eq(Game.state.run.deed_counts.get("deed_violence:%s" % goat.id, 0), 1)
	assert_eq(goat.body.zones()[0].collision_layer, 0, "nothing more to strike")
	var lies: Vector3 = goat.at
	await _ticks(600)
	assert_eq(goat.at, lies, "it lies where it fell")
	# far off: no bodies but the dead one, the rule places them, and they are back when the player is
	_slice.put_player(Vector2(200.0, 150.0), 0.0)
	await _ticks(90)
	assert_false(f.present)
	for a: VillageFlock.Animal in f.living():
		assert_null(a.body)
		assert_true(_flat(a.at, f.anchor) < 4.0, "%s by the rule" % a.id)
	assert_not_null(goat.body)
	_slice.put_player(SPOT, 0.0)
	await _ticks(400)
	assert_true(f.present)
	for a: VillageFlock.Animal in f.living():
		assert_not_null(a.body)
		assert_eq(_wrong(a), "", "%s at %s" % [a.id, a.at])


func test_one_lying_gets_up_before_it_goes() -> void:
	var d: VillageDirector = await _village_at(11.6)
	var f: VillageFlock = d.flock
	await _ticks(600)
	for a: VillageFlock.Animal in f.living():
		a.act = VillageFlock.Act.LIE
		a.act_s = 600.0
		a.speed = 0.0
	await _ticks(360)
	var lying: int = 0
	for a: VillageFlock.Animal in f.living():
		if a.posture == VillageFlock.Posture.LIE:
			lying += 1
			assert_eq(a.body.clip_now(), a.species.clips[&"lie"], "%s" % a.id)
			# the hit zones go down with it
			assert_true(a.body.zones()[0].position.y < a.species.torso_height - 0.15, "%s torso %.2f" % [a.id,
					a.body.zones()[0].position.y])
	assert_true(lying >= 8, "lying down: %d" % lying)
	f.frighten(_middle(f) + Vector3(3.0, 0.0, 3.0))
	var was: Dictionary[StringName, Vector3] = {}
	var up_after: Dictionary[StringName, int] = {}
	var error_m: float = 0.0
	var gone_m: float = 0.0
	for i: int in range(300):
		for a: VillageFlock.Animal in f.living():
			was[a.id] = a.at
		await _ticks(1)
		for a: VillageFlock.Animal in f.living():
			var step: float = _flat(a.at, was[a.id])
			if a.posture != VillageFlock.Posture.STAND:
				assert_almost(step, 0.0, 0.001, "%s went while %s" % [a.id, VillageFlock.Posture.keys()[a.posture]])
				continue
			if not up_after.has(a.id):
				up_after[a.id] = i
			# what the hooves cover against what the body does
			if a.gait != &"" and step > 0.005:
				var hooves: float = a.body.speed_now() * VillageFlock.clip_mps(a.species, a.gait) / 60.0
				error_m += absf(hooves - step)
				gone_m += step
	assert_eq(up_after.size(), f.living().size(), "all up")
	for id: StringName in up_after:
		assert_true(up_after[id] < 90, "%s up after %d ticks, frightened" % [id, up_after[id]])
	print("[FLOCK] frightened while lying: up after %s ticks; hooves off by %.1f %% of %.1f m" % [up_after.values(),
			100.0 * error_m / maxf(gone_m, 0.001), gone_m])
	assert_true(gone_m > 20.0, "they ran: %.1f m" % gone_m)
	assert_true(error_m < gone_m * 0.15, "the hooves slide: %.2f of %.1f m" % [error_m, gone_m])


func test_cost() -> void:
	var d: VillageDirector = await _village_at(11.6)
	var f: VillageFlock = d.flock
	_slice.put_player(Vector2(f.anchor.x + 6.0, f.anchor.z + 6.0), 0.0)
	_cam.global_position = _slice.player.global_position + Vector3.UP * 1.7
	await _ticks(600)
	for part: String in ["grazing", "fleeing"]:
		if part == "fleeing":
			f.frighten(_middle(f) + Vector3(3.0, 0.0, 3.0))
		var sum: int = 0
		var all: Array[int] = []
		for i: int in range(600):
			await _tree.physics_frame
			all.append(f.last_usec)
			sum += f.last_usec
		all.sort()
		var mean: float = float(sum) / 600.0 / 1000.0
		print("[FLOCK] cost %s: mean %.3f ms, median %.3f, p99 %.3f, max %.3f ms a tick" % [part, mean, all[300] / 1000.0, all[594] / 1000.0,
				all[599] / 1000.0])
		assert_true(mean < 1.5, "%s costs %.3f ms" % [part, mean])


func test_ground_asked_while_the_world_streams_in_is_not_held_blocked() -> void:
	var d: VillageDirector = await _village_at(8.0)
	var at: Vector3 = d.flock.living()[0].at
	var ground: FlockGround = FlockGround.new(d.flock, _flock)
	var loading: WorldStreamer = WorldStreamer.new()            # not yet settled: the village's chunks are wanted and not there
	loading.process_mode = Node.PROCESS_MODE_DISABLED
	_slice.world.add_child(loading)
	assert_false(loading.is_settled())
	assert_true(is_nan(ground.height(at, true)), "not known yet")
	loading.set_focus(Vector3.ZERO)
	_slice.world.remove_child(loading)
	assert_true(is_finite(ground.height(at, true)), "asked again once the world is there, and free")
	_slice.world.add_child(loading)                             # chunks streamed later freeze nobody
	assert_true(is_finite(ground.height(at + Vector3(0.5, 0.0, 0.0), true)) or is_inf(ground.height(at + Vector3(0.5, 0.0, 0.0), true)))
	loading.queue_free()


func test_an_enemy_that_only_stands_by_the_fold_lets_them_settle() -> void:
	var d: VillageDirector = await _village_at(22.0)
	var f: VillageFlock = d.flock
	await _ticks(120)
	var foe: Node3D = (load("res://scenes/actors/en_wolf.tscn") as PackedScene).instantiate() as Node3D
	foe.process_mode = Node.PROCESS_MODE_DISABLED
	_slice.world.add_child(foe)
	foe.add_to_group(GroupNames.HOSTILE)
	foe.global_position = _middle(f) + Vector3(11.0, 0.0, 0.0)
	var frights: int = 0
	for i: int in range(1800):
		await _ticks(1)
		frights += 1 if f.fright == VillageFlock.Fright.FLEE else 0
	assert_eq(frights, 0, "it stands a way off: they stay")
	foe.global_position = f.living()[0].at + Vector3(2.0, 0.0, 0.0)
	await _ticks(12)
	assert_eq(f.fright, VillageFlock.Fright.FLEE, "upon them it frightens them all the same")
	foe.queue_free()


## A goat in a nook at the edge of the fold, whose way leads past what stands there: it goes round and does not tread to and fro.
func test_one_in_a_nook_finds_its_way_out() -> void:
	var d: VillageDirector = await _village_at(9.0)
	var f: VillageFlock = d.flock
	var goat: VillageFlock.Animal = f.animal_of(&"flock_goat_1")
	f.set_physics_process(false)
	d.set_physics_process(false)
	goat.at = NOOK
	goat.body.global_position = NOOK
	goat.target = PAST_THE_NOOK
	goat.speed = goat.species.walk_mps
	goat.posture = VillageFlock.Posture.STAND
	goat.push = Vector3.ZERO
	goat.path = PackedVector3Array()
	goat.stuck_n = 0
	for i: int in range(600):
		f.ground.begin_tick()
		f._move(goat, 1.0 / 60.0)
	assert_eq(f.relocations, 0, "it walks and is not set down elsewhere")
	assert_true(_flat(goat.at, NOOK) > 2.0, "still at %s after 10 s" % goat.at)
