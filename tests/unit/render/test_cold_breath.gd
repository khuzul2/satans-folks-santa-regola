extends TestCase
## Breath in the cold air: the hours, the rhythm, a puff's life, the pool, who breathes, and a real villager's breath.

const BREATHING: PackedStringArray = ["brigand", "elite_brigand", "cross_bearer", "penitent", "sister", "villager", "watchman", "wolf", "zealot"]
const BREATHLESS: PackedStringArray = ["revived", "struck", "thrall", "shade", "demon", "straw_man", "elite_revived", "elite_struck"]
const STEP: float = 0.05

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()


func _t() -> ColdBreathTuning:
	return load(ColdBreathTuning.PATH) as ColdBreathTuning


func _add(node: Node) -> void:
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	_made.append(node)


func _breath() -> ColdBreath:
	var b: ColdBreath = ColdBreath.new()
	_add(b)
	b.set_process(false)
	b.hour_now = 0.0
	return b


## A body of `def_id`, 3 m before a camera that looks at it.
func _body(def_id: StringName) -> CombatActor:
	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 1.6, 3.0)
	_add(cam)
	cam.current = true
	var a: CombatActor = Content.actor(def_id).scene.instantiate() as CombatActor
	_add(a)
	a.set_physics_process(false)
	return a


## `seconds` of breath; the most puffs alive at any moment.
func _run_for(b: ColdBreath, seconds: float) -> int:
	var most: int = 0
	for i: int in range(int(seconds / STEP)):
		b.advance(STEP)
		most = maxi(most, b.alive_count())
	return most


func test_cold_by_night_noon_and_evening() -> void:
	var t: ColdBreathTuning = _t()
	for hour: float in [0.0, 3.0, 6.9, 19.0, 23.0]:
		assert_almost(ColdBreath.cold_share(hour, t), 1.0, 0.0001, str(hour))
	for hour: float in [10.0, 12.0, 15.0]:
		assert_almost(ColdBreath.cold_share(hour, t), t.day_share, 0.0001, str(hour))
	var evening: float = ColdBreath.cold_share(17.0, t)
	assert_true(evening > t.day_share and evening < 1.0, str(evening))
	var morning: float = ColdBreath.cold_share(8.5, t)
	assert_true(morning > t.day_share and morning < 1.0, str(morning))


func test_none_indoors_and_less_in_rain() -> void:
	var t: ColdBreathTuning = _t()
	assert_almost(ColdBreath.strength(0.0, 0.0, 0.0, t), 1.0)
	assert_almost(ColdBreath.strength(0.0, 0.0, 1.0, t), t.rain_factor)
	assert_almost(ColdBreath.strength(0.0, 0.25, 0.0, t), 0.75)
	assert_eq(ColdBreath.strength(0.0, 0.6, 0.0, t), 0.0)
	assert_eq(ColdBreath.strength(0.0, 1.0, 0.0, t), 0.0)


func test_exertion_quickens() -> void:
	var t: ColdBreathTuning = _t()
	assert_almost(ColdBreath.breath_period(ColdBreath.Kind.PERSON, 0.0, t), 3.8)
	assert_almost(ColdBreath.breath_period(ColdBreath.Kind.CHILD, 0.0, t), 2.8)
	assert_almost(ColdBreath.breath_period(ColdBreath.Kind.WOLF, 0.0, t), 1.6)
	assert_almost(ColdBreath.breath_period(ColdBreath.Kind.PERSON, 1.0, t), 1.5)
	var half: float = ColdBreath.breath_period(ColdBreath.Kind.PERSON, 0.5, t)
	assert_true(half > 1.5 and half < 3.8, str(half))


func test_a_puff_grows_and_fades_out() -> void:
	var t: ColdBreathTuning = _t()
	assert_almost(ColdBreath.radius_at(0.0, t), 0.03)
	assert_almost(ColdBreath.radius_at(t.life_s, t), 0.17)
	var last: float = 0.0
	for i: int in range(11):
		var radius: float = ColdBreath.radius_at(t.life_s * float(i) / 10.0, t)
		assert_true(radius > last, "grows at %d" % i)
		last = radius
	assert_eq(ColdBreath.opacity_at(0.0, t), 0.0)
	assert_almost(ColdBreath.opacity_at(t.life_s * t.rise_in, t), 1.0)
	assert_true(ColdBreath.opacity_at(t.life_s * 0.5, t) > ColdBreath.opacity_at(t.life_s * 0.8, t))
	assert_true(ColdBreath.opacity_at(t.life_s * 0.999, t) < 0.001)
	assert_eq(ColdBreath.opacity_at(t.life_s, t), 0.0)


func test_the_pool_is_bounded_and_empties_and_is_hidden_then() -> void:
	var b: ColdBreath = _breath()
	assert_false(b.visible, "nothing to draw at the start")
	for i: int in range(b.tuning.pool * 3):
		b.emit_puff(Vector3.ZERO, Vector3.FORWARD, 0.3)
	b.advance(STEP)
	assert_eq(b.alive_count(), b.tuning.pool)
	assert_true(b.visible)
	_run_for(b, b.tuning.life_s + 0.1)
	assert_eq(b.alive_count(), 0)
	assert_false(b.visible, "hidden with no puff alive")


func test_the_nine_breathe_and_the_others_do_not() -> void:
	for n: String in BREATHING:
		assert_true((load("res://content/actors/arch_%s.tres" % n) as ArchetypeDef).breathes, n)
	for n: String in BREATHLESS:
		assert_false((load("res://content/actors/arch_%s.tres" % n) as ArchetypeDef).breathes, n)


func test_a_villager_breathes_outdoors_from_the_mouth() -> void:
	var a: CombatActor = _body(&"en_villager")
	var b: ColdBreath = _breath()
	assert_true(ColdBreath.can_breathe(a))
	var most: int = 0
	var born: Vector3 = Vector3.INF
	for i: int in range(200):
		b.advance(STEP)
		most = maxi(most, b.alive_count())
		if born == Vector3.INF and b.alive_count() > 0:
			born = b.newest_puff().at
	assert_true(most >= b.tuning.puffs_least, "puffs: %d" % most)
	var head: Vector3 = (a.skeleton.global_transform * a.skeleton.get_bone_global_pose(a.skeleton.find_bone(CombatActor.HEAD_BONE))).origin
	assert_true(born.distance_to(head) < 0.2, "born at %s, head at %s" % [born, head])
	assert_true((born - head).dot(a.forward()) > 0.05, "in front of the face")


func test_the_player_breathes_before_the_eye_and_harder_when_spent() -> void:
	var player: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	_add(player)
	player.set_physics_process(false)
	player.camera.current = true
	player.refill_stamina()                    # a player starts with what the state holds, and an earlier test may have spent it
	var b: ColdBreath = _breath()
	b.advance(STEP)
	var born: Vector3 = b.newest_puff().at
	var local: Vector3 = player.camera.global_transform.affine_inverse() * born
	assert_almost(local.z, -b.tuning.player_ahead_m, 0.01, "ahead of the eye")
	assert_almost(local.y, -b.tuning.player_down_m, 0.01, "below it")
	assert_almost(b.newest_puff().strength, b.tuning.player_rest_opacity, 0.001, "faint at rest")
	_run_for(b, 5.0)
	player.stamina.value = 0.0
	_run_for(b, 3.0)
	assert_almost(b.newest_puff().strength, b.tuning.player_hard_opacity, 0.001, "stronger when spent")


func test_no_puff_indoors() -> void:
	_body(&"en_villager")
	var b: ColdBreath = _breath()
	b.inside = 1.0
	assert_eq(_run_for(b, 10.0), 0)


func test_a_body_in_a_house_shows_none_from_outside() -> void:
	_body(&"en_villager")
	var house: InsideVolume = InsideVolume.new()
	house.size = Vector3(4.0, 5.0, 4.0)
	_add(house)
	assert_eq(_run_for(_breath(), 10.0), 0)


func test_none_while_the_dream_is_shown() -> void:
	var light: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	light.follow_clock = false
	_add(light)
	_body(&"en_villager")
	light.force_state(Enums.Weather.CLEAR, 1)
	light.apply_hour(0.0, 0.0)
	var b: ColdBreath = _breath()
	b.controller = light
	assert_true(_run_for(b, 6.0) > 0, "outdoors at night")
	light.push_override(Environment.new())
	_run_for(b, 2.0)
	assert_eq(_run_for(b, 6.0), 0)


func test_a_wolf_breathes_from_its_muzzle() -> void:
	var a: CombatActor = _body(&"en_wolf_timber")
	var b: ColdBreath = _breath()
	var born: Vector3 = Vector3.INF
	for i: int in range(100):
		b.advance(STEP)
		if born == Vector3.INF and b.alive_count() > 0:
			born = b.newest_puff().at
	var head: Vector3 = (a.skeleton.global_transform * a.skeleton.get_bone_global_pose(a.skeleton.find_bone(CombatActor.HEAD_BONE))).origin
	assert_true((born - head).dot(a.forward()) > 0.1, "born at %s, head at %s" % [born, head])


func test_the_hidden_the_downed_and_the_freed_do_not_breathe() -> void:
	var a: CombatActor = _body(&"en_villager")
	var b: ColdBreath = _breath()
	a.visible = false
	assert_false(ColdBreath.can_breathe(a), "hidden")
	a.visible = true
	a.body = CombatActor.Body.KNOCKDOWN
	assert_false(ColdBreath.can_breathe(a), "down")
	a.body = CombatActor.Body.DEAD
	assert_false(ColdBreath.can_breathe(a), "dead")
	assert_eq(_run_for(b, 8.0), 0)
	a.body = CombatActor.Body.LIVE
	assert_true(_run_for(b, 8.0) > 0)
	a.free()
	_run_for(b, 3.0)
	assert_eq(b.alive_count(), 0, "a freed body leaves no new breath")
