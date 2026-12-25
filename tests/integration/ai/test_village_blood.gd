extends AiTestBase
## M3-05: the blood on the player (game-design.md 6, 7): real blows on real people put it there, the well and the rain take it
## off, and the row "bloody by day" from the blow to the wash.

const R = VillageRules.Reaction
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const INTERACT: Array[StringName] = [InputActions.INTERACT]
const KNIFE: int = 0

var watch: VillageWatch


class ChildStub:
	extends Node

	func is_child() -> bool:
		return true


func _village(hour: float) -> void:
	await make_world(5)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(hour)
	watch = VillageWatch.make(arena)


## A real person of the village, as content/actors has them, standing. `still`: one that takes the blows where it stands.
func _person(id: StringName, at: Vector3, face: Vector3, still: bool = false) -> CombatActor:
	var def: ActorDef = Content.actor(id)
	var profile: ActorDef = Content.actor(def.combat_profile)
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.actor_def = profile
	a.brain_maker = func() -> Brain: return DummyBrain.new() if still else VillagerBrain.new()
	a.position = at                                      # before it enters: nobody is put into the player
	arena.add_child(a)
	var d: Vector3 = face - at
	a.rotation.y = atan2(-d.x, -d.z)
	if a.brain is VillagerBrain:
		(a.brain as VillagerBrain).face_yaw = a.rotation.y      # the routine turns them back to this
	await frames(20)
	return a


func _weapon(id: StringName) -> void:
	player.combat.set_loadout([Content.weapon(id)] as Array[WeaponDef], 0)
	await frames(60)


## One click of the attack; true when it landed on somebody.
func _strike() -> bool:
	var hits: Array[int] = [0]
	var seen: Callable = func(_i: HitInfo, _r: HitResult, _p: Vector3) -> void: hits[0] += 1
	player.hit_landed.connect(seen)
	player.stamina.value = player.tuning.stamina_max
	player.feed(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
	await frames(1)
	await frames(1)
	player.feed(PlayerCommand.new())
	await frames(90)
	player.hit_landed.disconnect(seen)
	return hits[0] > 0


func _blood() -> float:
	return Game.state.player.blood


func _mood(a: CombatActor) -> VillageMood:
	return watch.mood_of(a.actor_id)


func _count(flag_key: String) -> int:
	return Game.state.run.deed_counts[flag_key] if Game.state.run.deed_counts.has(flag_key) else 0


func _weather(w: Enums.Weather) -> WeatherSystem:
	var sys: WeatherSystem = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
	arena.add_child(sys)
	await frames(2)
	sys.force_weather(int(w))
	await frames(2)
	return sys


func test_how_much_a_blow_adds() -> void:
	await _village(11.0)
	var b: PlayerBlood = player.blood_on
	assert_true(b.gain(BloodFx.Kind.SLASH, false) > b.gain(BloodFx.Kind.PIERCE, false), "a cut more than a stab")
	assert_true(b.gain(BloodFx.Kind.PIERCE, false) > b.gain(BloodFx.Kind.BLUNT, false), "little for blunt")
	assert_true(b.gain(BloodFx.Kind.SLASH, true) > b.gain(BloodFx.Kind.SLASH, false), "more for a killing blow")
	var child: ChildStub = ChildStub.new()
	b.struck(child, BloodFx.Kind.SLASH, true)
	child.free()
	assert_eq(_blood(), 0.0, "none from a child")


func test_real_cuts_put_blood_on_the_player_up_to_one() -> void:
	await _village(11.0)
	await _weapon(&"wpn_knife")
	var victim: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -1.1), Vector3.ZERO, true)
	assert_true(await _strike(), "the cut lands")
	var one: float = _blood()
	assert_true(one > 0.0, "bloody after one cut: %.2f" % one)
	for i: int in range(12):
		if victim.is_dead():
			break
		await _strike()
	assert_true(victim.is_dead(), "killed by the knife")
	assert_true(_blood() > one and _blood() <= 1.0, "more, at most 1: %.2f" % _blood())
	for i: int in range(20):
		player.blood_on.struck(victim, BloodFx.Kind.SLASH, true)
	assert_eq(_blood(), 1.0, "capped")
	var shown: float = player.combat.rig.arms.mesh.get_instance_shader_parameter(BloodFx.STAIN_UNIFORM_AMOUNT)
	await frames(2)
	shown = player.combat.rig.arms.mesh.get_instance_shader_parameter(BloodFx.STAIN_UNIFORM_AMOUNT)
	assert_almost(shown, player.blood_on.tuning.blood_arms_max, 0.001, "the arms show it")
	# saved with the player and back after a load
	Game.state = GameState.from_json(Game.state.to_json())
	assert_eq(_blood(), 1.0, "comes back")
	player.blood_on.wash()
	await frames(2)
	shown = player.combat.rig.arms.mesh.get_instance_shader_parameter(BloodFx.STAIN_UNIFORM_AMOUNT)
	assert_eq(shown, 0.0, "clean arms")
	var fx: BloodFx = BloodFx.instance()
	assert_eq(fx.stain_amount(player.combat.rig), 0.0, "clean blade")


func test_a_straw_man_has_no_blood_to_give() -> void:
	await _village(23.0)
	await _weapon(&"wpn_knife")
	var straw: CombatActor = spawn(&"en_straw_man", Vector3(0.0, 0.0, -1.1))
	straw.brain = DummyBrain.new()
	straw.brain.setup(straw)
	await frames(10)
	assert_true(await _strike(), "the cut lands")
	assert_eq(_blood(), 0.0)


func test_rain_washes_out_of_doors_in_a_minute_and_drizzle_never() -> void:
	await _village(11.0)
	var sys: WeatherSystem = await _weather(Enums.Weather.DRIZZLE)
	Game.set_blood(1.0)
	for i: int in range(120):
		player.blood_on.tick(0.5)
	assert_eq(_blood(), 1.0, "drizzle washes nothing")
	sys.force_weather(int(Enums.Weather.RAIN))
	for i: int in range(59):
		player.blood_on.tick(0.5)
	assert_almost(_blood(), 1.0 - 29.5 / 60.0, 0.01, "half a minute takes half")
	sys.force_weather(int(Enums.Weather.STORM))
	for i: int in range(63):
		player.blood_on.tick(0.5)
	assert_eq(_blood(), 0.0, "a minute of rain and storm")


func test_the_well_is_held_to_wash_and_offered_only_to_the_bloody() -> void:
	await _village(11.0)
	var spot: WashSpot = WashSpot.make(&"TestWell", WashSpot.WELL_SIZE)
	arena.add_child(spot)
	spot.global_position = Vector3(0.0, 0.0, -2.4)
	player.set_look(0.0, deg_to_rad(-30.0))
	await frames(5)
	assert_false(spot.is_available(player), "clean: nothing to wash")
	Game.set_blood(0.8)
	assert_true(spot.is_available(player))
	var interactor: PlayerInteractor = null
	for c: Node in player.get_children():
		if c is PlayerInteractor:
			interactor = c as PlayerInteractor
	player.feed(PlayerCommand.make(Vector2.ZERO, INTERACT, INTERACT))
	await frames(2)
	player.feed(PlayerCommand.make(Vector2.ZERO, INTERACT, [] as Array[StringName]))
	await frames(60)
	assert_eq(interactor.held(), spot as Interactable, "the ring runs on it")
	assert_eq(_blood(), 0.8, "not yet")
	await frames(int(spot.hold_time * 60.0))
	assert_eq(_blood(), 0.0, "washed")


func test_bloody_by_day_from_the_blow_to_the_wash() -> void:
	await _village(11.0)
	await _weapon(&"wpn_sword")
	var victim: CombatActor = await _person(&"amb_01", Vector3(0.0, 0.0, -1.4), Vector3(0.0, 0.0, -9.0), true)
	player.set_look(0.0, deg_to_rad(-15.0))
	for i: int in range(8):
		if victim.is_dead():
			break
		await _strike()
	assert_true(victim.is_dead())
	assert_true(_blood() > 0.3, "%.2f" % _blood())
	victim.queue_free()
	Game.state.world.evidence.clear()                    # only the blood is left to see
	player.combat.set_loadout([] as Array[WeaponDef])
	var a: CombatActor = await _person(&"amb_02", Vector3(1.0, 0.0, -6.0), Vector3.ZERO)
	var w: CombatActor = await _person(&"amb_15", Vector3(-1.0, 0.0, -7.0), Vector3.ZERO)
	await frames(60 * 5)
	assert_true(_mood(a).history.has(int(R.STARE)), "stared at: %s" % [_mood(a).history])
	assert_true(_mood(w).history.has(int(R.ORDER)), "the watchman: %s" % [_mood(w).history])
	assert_eq(_count("deed_seen_bloody:"), 1, "once")
	await frames(60 * 5)
	assert_eq(_count("deed_seen_bloody:"), 1, "once in the hour")
	assert_false(_mood(w).is_fighting(), "blood alone is no fight by day")
	player.blood_on.wash()
	await frames(60 * 40)
	assert_eq(_mood(w).reaction, R.NONE, "nothing left to mind: %s" % [_mood(w).history])
	var again: int = _mood(a).history.size() + _mood(w).history.size()
	Clock.set_hour(14.0)
	await frames(60 * 8)
	assert_eq(_mood(a).history.size() + _mood(w).history.size(), again, "washed: left in peace")
	assert_eq(_count("deed_seen_bloody:"), 1)
