extends TestCase
## M2-K: Cede to Ire in combat and executions. The prompt in a losing fight, the Cede key, the modifiers applied and removed
## (melee x2, stagger 0, heavy swings break shields), exhaustion afterwards, the blood trail, and executions: only during Ire,
## only on a staggered or downed adult, never on a child, cut chosen by the weapon class.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const KNIFE_SLOT: int = 0
const CLUB_SLOT: int = 2
const AXE_SLOT: int = 3
const SWORD_SLOT: int = 4

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _offered: int = 0
var _withdrawn: int = 0
var _focus: Array[StringName] = []
var _started: Array[StringName] = []
var _ended: Array[StringName] = []
var _executed: Array[StringName] = []


func _setup() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)       # the arena holds the clock; Ire runs on it
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(SWORD_SLOT)
	for i: int in range(3):
		await _tree.physics_frame
	_offered = 0
	_withdrawn = 0
	_focus.clear()
	_started.clear()
	_ended.clear()
	_executed.clear()
	Bus.cede_offered.connect(_on_offered)
	Bus.cede_withdrawn.connect(_on_withdrawn)
	Bus.focus_changed.connect(_on_focus)
	Soul.effect_started.connect(_on_started)
	Soul.effect_ended.connect(_on_ended)
	_p.executed.connect(_on_executed)
	_step(40)


func after_each() -> void:
	Difficulty.forced = null
	if Bus.cede_offered.is_connected(_on_offered):
		Bus.cede_offered.disconnect(_on_offered)
	if Bus.cede_withdrawn.is_connected(_on_withdrawn):
		Bus.cede_withdrawn.disconnect(_on_withdrawn)
	if Bus.focus_changed.is_connected(_on_focus):
		Bus.focus_changed.disconnect(_on_focus)
	if Soul.effect_started.is_connected(_on_started):
		Soul.effect_started.disconnect(_on_started)
	if Soul.effect_ended.is_connected(_on_ended):
		Soul.effect_ended.disconnect(_on_ended)
	if _root != null:
		DismemberGuard.clear()
		_root.queue_free()
		_root = null


func _on_offered(_sin: Enums.Sin, _brink: bool) -> void:
	_offered += 1


func _on_withdrawn() -> void:
	_withdrawn += 1


func _on_focus(key: StringName) -> void:
	_focus.append(key)


func _on_started(id: StringName) -> void:
	_started.append(id)


func _on_ended(id: StringName) -> void:
	_ended.append(id)


func _on_executed(_target: Node, kind: StringName) -> void:
	_executed.append(kind)


## Steps the player and the clock together (Ire runs on world seconds).
func _step(n: int, cmd: PlayerCommand = null, dt: float = DT) -> void:
	for i: int in range(n):
		Clock.advance(dt)
		Soul.update_effects()
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		_p._physics_process(dt)


func _hold(action: StringName, frames: int = 30) -> void:
	var held: Array[StringName] = [action]
	_step(frames, PlayerCommand.make(Vector2.ZERO, held, [] as Array[StringName]))
	_step(1)


func _press(action: StringName) -> void:
	var held: Array[StringName] = [action]
	_step(1, PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], held))
	_step(1)


func _strike(severity: int, stagger: float = 0.0) -> HitResult:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"test_attacker"
	info.severity = severity
	info.stagger = stagger
	info.point = _p.camera.global_position + Vector3(0.0, -0.2, -0.6)
	var result: HitResult = CombatRules.resolve(info, _p.defender_state(), _p.combat.rules)
	_p.apply_hit(info, result)
	return result


func _lose_the_fight() -> void:
	_p.wounds._set_points(5)
	_p.wounds.note_combat()
	_step(2)


func _cede() -> void:
	_lose_the_fight()
	_hold(InputActions.CEDE)


func test_prompt_in_a_losing_fight_then_cede_starts_ire() -> void:
	await _setup()
	_strike(1)
	_step(5)
	assert_eq(_offered, 0, "one wound is not a losing fight")
	_lose_the_fight()
	assert_eq(_offered, 1, "the prompt shows at Major in combat")
	assert_true(_p.ire.offered)
	_hold(InputActions.CEDE)
	assert_true(Soul.is_in_ire(), "Ire is on")
	assert_true(_started.has(CedeRules.IRE_SURGE))
	assert_eq(_withdrawn, 1, "prompt withdrawn")
	assert_almost(Soul.effect_time_left(CedeRules.IRE_SURGE), 12.0, 0.2, "12 s")
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 1, "the Cede counted")


func test_a_tap_does_not_cede_and_a_hold_fills_then_cedes() -> void:
	await _setup()
	_lose_the_fight()
	_press(InputActions.CEDE)
	_step(5)
	assert_false(Soul.is_in_ire(), "one tap is not a Cede")
	assert_almost(_p.ire.hold_fraction(), 0.0, 0.01, "and leaves no fill")
	var held: Array[StringName] = [InputActions.CEDE]
	_step(12, PlayerCommand.make(Vector2.ZERO, held, [] as Array[StringName]))
	assert_almost(_p.ire.hold_fraction(), 0.5, 0.1, "0.2 s of 0.4 s is half the fill")
	assert_false(Soul.is_in_ire(), "not yet")
	_step(1)                                        # released: the fill starts over
	assert_almost(_p.ire.hold_fraction(), 0.0, 0.01, "release resets the hold")
	_hold(InputActions.CEDE)
	assert_true(Soul.is_in_ire(), "0.4 s held cedes")


func test_the_offer_is_withdrawn_when_the_player_goes_down() -> void:
	await _setup()
	_lose_the_fight()
	assert_true(_p.ire.offered, "offered while fighting")
	var w: int = _withdrawn
	_p.wounds._set_points(9)
	_p.request_state(PlayerFsm.Id.DOWN)
	_step(2)
	assert_false(_p.ire.offered, "no offer while down")
	assert_eq(_withdrawn, w + 1, "the prompt was withdrawn")


func test_no_prompt_out_of_combat_and_without_a_losing_fight() -> void:
	await _setup()
	_p.wounds._set_points(5)
	_p.wounds.since_combat_s = 30.0
	_step(5)
	assert_eq(_offered, 0, "out of combat: no prompt")
	_p.wounds.note_combat()
	_step(3)
	assert_eq(_offered, 1, "in combat: prompt")
	_step(60 * 8)
	assert_eq(_withdrawn, 1, "fight over: prompt withdrawn after the hold time")
	_hold(InputActions.CEDE)
	assert_false(Soul.is_in_ire(), "no Cede without the prompt")


func test_ire_modifiers_applied_and_removed_and_exhaustion_follows() -> void:
	await _setup()
	assert_almost(Soul.modifier(&"melee_damage"), 1.0, 0.0001)
	assert_almost(Soul.modifier(&"stagger_taken"), 1.0, 0.0001)
	_cede()
	assert_almost(Soul.modifier(&"melee_damage"), 2.0, 0.0001, "melee x2")
	assert_almost(Soul.modifier(&"stagger_taken"), 0.0, 0.0001, "no stagger")
	# no stagger: a poise-breaking blow does not move the player
	var r: HitResult = _strike(1, 100.0)
	assert_true(r.stagger_s > 0.0, "the rule would stagger")
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "but Ire takes no stagger")
	assert_true(_p.wounds.poise >= 99.0, "poise is not spent in Ire")
	# the player's blows are marked Ire (once doubled: the Soul x2 is not applied on top of CombatRules' x2)
	_step(60 * 12)
	assert_false(Soul.is_in_ire(), "Ire ended after 12 s")
	assert_true(_ended.has(CedeRules.IRE_SURGE))
	assert_almost(Soul.modifier(&"melee_damage"), 1.0, 0.0001, "melee back to x1")
	assert_almost(Soul.modifier(&"stagger_taken"), 1.0, 0.0001, "stagger back")
	assert_almost(_p.stamina.value, 0.0, 0.0001, "stamina 0 on the spot")
	assert_almost(Soul.modifier(&"stamina_regen"), 0.0, 0.0001, "no regeneration for 4 s")
	_step(60 * 3)
	assert_true(_p.stamina.value <= 0.001, "still 0 after 3 s: %.2f" % _p.stamina.value)
	_step(60 * 2)
	assert_almost(Soul.modifier(&"stamina_regen"), 0.5, 0.0001, "half regeneration for 20 s")
	assert_true(_p.stamina.value > 0.0, "regenerating again: %.2f" % _p.stamina.value)
	_step(60 * 21)
	assert_almost(Soul.modifier(&"stamina_regen"), 1.0, 0.0001, "back to normal")
	# a second Cede is refused while it lasts (cooldown): no prompt, nothing
	print("[IRE] modifiers on and off, exhaustion ok")


func _empty_the_bar() -> void:
	_p.stamina.value = 0.0
	_p.stamina.winded_left = _p.tuning.winded_s
	_p.stamina.since_spend = 0.0


func test_cede_fills_the_bar_over_the_wound_cap_and_ends_winded() -> void:
	await _setup()
	_lose_the_fight()
	var seen: Array[float] = []
	var on_stamina: Callable = func(r: float, _w: bool) -> void: seen.append(r)
	_empty_the_bar()
	_step(1)
	Bus.stamina_changed.connect(on_stamina)
	var r: CedeResult = _p.ire.cede()
	Bus.stamina_changed.disconnect(on_stamina)
	assert_true(r.ok, "ceded")
	assert_almost(_p.stamina.ratio(), 1.0, 0.0001, "full at once")
	assert_false(_p.stamina.is_winded(), "no longer winded")
	var told: float = seen[-1] if not seen.is_empty() else -1.0
	assert_almost(told, 1.0, 0.0001, "the HUD was told: %s" % str(seen))
	_step(20)
	assert_almost(_p.stamina.ratio(), 1.0, 0.0001, "the wound cap does not cut it back")
	_press(InputActions.ATTACK)
	assert_eq(_p.state_id, PlayerFsm.Id.ATTACK, "strikes at once")


## A light blow, a dodge and a shove, each from a full bar: what each took.
func _three_costs() -> Array[float]:
	var out: Array[float] = []
	var actions: Array[StringName] = [InputActions.ATTACK, InputActions.DODGE, InputActions.SHOVE]
	for action: StringName in actions:
		_step(90)
		_p.stamina.value = 70.0             # under the wound cap, so that only the price moves the bar
		_p.stamina.winded_left = 0.0
		_p.stamina.since_spend = 0.0
		_press(action)
		out.append(70.0 - _p.stamina.value)
	_step(90)
	return out


func test_in_ire_every_cost_is_a_quarter_of_the_difficulty_price() -> void:
	await _setup()
	var light: float = _p.combat.move_of(_p.combat.weapon, 0).stamina
	var list: Array[float] = [light, _p.tuning.dodge_cost, _p.tuning.shove_cost]
	for level: int in [1, 0]:                  # Medium, Easy
		Game.new_game(1)
		_p.wounds._set_points(0)
		Difficulty.forced = Difficulty.def_of(level)
		var price: float = Difficulty.now().stamina_cost_mult
		var plain: Array[float] = _three_costs()
		_cede()
		assert_true(Soul.is_in_ire(), "Ire on level %d" % level)
		var ire: Array[float] = _three_costs()
		assert_true(Soul.is_in_ire(), "all three inside the surge")
		for i: int in range(3):
			assert_almost(plain[i], list[i] * price, 0.01, "level %d, action %d outside Ire" % [level, i])
			assert_almost(ire[i], list[i] * price * 0.25, 0.01, "level %d, action %d in Ire" % [level, i])
	assert_almost(Difficulty.now().stamina_cost_mult, 0.5, 0.0001, "the last level was Easy")


## A severity 2 blow on a raised guard with `left` stamina: the result.
func _block_with(left: float) -> HitResult:
	_p.combat.equip_slot(KNIFE_SLOT)
	var held: Array[StringName] = [InputActions.BLOCK]
	_step(1)
	_step(1, PlayerCommand.make(Vector2.ZERO, held, held))
	_step(30, PlayerCommand.make(Vector2.ZERO, held))
	assert_eq(_p.state_id, PlayerFsm.Id.BLOCK, "guard up")
	_p.stamina.value = left
	_p.stamina.winded_left = 0.0
	return _strike(2)


func test_in_ire_a_block_holds_where_its_quarter_price_fits() -> void:
	await _setup()
	Difficulty.forced = Difficulty.def_of(1)
	var full: float = 2.0 * _p.combat.rules.block_stamina_per_severity
	_cede()
	var held: HitResult = _block_with(full * 0.25 + 1.0)
	assert_eq(held.outcome, Enums.HitOutcome.BLOCKED)
	assert_ne(held.reaction, Enums.Reaction.GUARD_BREAK, "the quarter price fits")
	assert_eq(held.severity, 1)
	assert_almost(_p.stamina.value, 1.0, 0.01, "paid a quarter")
	var broken: HitResult = _block_with(full * 0.25 - 1.0)
	assert_eq(broken.reaction, Enums.Reaction.GUARD_BREAK, "not even the quarter price")
	assert_eq(broken.severity, 2)
	assert_almost(_p.stamina.value, 0.0, 0.0001, "a broken block takes what is left")


func test_after_the_surge_the_bar_is_empty_and_the_cap_and_price_are_back() -> void:
	await _setup()
	Difficulty.forced = Difficulty.def_of(1)
	_cede()
	_step(60 * 13)
	assert_false(Soul.is_in_ire())
	assert_almost(_p.stamina.value, 0.0, 0.0001, "spent")
	assert_almost(_p.stamina_cost_mult(), 1.0, 0.0001, "the normal price")
	_p.stamina.value = 100.0
	_step(1)
	var cap: float = _p.tuning.stamina_max * PlayerRules.max_stamina_factor(_p.tuning, Game.state.player.wound_points)
	assert_true(cap < _p.tuning.stamina_max, "still wounded enough to be capped")
	assert_almost(_p.stamina.value, cap, 0.0001, "the wound cap is back")


## One tick of the rampage: the bar and the breath are only watched while the surge lasts.
func _rampage_tick(cmd: PlayerCommand, seen: Dictionary[StringName, float]) -> void:
	_step(1, cmd)
	if not Soul.is_in_ire():
		return
	seen[&"lowest"] = minf(seen[&"lowest"], _p.stamina.ratio())
	if _p.stamina.is_winded():
		seen[&"winded"] = 1.0


func test_the_rampage_full_heavy_club_blows_for_12_s_never_wind() -> void:
	await _setup()
	Difficulty.forced = Difficulty.def_of(1)
	_p.combat.equip_slot(CLUB_SLOT)
	_step(30)
	_cede()
	var attack: Array[StringName] = [InputActions.ATTACK]
	var seen: Dictionary[StringName, float] = {&"lowest": 1.0, &"winded": 0.0}
	var blows: int = 0
	while Soul.is_in_ire():
		_rampage_tick(PlayerCommand.make(Vector2.ZERO, attack, attack), seen)
		for i: int in range(40):                    # held to the full charge, then let go
			_rampage_tick(PlayerCommand.make(Vector2.ZERO, attack), seen)
		if not Soul.is_in_ire():
			break
		assert_eq(_p.combat.move.kind, Enums.MoveKind.HEAVY, "a heavy blow")
		assert_almost(_p.combat.charge, 1.0, 0.0001, "fully charged")
		var n: int = 0
		while _p.state_id != PlayerFsm.Id.FREE and n < 120 and Soul.is_in_ire():
			_rampage_tick(null, seen)
			n += 1
		if Soul.is_in_ire():
			blows += 1
	print("[IRE] rampage: %d full heavy club blows, lowest bar %.2f" % [blows, seen[&"lowest"]])
	assert_true(blows >= 6, "one after another: %d" % blows)
	assert_almost(seen[&"winded"], 0.0, 0.0001, "never winded")


func test_ire_blows_are_marked_double_once_and_break_shields() -> void:
	await _setup()
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 0.85)
	_p.set_look(0.0, 0.0)
	_p.combat.equip_slot(KNIFE_SLOT)
	_step(30)
	var plain: HitInfo = _swing_once(post)
	assert_not_null(plain)
	assert_false(plain.is_ire, "not Ire")
	var normal_damage: float = plain.damage
	_cede()
	_step(60)
	post.last_info = null
	var ire_info: HitInfo = _swing_once(post)
	assert_not_null(ire_info)
	assert_true(ire_info.is_ire, "blow marked Ire")
	assert_almost(ire_info.damage, normal_damage, 0.01, "raw damage unchanged: Ire x2 is applied once, by CombatRules")
	var armoured: DefenderState = DefenderState.new()
	armoured.health = 1000.0
	var doubled: float = CombatRules.npc_damage(ire_info, armoured, _p.combat.rules)
	assert_almost(doubled, normal_damage * 2.0, 0.01, "x2 in the end, not x4")
	var shielded: DefenderState = DefenderState.new()
	shielded.blocking = true
	shielded.guard = 100.0
	shielded.block_age_s = 99.0
	var light: HitInfo = HitInfo.new()
	light.kind = Enums.MoveKind.LIGHT
	light.damage = 10.0
	light.is_ire = true
	assert_eq(CombatRules.resolve(light, shielded, _p.combat.rules).reaction, Enums.Reaction.GUARD_BREAK, "Ire breaks shields")
	light.is_ire = false
	assert_ne(CombatRules.resolve(light, shielded, _p.combat.rules).reaction, Enums.Reaction.GUARD_BREAK, "a light blow outside Ire does not")


func _swing_once(post: TrainingPost) -> HitInfo:
	post.last_info = null
	_p.stamina.value = 100.0
	_p.stamina.winded_left = 0.0
	_step(1, PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	_step(50)
	_p.stamina.value = 100.0
	_step(30)
	return post.last_info


func test_blood_trail_is_laid_during_ire_and_for_60_seconds_after() -> void:
	await _setup()
	_cede()
	var fwd: Vector2 = Vector2(0.0, 1.0)
	_step(70, PlayerCommand.make(fwd))
	assert_true(_p.trail.count() >= 2, "drops laid while running in Ire: %d" % _p.trail.count())
	var n_ire: int = _p.trail.points_from(BloodTrail.SOURCE_IRE).size()
	assert_true(n_ire >= 2, "Ire drops: %d" % n_ire)
	_step(60 * 14)     # surge over (12 s): the 60 s window runs
	assert_false(Soul.is_in_ire())
	assert_true(Soul.is_effect_active(CedeRules.IRE_TRAIL), "trail window open")
	var before: int = _p.trail.count()
	_step(60 * 2, PlayerCommand.make(Vector2(0.0, -1.0)))
	assert_true(_p.trail.count() > before or before >= _p.trail.max_points, "keeps laying after the surge")
	var near: Vector3 = _p.trail.newest_near(_p.global_position, 5.0)
	print("[IRE] trail count %d player %s near %s last %s" % [_p.trail.count(), str(_p.global_position), str(near), str(_p.trail.points().back())])
	assert_ne(near, BloodTrail.NONE, "a tracker standing near finds a drop")
	assert_true(_p.trail.nearest_to(_p.global_position + Vector3(500.0, 0.0, 0.0), 5.0) == BloodTrail.NONE, "none far away")
	assert_true(_p.trail.get_groups().has(BloodTrail.GROUP), "in the blood_trail group for the AI")
	_step(60 * 62)
	assert_false(Soul.is_effect_active(CedeRules.IRE_TRAIL), "window closed after 60 s")
	_step(60 * 62)
	assert_eq(_p.trail.points_from(BloodTrail.SOURCE_IRE).size(), 0, "Ire drops older than 60 s are gone")
	assert_true(_p.trail.points_from(BloodTrail.SOURCE_WOUND).size() > 0, "the Major wound still bleeds its own trail")


func test_execution_only_during_ire_and_on_staggered_adults() -> void:
	await _setup()
	var victim: StandInActor = StandInActor.spawn(_arena, _p.global_position + Vector3(0.0, 0.0, -1.8))
	await _tree.physics_frame
	await _tree.physics_frame
	victim.staggered = true
	_step(5)
	assert_null(_p.execution.candidate, "no execution outside Ire")
	_press(PlayerExecution.ACTION)
	assert_ne(_p.state_id, PlayerFsm.Id.EXECUTE, "pressing it outside Ire does nothing")
	assert_eq(victim.hits.size(), 0)
	_cede()
	_step(3)
	assert_eq(_p.execution.candidate, victim, "a staggered adult in reach is the candidate")
	assert_true(_focus.has(PlayerExecution.PROMPT_KEY), "prompt shown")
	victim.staggered = false
	_step(3)
	assert_null(_p.execution.candidate, "a healthy enemy cannot be executed")
	assert_eq(_focus.back(), &"", "prompt cleared")
	victim.down = true
	_step(3)
	assert_eq(_p.execution.candidate, victim, "a downed one can")
	victim.global_position = _p.global_position + Vector3(0.0, 0.0, -6.0)
	await _tree.physics_frame
	_step(3)
	assert_null(_p.execution.candidate, "out of reach")


func test_execution_never_on_a_child() -> void:
	await _setup()
	var kid: StandInActor = StandInActor.spawn(_arena, _p.global_position + Vector3(0.0, 0.0, -1.6), true)
	await _tree.physics_frame
	await _tree.physics_frame
	kid.staggered = true
	kid.down = true
	_cede()
	_step(5)
	assert_null(_p.execution.candidate, "a child is never a candidate")
	assert_false(PlayerExecution.is_valid_victim(kid))
	_press(PlayerExecution.ACTION)
	_step(90)
	assert_eq(_executed.size(), 0, "nothing executed")
	assert_eq(kid.hits.size(), 0, "no blow")
	assert_eq(kid.dismemberment.severed_mask, 0, "no cut")
	# also with the child flag only on the ActorDef (the receiver offers no is_child)
	var kid2: StandInActor = StandInActor.spawn(_arena, _p.global_position + Vector3(0.0, 0.0, -1.6), false)
	kid2.dismemberment.actor_def.age_group = Enums.AgeGroup.CHILD
	kid2.staggered = true
	assert_false(PlayerExecution.is_valid_victim(kid2), "the ActorDef decides too")


func _execute_with(slot: int) -> StandInActor:
	_p.combat.equip_slot(slot)
	var victim: StandInActor = StandInActor.spawn(_arena, _p.global_position + Vector3(0.0, 0.0, -1.9))
	return victim


func test_execution_cuts_by_weapon_class() -> void:
	await _setup()
	var cases: Array[Dictionary] = [
		{"slot": SWORD_SLOT, "kind": DismemberRules.EXECUTE_DECAPITATE, "bits": 1 << DismemberRules.HEAD},
		{"slot": AXE_SLOT, "kind": DismemberRules.EXECUTE_LIMBS, "bits": 0},
		{"slot": CLUB_SLOT, "kind": PlayerExecution.KIND_CRUSH, "bits": 0},
	]
	for c: Dictionary in cases:
		var slot: int = c["slot"]
		var kind: StringName = c["kind"]
		var bits: int = c["bits"]
		_p.set_look(0.0, 0.0)
		_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
		var victim: StandInActor = _execute_with(slot)
		await _tree.physics_frame
		await _tree.physics_frame
		victim.staggered = true
		if not Soul.is_in_ire():
			_cede()
		_step(3)
		assert_eq(_p.execution.candidate, victim, "target found for slot %d" % slot)
		_press(PlayerExecution.ACTION)
		assert_eq(_p.state_id, PlayerFsm.Id.EXECUTE, "execution begins")
		_step(90)
		assert_eq(_p.state_id, PlayerFsm.Id.FREE, "and ends")
		assert_eq(_executed.back(), kind, "kind for slot %d" % slot)
		assert_true(victim.dead, "the receiver was killed by an EXECUTION hit")
		var last: HitInfo = victim.hits.back()
		assert_eq(last.kind, Enums.MoveKind.EXECUTION)
		assert_true(last.is_ire)
		var mask: int = victim.dismemberment.severed_mask
		if kind == DismemberRules.EXECUTE_DECAPITATE:
			assert_true((mask & bits) != 0, "head severed (mask %x)" % mask)
			assert_true(victim.dismemberment.dead_by_sever)
		elif kind == DismemberRules.EXECUTE_LIMBS:
			assert_true(mask != 0 and (mask & (1 << DismemberRules.HEAD)) == 0, "limbs off, head on (mask %x)" % mask)
		else:
			assert_eq(mask, 0, "a club crushes: nothing is severed")
		victim.queue_free()
		DismemberGuard.clear()
		_step(5)
		print("[EXEC] slot %d kind %s mask %x" % [slot, kind, mask])


func test_an_execution_books_the_ire_deed() -> void:
	await _setup()
	var booked: Array[StringName] = []
	var on_deed: Callable = func(d: Deed) -> void: booked.append(d.id)
	Bus.deed_committed.connect(on_deed)
	var victim: StandInActor = _execute_with(SWORD_SLOT)
	await _tree.physics_frame
	await _tree.physics_frame
	victim.staggered = true
	_cede()
	_step(3)
	_press(PlayerExecution.ACTION)
	_step(90)
	Bus.deed_committed.disconnect(on_deed)
	assert_eq(_executed.size(), 1, "executed")
	assert_eq(booked.count(&"deed_execution_ire"), 1, "deed_execution_ire booked once: %s" % str(booked))


func test_an_execution_does_not_cut_when_ire_ended_before_the_strike() -> void:
	await _setup()
	var booked: Array[StringName] = []
	var on_deed: Callable = func(d: Deed) -> void: booked.append(d.id)
	Bus.deed_committed.connect(on_deed)
	var victim: StandInActor = _execute_with(SWORD_SLOT)
	await _tree.physics_frame
	await _tree.physics_frame
	victim.staggered = true
	_cede()
	_step(3)
	_press(PlayerExecution.ACTION)
	assert_eq(_p.state_id, PlayerFsm.Id.EXECUTE, "execution begun")
	Clock.advance(3600.0)                      # Ire is long over by the strike
	Soul.update_effects()
	assert_false(Soul.is_in_ire(), "Ire ended")
	_step(90)
	Bus.deed_committed.disconnect(on_deed)
	assert_eq(victim.dismemberment.severed_mask, 0, "nothing was cut")
	var last: HitInfo = victim.hits.back()
	assert_false(last.is_ire, "the blow is not an Ire blow")
	assert_eq(booked.count(&"deed_execution_ire"), 0, "no Ire deed either")
