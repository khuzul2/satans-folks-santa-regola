class_name TestVillageLight
extends TestCase
## Sixty-six souls, part A (studio/village/plan-66.md): the light level, on the flat stand-in village of VillageFixture. A body with nothing
## but a position stands in for the player, without a camera.

const FAST: float = 4.0
const STEP_M: float = 0.05                 # no change of level may move anybody farther than this beyond their walk
const LIGHT_STEP_M: float = 0.35          # one tick of a light body (seen or not)
const FAR_EYE: Vector3 = Vector3(0.0, 1.6, 60.0)
const WALL_BESIDE_M: float = 0.45         # from the middle of the way to the face of a wall or a bench
const BODY_R_M: float = 0.18              # as VillageProbe's INSIDE_R: nearer to a wall than this is in it

var _tree: SceneTree
var _port: SubViewport
var _stage: Node3D
var _eye: Node3D
var _director: VillageDirector
var _watch: VillageWatch
var _places: Dictionary[StringName, PlaceDef]


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_places = VillageFixture.places()


func after_each() -> void:
	Engine.time_scale = 1.0
	_free_village()
	Game.new_game(1)
	await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _make_village(hour: float, eye: Vector3, count: int = 0, light: bool = true, with_watch: bool = false) -> void:
	Clock.set_hour(hour)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_stage = Node3D.new()
	_port.add_child(_stage)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(600.0, 2.0, 600.0)
	shape.shape = box
	shape.position.y = -1.0
	floor_body.add_child(shape)
	_stage.add_child(floor_body)
	VillageFixture.doors(_stage, _places)
	_eye = Node3D.new()
	_stage.add_child(_eye)
	_eye.global_position = eye
	_director = VillageDirector.new()
	_director.places_override = _places
	_director.player = _eye
	_stage.add_child(_director)
	_director.levels.enabled = light
	if count > 0:
		_director.body_limit = count
		(load("res://tools/playtest/crowd.gd") as GDScript).call(&"populate", _director, count, hour)
	_watch = VillageWatch.make(_stage) if with_watch else null


func _free_village() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_director = null


func _settle() -> void:
	await _frames(24 * 7 + 180)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _light_ones() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _director.people():
		if _director.is_light(id):
			out.append(id)
	return out


## A light person who stands (their day has them at a place now).
func _a_light_stander() -> StringName:
	for id: StringName in _light_ones():
		var slot: PlaceSlot = _director.slot_of(id)
		if slot.from_place == slot.to_place and _director.body_of(id).horizontal_speed() < 0.1:
			return id
	return &""


func test_far_and_calm_is_light_and_near_is_full_with_room_to_spare() -> void:
	_make_village(10.0, FAR_EYE)
	await _settle()
	var id: StringName = _a_light_stander()
	assert_ne(id, &"", "somebody stands light")
	assert_true(_light_ones().size() >= _director.people().size() / 2, "%d of %d light" % [_light_ones().size(), _director.people().size()])
	var body: CombatActor = _director.body_of(id)
	assert_false(body.is_physics_processing())
	var at: Vector3 = body.global_position
	_eye.global_position = at + Vector3(VillageLight.NEAR_OUT_M - 0.5, 1.6, 0.0)     # inside the outer ring only: stays as it was
	await _frames(20)
	assert_true(_director.is_light(id), "coming from outside, the ring between changes nothing")
	_eye.global_position = at + Vector3(VillageLight.NEAR_IN_M - 0.5, 1.6, 0.0)
	await _frames(2)
	assert_false(_director.is_light(id), "near: full at once")
	assert_true(body.is_physics_processing())
	_eye.global_position = at + Vector3(VillageLight.NEAR_OUT_M - 0.5, 1.6, 0.0)
	await _frames(int(VillageLight.HOLD_S * 60.0) + 30)
	assert_false(_director.is_light(id), "and full until past the outer ring")
	_eye.global_position = at + Vector3(VillageLight.NEAR_OUT_M + 4.0, 1.6, 0.0)
	await _frames(int(VillageLight.HOLD_S * 60.0) + 90)
	assert_true(_director.is_light(id), "light again once well away")


## Those near only for being near give way to the full limit; a blow does not ask.
func test_the_full_limit_holds_for_the_near() -> void:
	_make_village(10.0, FAR_EYE)
	await _settle()
	var id: StringName = _a_light_stander()
	assert_ne(id, &"")
	_director.full_limit = 0
	_eye.global_position = _director.body_of(id).global_position + Vector3(2.0, 1.6, 0.0)
	await _frames(30)
	assert_true(_director.is_light(id), "no full place left")
	_director.body_of(id).apply_knockback(Vector3.RIGHT, 0.2)
	assert_false(_director.is_light(id), "a shove is not refused")


func test_a_light_one_struck_is_full_in_that_tick_and_so_is_one_who_hears_it() -> void:
	_make_village(10.0, FAR_EYE)
	await _settle()
	var id: StringName = _a_light_stander()
	var body: CombatActor = _director.body_of(id)
	for z: HitZone in body.zones:
		assert_true(_flat((z.get_parent() as Node3D).global_position, body.global_position) < 1.0, "the zones are where the body is")
		assert_true(_flat(z.global_position, body.global_position) < 1.0, "%s: %s" % [z.name, z.global_position - body.global_position])
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	var result: HitResult = HitResult.new()
	result.damage_dealt = 3.0
	body.apply_hit(info, result)
	assert_false(_director.is_light(id))
	assert_true(body.is_physics_processing())
	assert_true((body.brain as VillagerBrain).provoked)
	await _frames(2)
	assert_false(_director.is_light(id))
	var other: StringName = _a_light_stander()
	assert_ne(other, &"")
	Bus.noise_made.emit(_director.body_of(other).global_position + Vector3(4.0, 0.0, 0.0), 12.0, &"player")
	assert_false(_director.is_light(other), "a loud noise near")


## A light body's own counters go on: poise comes back and the last blow grows old while it sleeps.
func test_what_the_body_counts_goes_on_while_it_is_light() -> void:
	_make_village(10.0, FAR_EYE)
	await _settle()
	var id: StringName = _a_light_stander()
	var body: CombatActor = _director.body_of(id)
	assert_true(_director.is_light(id))
	body.poise = 10.0
	body.block_age_s = 0.0
	body.last_hit_age_s = 0.0
	await _frames(60 * 6)
	assert_true(_director.is_light(id))
	_director.levels.wake(_director._by_id[id])
	assert_true(body.block_age_s > 5.0 and body.last_hit_age_s > 5.0, "%.1f %.1f" % [body.block_age_s, body.last_hit_age_s])
	assert_almost(body.poise, body.poise_max, 0.001)


## Calm and off their way (wedged behind something, say): as soon as a full place is free they get it and walk back.
func test_a_calm_one_off_their_way_takes_a_free_place() -> void:
	_make_village(10.0, FAR_EYE)
	await _settle()
	var id: StringName = _a_light_stander()
	var p: VillageDirector.Person = _director._by_id[id]
	_director.full_limit = 0
	_director.body_of(id).global_position += Vector3(8.0, 0.0, 0.0)
	p.free = true
	await _frames(20)
	assert_true(_director.is_light(id), "no place: still light")
	_director.full_limit = 24
	p.free = true
	await _frames(int(VillageLight.DOOR_EVERY) * 3)
	assert_false(_director.is_light(id), "a place: full")


## The same people see a killing whether they were light or full.
func test_light_ones_witness_as_full_ones_do() -> void:
	var seen: Array[Array] = []
	var victims: Array[StringName] = []
	for light: bool in [false, true]:
		Game.new_game(1)
		_make_village(10.0, FAR_EYE, 0, light, true)
		await _settle()
		var victim: StringName = &""
		var found: Array[String] = []
		for id: StringName in _director.people():
			var body: CombatActor = _director.body_of(id)
			if body == null:
				continue
			var seers: Array[StringName] = _watch.witness.witnesses(body.global_position, Enums.WitnessKind.SIGHT, id)
			if seers.size() > found.size():
				victim = id
				found.assign(seers)
		assert_ne(victim, &"")
		if light:
			var lit: int = 0
			for who: String in found:
				lit += 1 if _director.is_light(StringName(who)) else 0
			assert_true(lit > 0, "some who see it are light: %s" % str(found))
		found.sort()
		seen.append(found)
		victims.append(victim)
		if light:
			_director.body_of(victim).die(null)
			await _frames(2)
		_free_village()
		await _frames(3)
	print("[LIGHT] witnesses full %s=%s light %s=%s" % [victims[0], seen[0], victims[1], seen[1]])
	var full_n: int = seen[0].size()
	var light_n: int = seen[1].size()
	assert_eq(light_n, full_n)


## Sweeping the player through the village changes levels over and over: nobody moves but by their walk, up or aside.
func test_no_jump_and_no_step_in_height_at_a_change() -> void:
	_make_village(10.6, FAR_EYE)
	await _settle()
	var last: Dictionary[StringName, Vector3] = {}
	var was: Dictionary[StringName, bool] = {}
	var changes: int = 0
	var worst: float = 0.0
	var worst_up: float = 0.0
	var worst_light: float = 0.0
	var most_walk: float = 1.3 * (1.0 + VillageDirector.SPEED_SPREAD) * VillageDirector.CATCH_UP_MAX / 60.0
	for t: int in range(60 * 90):
		var turn: float = TAU * float(t) / 1500.0
		_eye.global_position = Vector3(sin(turn) * 25.0, 1.6, cos(turn * 1.7) * 25.0)
		await _tree.physics_frame
		for id: StringName in _director.people():
			var body: CombatActor = _director.body_of(id)
			if body == null:
				last.erase(id)
				continue
			var light: bool = _director.is_light(id)
			var at: Vector3 = body.global_position
			if last.has(id) and light and was[id]:                          # every tick of a light body, not the changes only
				worst_light = maxf(worst_light, _flat(at, last[id]))
			if last.has(id) and was[id] != light:
				changes += 1
				worst = maxf(worst, _flat(at, last[id]) - most_walk)
				worst_up = maxf(worst_up, absf(at.y - last[id].y))
			last[id] = at
			was[id] = light
	print("[LIGHT] changes=%d worst_step=%.3f worst_height=%.3f" % [changes, worst, worst_up])
	assert_true(changes > 30, "%d changes" % changes)
	assert_true(worst <= STEP_M, "%.3f" % worst)
	assert_true(worst_up <= STEP_M, "%.3f" % worst_up)
	assert_true(worst_light <= LIGHT_STEP_M, "%.3f" % worst_light)


func test_a_walker_does_not_halt_at_a_change() -> void:
	_make_village(10.6, FAR_EYE)
	await _settle()
	var walker: StringName = &""
	for id: StringName in _light_ones():
		var slot: PlaceSlot = _director.slot_of(id)
		if slot.from_place != slot.to_place and slot.progress < 0.5 and _director.body_of(id).horizontal_speed() > 0.8:
			walker = id
			break
	assert_ne(walker, &"")
	var body: CombatActor = _director.body_of(walker)
	await _frames(30)
	_eye.global_position = body.global_position + Vector3(VillageLight.NEAR_IN_M - 0.5, 1.6, 0.0)
	var from: Vector3 = body.global_position
	await _frames(30)
	assert_false(_director.is_light(walker))
	var went: float = _flat(from, body.global_position)
	assert_true(went > 0.45, "%.2f m in half a second" % went)


## A light body set right by a few centimetres (it joins its way) does not count that as speed: turned full in that tick, it would slide
## on at three metres a second, its feet at a walk.
func test_a_light_one_is_never_faster_than_it_walks() -> void:
	_make_village(10.6, FAR_EYE)
	await _settle()
	var walking: int = 0
	var worst: float = 0.0
	for hour: float in [10.6, 11.95, 12.95, 16.95]:
		Clock.set_hour(hour)
		for t: int in range(60 * 20):
			await _tree.physics_frame
			for p: VillageDirector.Person in _director._people:
				if p.body == null or not p.light or p.free:
					continue
				var mps: float = p.body.horizontal_speed()
				walking += 1 if mps > 0.5 else 0
				worst = maxf(worst, mps - p.pace * VillageDirector.CATCH_UP_MAX)
	print("[LIGHT] walking=%d worst over the walk=%.2f m/s" % [walking, worst])
	assert_true(walking > 1000, "%d ticks of light walkers" % walking)
	assert_true(worst < 0.05, "%.2f m/s faster than they walk" % worst)


## Stepped aside for somebody, and a wall begins beside the way, or a bench (the inn's room): the step itself never goes into it, and
## they go on. The look ahead, which has the full body slide round what it finds, is left out: it asks for one point every few ticks.
func test_a_light_walker_aside_of_their_way_does_not_walk_into_a_wall() -> void:
	await _walk_past(3.0)


func test_nor_into_a_bench() -> void:
	await _walk_past(0.45)


## A light walker, as far aside of their way as they go, passes a box `high` metres high that stands beside the way.
func _walk_past(high: float) -> void:
	_make_village(10.6, FAR_EYE)
	await _settle()
	var p: VillageDirector.Person = null
	for id: StringName in _light_ones():
		var one: VillageDirector.Person = _director._by_id[id]
		if one.slot.from_place != one.slot.to_place and one.in_m - one.walked_m > 12.0 and not one.free:
			p = one
			break
	assert_not_null(p)
	_director.set_physics_process(false)
	p.way = PackedVector3Array([Vector3(200.0, 0.0, 0.0), Vector3(200.0, 0.0, 100.0)])
	p.out_m = 0.0
	p.in_m = 100.0
	p.walked_m = 2.0
	p.read_tick = -100000                                          # the rule has them far ahead: they walk
	p.aside = Vector3(VillageLight.ASIDE_MAX_M, 0.0, 0.0)
	var body: CombatActor = p.body
	body.global_position = Vector3(200.0 + VillageLight.ASIDE_MAX_M, 0.0, 2.0)
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.0, high, 2.0)
	shape.shape = box
	wall.add_child(shape)
	_stage.add_child(wall)
	wall.global_position = Vector3(200.0 + WALL_BESIDE_M + 0.5, high * 0.5, 4.0)
	await _frames(2)
	var nearest: float = INF
	for i: int in range(60):
		_director.levels._move(p, body, 0.1)
		if absf(body.global_position.z - 4.0) < 1.0:
			nearest = minf(nearest, 200.0 + WALL_BESIDE_M - body.global_position.x)
	assert_true(nearest >= BODY_R_M, "%.2f m from the wall's face" % nearest)
	assert_true(body.global_position.z > 6.0, "stuck at %.1f" % body.global_position.z)


## Two who go the same way, the one behind a little faster, through a passage with no room to step aside (the church door): never one inside
## the other for longer than a moment, and both come out.
func test_in_a_narrow_doorway_the_one_behind_waits() -> void:
	_make_village(10.6, FAR_EYE)
	await _settle()
	var two: Array[VillageDirector.Person] = []
	for id: StringName in _light_ones():
		var one: VillageDirector.Person = _director._by_id[id]
		if two.size() < 2 and one.slot.from_place != one.slot.to_place and not one.free:
			two.append(one)
	assert_eq(two.size(), 2)
	_director.set_physics_process(false)
	for i: int in range(2):
		var p: VillageDirector.Person = two[i]
		p.way = PackedVector3Array([Vector3(200.0, 0.0, 0.0), Vector3(200.0, 0.0, 100.0)])
		p.out_m = 0.0
		p.in_m = 100.0
		p.walked_m = 2.0 + 0.6 * i
		p.pace = 1.19 - 0.06 * i
		p.read_tick = -100000                                      # the rule has them far ahead: they walk
		p.aside = Vector3.ZERO
		p.body.global_position = Vector3(200.0, 0.0, p.walked_m)
	for side: float in [-1.0, 1.0]:
		var wall: StaticBody3D = StaticBody3D.new()
		wall.collision_layer = Layers.WORLD
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(1.0, 3.0, 16.0)
		shape.shape = box
		wall.add_child(shape)
		_stage.add_child(wall)
		wall.global_position = Vector3(200.0 + side * (WALL_BESIDE_M + 0.5), 1.5, 9.0)
	await _frames(2)
	var inside_s: float = 0.0
	var longest_s: float = 0.0
	for i: int in range(120):
		_director.levels.begin_tick(0.1, 100001 + i, _director._people)
		for p: VillageDirector.Person in two:
			_director.levels._move(p, p.body, 0.1)
		inside_s = inside_s + 0.1 if _flat(two[0].body.global_position, two[1].body.global_position) < 0.5 else 0.0
		longest_s = maxf(longest_s, inside_s)
	assert_true(longest_s < 1.0, "one inside the other for %.1f s" % longest_s)
	for p: VillageDirector.Person in two:
		assert_true(p.body.global_position.z > 14.0, "%s stuck at %.1f" % [p.id, p.body.global_position.z])


func test_after_ten_minutes_light_everybody_is_where_the_day_says() -> void:
	_make_village(8.0, FAR_EYE)
	await _settle()
	Engine.time_scale = FAST
	await _frames(int(600.0 * 60.0 / FAST))
	Engine.time_scale = 1.0
	await _frames(30)
	var checked: int = 0
	var wrong: Array[String] = []
	for id: StringName in _director.people():
		if not _director.is_light(id):
			continue
		checked += 1
		var gap: float = _flat(_director.body_of(id).global_position, _director.rule_position(id))
		if gap > 2.0:
			wrong.append("%s %.1f m" % [id, gap])
	assert_true(checked >= 8, "%d light" % checked)
	assert_true(wrong.is_empty(), str(wrong))


## A massacre: thirty who see it run. Only as many are full as the limit says, the others run light: away, no faster than a runner,
## through nothing.
func test_thirty_who_flee_stay_within_the_full_limit() -> void:
	_make_village(10.0, Vector3(0.0, 1.6, 0.0), 0, true, true)
	await _settle()
	await _frames(60)                                    # the watch gives every body its mood
	var fled: Array[StringName] = []
	var from: Dictionary[StringName, Vector3] = {}
	for id: StringName in _director.people():
		var mood: VillageMood = _watch.mood_of(id)
		if mood != null and not mood.is_watch and fled.size() < 30:
			fled.append(id)
			from[id] = _director.body_of(id).global_position
			mood.begin(VillageRules.Reaction.FLEE)
	assert_eq(fled.size(), 30)
	var most: int = 0
	var worst_step: float = 0.0
	var light_moving: Dictionary[StringName, bool] = {}
	var last: Dictionary[StringName, Vector3] = from.duplicate()
	for t: int in range(60 * 8):
		await _tree.physics_frame
		var full: int = 0
		for id: StringName in _director.people():
			if _director.body_of(id) != null and not _director.is_light(id):
				full += 1
		for id: StringName in fled:
			var body: CombatActor = _director.body_of(id)
			if body == null:
				continue
			var step: float = _flat(last[id], body.global_position)
			worst_step = maxf(worst_step, step)
			if _director.is_light(id) and step > 0.01:
				light_moving[id] = true
			last[id] = body.global_position
		if t > 30:
			most = maxi(most, full)
	var went: int = 0
	for id: StringName in fled:
		went += 1 if _director.body_of(id) == null or _flat(_director.body_of(id).global_position, from[id]) > 2.0 else 0
	print("[LIGHT] massacre: most full=%d, %d ran light, %d got away, worst step %.2f" % [most, light_moving.size(), went, worst_step])
	assert_true(most <= _director.full_limit + 2, "%d full" % most)        # two may be at a door or in the air
	assert_true(light_moving.size() >= 4, "%d ran light" % light_moving.size())
	assert_true(went >= 20, "%d got away" % went)
	assert_true(worst_step <= 0.3, "%.2f" % worst_step)


## The budget, as a ratio on this machine: sixty-six, light, cost a tick no more than twenty-four full ones (with room for a noisy
## machine). Other work on the machine only ever adds to either, and not always to both alike: measured in turn up to three times,
## the quickest of each counts.
func test_sixty_six_light_cost_no_more_than_twenty_four_full() -> void:
	var cost: Array[float] = [INF, INF]
	var bodies: Array[int] = [0, 0]
	var counts: Array[int] = [24, 66]
	var light: Array[bool] = [false, true]
	for lap: int in range(3):
		for r: int in range(2):
			Game.new_game(1)
			_places = VillageFixture.places()
			_make_village(10.0, Vector3(0.0, 1.6, 45.0), counts[r], light[r])
			await _frames(counts[r] * 7 + 300)
			var windows: Array[int] = []
			for k: int in range(7):
				var t0: int = Time.get_ticks_usec()
				await _frames(120)
				windows.append(Time.get_ticks_usec() - t0)
			windows.sort()
			cost[r] = minf(cost[r], windows[2] / 120000.0)
			var n: int = 0
			for id: StringName in _director.people():
				n += 1 if _director.body_of(id) != null else 0
			bodies[r] = n
			_free_village()
			await _frames(5)
		print("[LIGHT] budget: %d full %.2f ms/tick, %d light %.2f ms/tick, ratio %.2f" % [bodies[0], cost[0], bodies[1], cost[1], cost[1] / cost[0]])
		if cost[1] <= cost[0] * 1.25:
			break
	assert_true(bodies[0] >= 22 and bodies[1] >= 60, str(bodies))
	assert_true(cost[1] <= cost[0] * 1.25, "%.2f against %.2f" % [cost[1], cost[0]])
