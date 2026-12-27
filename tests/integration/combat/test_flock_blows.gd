class_name TestFlockBlows
extends AiTestBase
## Real swings at the flock's animals: every melee weapon, light and heavy, standing and crouched, hits the animal the view is on when
## it is within the weapon's reach, side on and head on; and not one out of reach. Nobody but a low target is served so.

const ATTACK: Array[StringName] = [InputActions.ATTACK]
const CROUCH: Array[StringName] = [InputActions.CROUCH]
const BOTH: Array[StringName] = [InputActions.CROUCH, InputActions.ATTACK]
const NONE: Array[StringName] = []

var _director: VillageDirector
var _flock: VillageFlock


func after_each() -> void:
	super.after_each()
	if _director != null:
		_director.free()
		_director = null


func _ready_world() -> void:
	await make_world(5)
	_director = VillageDirector.new()                     # never in the tree: the flock only needs one to be made
	_flock = VillageFlock.new(_director, load(VillageFlockTuning.PATH) as VillageFlockTuning)
	arena.add_child(_flock)
	_flock.set_physics_process(false)


## One goat (species 0) or sheep (1), head down grazing, at `at`.
func _animal(sheep: bool, at: Vector3, yaw: float) -> VillageFlock.Animal:
	var a: VillageFlock.Animal = _flock.animals[5 if sheep else 0]
	a.dead = false
	a.health = 9999.0
	a.at = at
	a.body = FlockBeast.make(_flock, a)
	_flock.add_child(a.body)
	a.body.global_position = at
	a.body.rotation.y = yaw
	a.body.play(&"graze")
	a.body.pose(1.5)
	return a


func _take_away(a: VillageFlock.Animal) -> void:
	a.body.free()
	a.body = null


## One swing aimed at the animal's body from `dist` metres between the middles; true when it was wounded.
func _swing(a: VillageFlock.Animal, dist: float, heavy: bool, crouch: bool) -> bool:
	var held: Array[StringName] = CROUCH if crouch else NONE
	var pressed: Array[StringName] = BOTH if crouch else ATTACK
	player.stamina.value = player.tuning.stamina_max
	player.stamina.winded_left = 0.0
	player.set_crouched(crouch)
	player.global_position = a.at + Vector3(0.0, 0.05, dist)
	player.velocity = Vector3.ZERO
	for i: int in range(20):
		player.feed(PlayerCommand.make(Vector2.ZERO, held))
		await frames(1)
	player.global_position = a.at + Vector3(0.0, 0.05, dist)
	var to: Vector3 = a.body.zones()[0].global_position - player.camera.global_position
	player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await frames(3)
	var before: float = a.health
	if heavy:
		for f: int in range(45):
			player.feed(PlayerCommand.make(Vector2.ZERO, pressed, pressed if f == 0 else NONE))
			await frames(1)
		player.feed(PlayerCommand.make(Vector2.ZERO, held))
	else:
		player.feed(PlayerCommand.make(Vector2.ZERO, held, ATTACK))
		await frames(1)
		player.feed(PlayerCommand.make(Vector2.ZERO, held))
	var guard: int = 0
	while (player.combat.is_busy() or player.combat.arms_stagger_left > 0.0) and guard < 200:
		await frames(1)
		guard += 1
	await frames(8)
	return a.health < before


func _weapon(slot: int, far_m: float) -> void:
	await _ready_world()
	player.combat.equip_slot(slot)
	await frames(40)
	var missed: Array[String] = []
	var dists: Array[float] = [0.6, far_m]
	for sheep: bool in [false, true]:
		for heavy: bool in [false, true]:
			for crouch: bool in [false, true]:
				for dist: float in dists:
					for yaw: float in [PI * 0.5, PI]:
						var a: VillageFlock.Animal = _animal(sheep, Vector3(0.0, 0.0, -3.0), yaw)
						await frames(2)
						if not await _swing(a, dist, heavy, crouch):
							missed.append("%s %s %s %.1f m %s" % ["sheep" if sheep else "goat", "heavy" if heavy else "light",
									"crouched" if crouch else "standing", dist, "side on" if yaw < 2.0 else "head on"])
						_take_away(a)
	assert_true(missed.is_empty(), "%s missed: %s" % [player.combat.weapon.id, str(missed)])
	# well past its reach (head on, the near end half a metre closer than the middle): nothing
	var far_off: VillageFlock.Animal = _animal(true, Vector3(0.0, 0.0, -3.0), PI * 0.5)
	await frames(2)
	for heavy: bool in [false, true]:
		assert_false(await _swing(far_off, player.combat.weapon.reach + 1.3, heavy, false),
				"%s %s reaches no farther than it does" % [player.combat.weapon.id, "heavy" if heavy else "light"])
	_take_away(far_off)


func test_the_knife() -> void:
	await _weapon(0, 1.0)


func test_the_pitchfork() -> void:
	await _weapon(1, 2.0)


func test_the_club() -> void:
	await _weapon(2, 1.1)


func test_the_handaxe() -> void:
	await _weapon(3, 1.0)


func test_the_sword() -> void:
	await _weapon(4, 1.4)
