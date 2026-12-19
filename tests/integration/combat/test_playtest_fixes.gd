extends TestCase
## M2-V: the bugs of the PM2 exit playtest that live in combat, input and Soul. Each test failed before its fix.
## Ire on a held clock (the yard), a Cede offerable again after the aftermath, the execute press after a shove, the combo
## buffer, blood on a child body.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SWORD_SLOT: int = 4
const PITCHFORK_SLOT: int = 1
const KNIFE_SLOT: int = 0

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree


func _setup(slot: int = SWORD_SLOT, hold_clock: bool = true) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	if not hold_clock:
		Clock.hold(CombatArena.HOLD, false)
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	for i: int in range(3):
		await _tree.physics_frame


func after_each() -> void:
	if _root != null:
		DismemberGuard.clear()
		_root.queue_free()
		_root = null
	Clock.hold(CombatArena.HOLD, false)


## The yard holds the clock, so Soul's own _process has to carry Ire.
func _soul_seconds(s: float) -> void:
	var n: int = roundi(s / DT)
	for i: int in range(n):
		Clock.advance(DT)
		Soul._process(DT)


func _step(n: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(n):
		Clock.advance(DT)
		Soul._process(DT)
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(DT)


func _hold(action: StringName, frames: int = 30) -> void:
	var held: Array[StringName] = [action]
	_step(frames, PlayerCommand.make(Vector2.ZERO, held, [] as Array[StringName]))
	_step(1)


func _press(action: StringName, n_after: int = 1) -> void:
	var held: Array[StringName] = [action]
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], held))
	_step(n_after)


func _ctx() -> CedeContext:
	var c: CedeContext = CedeContext.new()
	c.situation = Enums.CedeSituation.COMBAT
	return c


# 1. Ire on a held clock ------------------------------------------------------------------------------------------------

func test_ire_ends_after_12_seconds_while_the_clock_is_held() -> void:
	await _setup()
	assert_true(Clock.is_held(), "the yard holds the clock")
	var r: CedeResult = Soul.cede(Enums.Sin.IRE, _ctx())
	assert_true(r.ok, "the Cede is made")
	assert_true(Soul.is_in_ire(), "Ire starts")
	_soul_seconds(11.0)
	assert_true(Soul.is_in_ire(), "still burning at 11 s")
	_soul_seconds(1.3)
	assert_false(Soul.is_in_ire(), "Ire is over after 12 s although the clock never moved")
	assert_true(Soul.is_effect_active(CedeRules.IRE_EXHAUSTED), "the aftermath follows")


func test_a_second_cede_is_offered_after_the_aftermath() -> void:
	await _setup()
	Soul.cede(Enums.Sin.IRE, _ctx())
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _ctx()), Enums.CedeRefusal.ON_COOLDOWN, "not while it burns")
	_soul_seconds(14.0)
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _ctx()), Enums.CedeRefusal.ON_COOLDOWN, "not in the aftermath")
	_soul_seconds(120.0)
	assert_eq(Soul.active_effects().size(), 0, "every window closed")
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _ctx()), Enums.CedeRefusal.NONE, "offerable again")
	assert_true(Soul.cede(Enums.Sin.IRE, _ctx()).ok, "and it works")
	assert_true(Soul.is_in_ire())


# 2. no phantom Ire when the clock runs again ----------------------------------------------------------------------------

func test_no_phantom_ire_when_the_hold_ends_and_the_clock_reaches_the_stored_hour() -> void:
	await _setup()
	Clock.set_hour(23.0)
	Soul.cede(Enums.Sin.IRE, _ctx())
	_soul_seconds(200.0)
	Clock.hold(CombatArena.HOLD, false)
	var started: Array[StringName] = []
	var on_start: Callable = func(id: StringName) -> void: started.append(id)
	Soul.effect_started.connect(on_start)
	Clock.set_hour(7.0)                       # the valley hour
	_soul_seconds(2.0)
	Clock.set_hour(22.99)                     # the clock comes round to the hour of the Cede
	_soul_seconds(5.0)
	Soul.effect_started.disconnect(on_start)
	assert_false(Soul.is_in_ire(), "no Ire")
	assert_false(started.has(CedeRules.IRE_SURGE), "Ire never starts again")


# 8. R after a shove ---------------------------------------------------------------------------------------------------

func test_execute_is_accepted_during_a_shove() -> void:
	assert_true(PlayerFsm.allowed(PlayerFsm.Id.SHOVE, PlayerFsm.Id.EXECUTE), "the table allows it")
	await _setup(KNIFE_SLOT)
	var victim: StandInActor = StandInActor.spawn(_arena, _p.global_position + Vector3(0.0, 0.0, -1.5))
	await _tree.physics_frame
	await _tree.physics_frame
	victim.staggered = true
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)
	_hold(InputActions.CEDE)
	_step(3)
	assert_eq(_p.execution.candidate, victim, "a candidate in reach")
	_press(InputActions.SHOVE, 0)
	assert_eq(_p.state_id, PlayerFsm.Id.SHOVE, "shoving")
	_press(PlayerExecution.ACTION, 0)
	_step(2)
	assert_true(_p.state_id == PlayerFsm.Id.EXECUTE or victim.hits.size() > 1, "R went through, state %s" % PlayerFsm.name_of(_p.state_id))


func test_execute_press_is_buffered() -> void:
	await _setup(KNIFE_SLOT)
	var held: Array[StringName] = [PlayerExecution.ACTION]
	_p.input.ingest(PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], held), DT)
	assert_true(_p.input.buffer.has(PlayerExecution.ACTION))
	for i: int in range(12):                      # 200 ms later it is still remembered
		_p.input.buffer.ingest(PlayerCommand.new(), DT)
	assert_true(_p.input.buffer.has(PlayerExecution.ACTION), "remembered at 200 ms")
	for i: int in range(8):
		_p.input.buffer.ingest(PlayerCommand.new(), DT)
	assert_false(_p.input.buffer.has(PlayerExecution.ACTION), "forgotten after 0.25 s")


# 9. combo buffer ------------------------------------------------------------------------------------------------------

func _mash(slot: int, gap_frames: int, taps: int) -> Array[StringName]:
	await _setup(slot, false)
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 0.9)
	_p.set_look(0.0, 0.0)
	_step(10)
	var ids: Array[StringName] = []
	_p.combat.move_started.connect(func(id: StringName) -> void: ids.append(id))
	for t: int in range(taps):
		_press(InputActions.ATTACK, gap_frames - 1)
	_step(150)
	return ids


func test_mashing_every_200ms_chains_all_three_light_swings() -> void:
	var ids: Array[StringName] = await _mash(SWORD_SLOT, 12, 3)
	assert_eq(ids, [&"mv_sword_light_1", &"mv_sword_light_2", &"mv_sword_light_3"] as Array[StringName], "sword chain")


func test_mashing_every_300ms_chains_all_three_light_swings() -> void:
	var ids: Array[StringName] = await _mash(SWORD_SLOT, 18, 3)
	assert_eq(ids, [&"mv_sword_light_1", &"mv_sword_light_2", &"mv_sword_light_3"] as Array[StringName], "sword chain")


func test_mashing_every_400ms_chains_the_pitchfork() -> void:
	var ids: Array[StringName] = await _mash(PITCHFORK_SLOT, 24, 3)
	assert_eq(ids, [&"mv_pitchfork_light_1", &"mv_pitchfork_light_2", &"mv_pitchfork_light_3"] as Array[StringName], "pitchfork chain")


# 7. a child body takes no blood close-up ---------------------------------------------------------------------------------

func _wound(a: CombatActor) -> void:
	var info: HitInfo = HitInfo.new()
	info.damage = 10.0
	info.tags = Enums.TAG_SLASH
	info.direction = Vector3(0.0, 0.0, 1.0)
	info.point = a.chest()
	var result: HitResult = HitResult.new()
	result.damage_dealt = 10.0
	a._blood(info, result)


func test_blood_stains_an_adult_but_not_a_child() -> void:
	await _setup(SWORD_SLOT, false)
	BloodFx.ensure(_arena)
	var fx: BloodFx = BloodFx.instance()
	assert_not_null(fx, "BloodFx")
	var adult: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, _p.global_position + Vector3(0.0, 0.0, -6.0), _p.global_position, 0)
	var kid: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, _p.global_position + Vector3(4.0, 0.0, -6.0), _p.global_position, 1)
	await _tree.physics_frame
	kid.actor_def = kid.actor_def.duplicate() as ActorDef
	kid.actor_def.age_group = Enums.AgeGroup.CHILD
	var before: int = fx._stained.size()      # an earlier test in this worker may leave stains on its own actors
	_wound(kid)
	assert_eq(fx._stained.size(), before, "no stain and no splat on the child")
	_wound(adult)
	assert_true(fx._stained.size() > before, "the adult takes the stain")
