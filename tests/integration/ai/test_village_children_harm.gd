extends AiTestBase
## Children (game-design.md 12.3; studio/village/plan-children.md): nothing hurts them while the setting is off, they never
## fight or call the watch, they run to a parent or home, and from seven they are witnesses. A child body is a villager's
## with a copy of its ActorDef made a child.

const R = VillageRules.Reaction
const TMP: String = "user://village_children_test"


## A villager's brain with the seam and no routine of its own.
class StillBrain:
	extends VillagerBrain

	func tick(delta: float) -> void:
		if mood != null and mood.call(&"tick", delta):
			return
		actor.play(&"idle")


var watch: VillageWatch
var _was_setting: bool = false
var _added: bool = false


func before_each() -> void:
	_was_setting = Settings.children_can_be_harmed
	Settings.children_can_be_harmed = false
	DirAccess.make_dir_recursive_absolute(TMP)
	for folder: String in DirAccess.get_directories_at(TMP):     # definitions of an earlier test
		for f: String in DirAccess.get_files_at(TMP.path_join(folder)):
			DirAccess.remove_absolute(TMP.path_join(folder).path_join(f))


func after_each() -> void:
	super.after_each()
	Settings.children_can_be_harmed = _was_setting
	VillageKin.finder = Callable()
	if _added:
		Content.load_dir(Content.ROOT)
		_added = false


func _village(hour: float = 10.0) -> void:
	await make_world(5)
	player.combat.set_loadout([] as Array[WeaponDef])
	Clock.set_hour(hour)
	watch = VillageWatch.make(arena)


## Each definition in a folder of its own, so that none is loaded twice.
func _define(def: ActorDef) -> void:
	if Content.has_def(def.id):
		return
	var folder: String = TMP.path_join(String(def.id))
	DirAccess.make_dir_recursive_absolute(folder)
	ResourceSaver.save(def, "%s/%s.tres" % [folder, def.id])
	Content.load_dir(folder, false)
	_added = true


## `years` 0: a grown villager.
func _person(id: StringName, at: Vector3, face: Vector3, years: int = 0, infant: bool = false) -> CombatActor:
	var def: ActorDef = (Content.actor(&"en_villager")).duplicate() as ActorDef
	def.id = id
	def.age_years = years
	def.infant = infant
	def.weapon_id = &""
	if years > 0 or infant:
		def.age_group = Enums.AgeGroup.CHILD
	_define(def)
	var a: CombatActor = Content.actor(&"en_villager").scene.instantiate() as CombatActor
	a.fixed_id = id
	a.civil = true
	a.actor_def = Content.actor(id)
	a.brain_maker = func() -> Brain: return StillBrain.new()
	arena.add_child(a)
	a.global_position = at
	var d: Vector3 = face - at
	a.rotation.y = atan2(-d.x, -d.z)
	await frames(20)
	return a


func _mood(a: CombatActor) -> VillageMood:
	return watch.mood_of(a.actor_id)


func _everything(a: CombatActor) -> void:
	blow(a, hit_info(500.0, 100.0, Enums.BodyPart.HEAD, Enums.MoveKind.HEAVY))
	var h: HitResult = HitResult.new()
	h.damage_dealt = 500.0
	h.killed = true
	a.apply_hit(hit_info(500.0, 100.0, Enums.BodyPart.HEAD), h)
	a.apply_fire(1000.0, 1.0)
	a.apply_bleed(1000.0, 5.0)
	a.knock_down(Vector3.FORWARD)
	a.apply_knockback(Vector3.FORWARD, 3.0)
	a.apply_stagger(2.0)
	a.die(null)
	Game.kill_npc(a.actor_id, &"player", 0)


func test_off_nothing_hurts_or_moves_a_child() -> void:
	await _village()
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(0.0, 0.05, -4.0), Vector3.ZERO, 9)
	var health: float = kid.health
	var at: Vector3 = kid.global_position
	_everything(kid)
	await frames(30)
	assert_true(kid.is_alive())
	assert_almost(kid.health, health, 0.001)
	assert_eq(kid.body, CombatActor.Body.LIVE)
	assert_eq(kid.hits_taken, 0)
	assert_true(kid.global_position.distance_to(at) < 0.3 or _mood(kid).reaction == R.FLEE, "not thrown")
	assert_true(Game.npc(&"amb_t_kid").alive)
	for z: HitZone in kid.zones:
		assert_null(z.receiver(), "shots, swings, shoves and fire meet nobody")


func test_on_a_child_is_hurt_and_switching_off_protects_at_once() -> void:
	await _village()
	Settings.children_can_be_harmed = true
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(0.0, 0.05, -4.0), Vector3.ZERO, 9)
	assert_eq(kid.zones[0].receiver(), kid as Node)
	var full: float = kid.health
	kid.apply_bleed(3.0, 30.0)
	await frames(30)
	assert_true(kid.health < full, "it bleeds")
	Settings.children_can_be_harmed = false
	var left: float = kid.health
	await frames(30)
	assert_almost(kid.health, left, 0.001, "the bleeding stops with the switch")
	assert_null(kid.zones[0].receiver())


func test_an_infant_is_never_hurt() -> void:
	await _village()
	Settings.children_can_be_harmed = true
	var baby: CombatActor = await _person(&"amb_t_baby", Vector3(0.0, 0.05, -4.0), Vector3.ZERO, 0, true)
	_everything(baby)
	assert_true(baby.is_alive() and Game.npc(&"amb_t_baby").alive)
	assert_eq(baby.hits_taken, 0)


func test_on_the_murder_of_a_child_books_its_deed_and_cuts_nothing_off() -> void:
	await _village()
	Settings.children_can_be_harmed = true
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(0.0, 0.05, -1.5), Vector3.ZERO, 9)
	await _person(&"amb_t_other", Vector3(4.0, 0.05, -5.0), Vector3(0.0, 0.0, -1.5))     # it is seen
	var deeds: Array[StringName] = []
	var on_deed: Callable = func(deed: Deed) -> void: deeds.append(deed.id)
	Bus.deed_committed.connect(on_deed)
	blow(kid, hit_info(500.0, 50.0, Enums.BodyPart.HEAD, Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true))
	Bus.deed_committed.disconnect(on_deed)
	assert_false(kid.is_alive())
	assert_true(deeds.has(&"deed_murder_child"), str(deeds))
	assert_eq(Game.state.run.standing_hundredths, -200)
	assert_false(kid.is_beheaded())


func test_a_swing_passes_through_a_child_as_if_nobody_were_there() -> void:
	for harm: bool in [false, true]:
		Settings.children_can_be_harmed = harm
		await make_world(5)
		var kid: CombatActor = await _person(&"amb_t_kid_%d" % int(harm), Vector3(0.0, 0.05, -1.0), Vector3.ZERO, 9)
		player.combat.set_loadout([Content.weapon(&"wpn_club")] as Array[WeaponDef])
		player.combat.equip_slot(0)
		await frames(40)
		player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
		await frames(1)
		player.feed(PlayerCommand.new())
		await frames(60)
		if harm:
			assert_true(kid.hits_taken > 0, "the control: the swing reaches it")
		else:
			assert_eq(kid.hits_taken, 0)
			assert_eq(Game.state.player.blood, 0.0)


func test_a_child_that_sees_a_killing_runs_and_never_calls_or_fights() -> void:
	await _village()
	var victim: CombatActor = await _person(&"amb_t_man", Vector3(0.0, 0.05, -1.5), Vector3.ZERO)
	await _person(&"amb_t_other", Vector3(6.0, 0.05, -6.0), Vector3(0.0, 0.0, -1.5))
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(-4.0, 0.05, -5.0), Vector3(0.0, 0.0, -1.5), 9)
	blow(victim, hit_info(500.0, 50.0, Enums.BodyPart.TORSO))
	await frames(120)
	assert_false(victim.is_alive())
	var m: VillageMood = _mood(kid)
	assert_true(m.history.has(int(R.FLEE)), str(m.history))
	for r: int in m.history:
		assert_true(r <= int(R.FLEE), str(m.history))
	assert_true(Game.npc(&"amb_t_kid").knows.has(VillageRules.SAW_KILLING), "nine years: a witness")


func test_under_seven_a_child_is_frightened_but_is_no_witness() -> void:
	await _village()
	var victim: CombatActor = await _person(&"amb_t_man", Vector3(0.0, 0.05, -1.5), Vector3.ZERO)
	var kid: CombatActor = await _person(&"amb_t_small", Vector3(-3.0, 0.05, -4.0), Vector3(0.0, 0.0, -1.5), 5)
	blow(victim, hit_info(500.0, 50.0, Enums.BodyPart.TORSO))
	assert_false(watch.witness.last_seers.has(&"amb_t_small"))
	await frames(120)
	assert_true(Game.npc(&"amb_t_small").knows.is_empty(), str(Game.npc(&"amb_t_small").knows))
	assert_true(_mood(kid).history.has(int(R.FLEE)), str(_mood(kid).history))


func test_a_struck_child_runs_and_does_not_fence() -> void:
	await _village()
	Settings.children_can_be_harmed = true
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(0.0, 0.05, -1.5), Vector3.ZERO, 12)
	blow(kid, hit_info(5.0, 1.0, Enums.BodyPart.ARM_L))
	await frames(90)
	assert_false((kid.brain as VillagerBrain).provoked)
	assert_eq(_mood(kid).reaction, R.FLEE)


func test_a_swing_beside_a_protected_child_sends_it_running() -> void:
	await _village()
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(0.0, 0.05, -2.0), Vector3.ZERO, 9)
	player.combat.set_loadout([Content.weapon(&"wpn_club")] as Array[WeaponDef])
	player.combat.equip_slot(0)
	await frames(40)
	assert_ne(_mood(kid).reaction, R.FLEE, "a club by day alone does not")
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await frames(1)
	player.feed(PlayerCommand.new())
	await frames(20)
	assert_eq(_mood(kid).reaction, R.FLEE)


func test_a_frightened_child_runs_to_the_parent() -> void:
	await _village()
	var parent: CombatActor = await _person(&"amb_t_mother", Vector3(8.0, 0.05, -6.0), Vector3(20.0, 0.0, -6.0))
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(-4.0, 0.05, -5.0), Vector3.ZERO, 6)
	VillageKin.finder = func(child: StringName, _from: Vector3) -> StringName:
		return &"amb_t_mother" if child == &"amb_t_kid" else &""
	var before: float = kid.global_position.distance_to(parent.global_position)
	_mood(kid).begin(R.FIGHT)
	assert_eq(_mood(kid).reaction, R.FLEE, "never a fight")
	await frames(240)
	assert_true(kid.global_position.distance_to(parent.global_position) < before - 4.0,
			"%.1f m from %.1f m" % [kid.global_position.distance_to(parent.global_position), before])


func test_a_child_is_never_of_the_watch() -> void:
	await _village()
	var def: ActorDef = Content.actor(&"en_villager").duplicate() as ActorDef
	def.id = &"amb_t_page"
	def.age_group = Enums.AgeGroup.CHILD
	def.combat_profile = VillageRules.WATCH_PROFILE
	_define(def)
	assert_false(watch.is_watchman(&"amb_t_page"))


func test_no_lust_or_obsession_names_a_child_even_when_forced() -> void:
	await _village()
	await _person(&"amb_t_kid", Vector3(0.0, 0.05, -4.0), Vector3.ZERO, 16)
	Content.actor(&"amb_t_kid").can_lust = true          # a wrong file must not be enough
	var context: CedeContext = CedeContext.new()
	context.situation = Enums.CedeSituation.DIALOGUE
	context.target_id = &"amb_t_kid"
	assert_eq(Soul.can_cede(Enums.Sin.LUST, context), Enums.CedeRefusal.TARGET_FORBIDDEN)
	var r: CedeResult = Soul.cede(Enums.Sin.LUST, context, true)
	assert_false(r.ok, "a forced Cede too")
	assert_eq(Soul.sin_value(Enums.Sin.LUST), 0)
	assert_false(Soul.begin_temptation(Enums.Sin.LUST, context))
	assert_eq(Game.npc(&"amb_t_kid").obsessed_stage, 0)
	Game.npc(&"amb_t_kid").obsessed_stage = 1
	assert_eq(Soul.obsession_event(&"amb_t_kid"), 0)


func _deed(id: String, subject: StringName) -> int:
	var key: String = "%s:%s" % [id, subject]
	return Game.state.run.deed_counts[key] if Game.state.run.deed_counts.has(key) else 0


## Who bleeds or burns to death of what the player did is murdered, seen by those who see the death.
func test_a_death_by_bleeding_or_by_the_players_fire_is_murder() -> void:
	await _village()
	var cut: CombatActor = await _person(&"amb_t_cut", Vector3(0.0, 0.05, -1.5), Vector3.ZERO)
	await _person(&"amb_t_seer", Vector3(4.0, 0.05, -5.0), Vector3(0.0, 0.0, -1.5))
	blow(cut, hit_info(5.0, 1.0, Enums.BodyPart.ARM_L))
	cut.apply_bleed(1000.0, 5.0)
	await frames(10)
	assert_false(cut.is_alive())
	assert_eq(_deed("deed_murder", &"amb_t_cut"), 1, str(Game.state.run.deed_counts))
	assert_true(Game.npc(&"amb_t_seer").knows.has(VillageRules.SAW_KILLING))
	var burnt: CombatActor = await _person(&"amb_t_burnt", Vector3(-3.0, 0.05, -2.0), Vector3.ZERO)
	burnt.health = 1.0
	FireArea.ignite(arena, burnt.global_position + Vector3.UP * 0.5)
	await frames(60)
	assert_false(burnt.is_alive())
	assert_eq(_deed("deed_murder", &"amb_t_burnt"), 1, str(Game.state.run.deed_counts))


func test_a_shove_beside_a_child_sends_it_running() -> void:
	await _village()
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(0.0, 0.05, -2.0), Vector3.ZERO, 9)
	player.set_look(PI, 0.0)                                  # shoving the other way
	await frames(20)
	assert_ne(_mood(kid).reaction, R.FLEE)
	player.combat.begin_shove()
	for i: int in range(30):
		player.combat.step_shove(DT)
		await frames(1)
	assert_true(_mood(kid).history.has(int(R.FLEE)), str(_mood(kid).history))


func test_no_child_is_called_to_stand_by_a_body() -> void:
	await _village()
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(0.0, 0.05, -4.0), Vector3.ZERO, 9)
	_mood(kid).gather(Vector3(3.0, 0.0, -4.0), 30.0)
	assert_eq(_mood(kid).reaction, R.NONE)


func test_under_seven_finds_no_body_and_is_told_nothing() -> void:
	await _village()
	var dead: CombatActor = await _person(&"amb_t_man", Vector3(1.5, 0.05, -4.0), Vector3.ZERO)
	dead.die(null)
	await _person(&"amb_t_small", Vector3(0.0, 0.05, -4.0), Vector3(1.5, 0.0, -4.0), 5)    # comes upon it: not fleeing from the fall
	await frames(150)
	assert_eq(watch.unfound().size(), 1, "not found on their way")
	Bus.bell_rang.emit(Enums.Bell.PRIME)
	await frames(5)
	assert_eq(watch.unfound().size(), 1, "nor at Prime")
	await _person(&"amb_t_teller", Vector3(0.0, 0.05, -5.0), Vector3(0.0, 0.0, -20.0))
	Game.npc(&"amb_t_teller").knows.append(StringName(VillageRules.FACT_VIOLENCE + "x"))
	watch.arrived_fleeing(null)
	assert_true(Game.npc(&"amb_t_small").knows.is_empty(), str(Game.npc(&"amb_t_small").knows))


func test_what_a_child_under_seven_sees_on_the_player_books_nothing() -> void:
	await _village(11.0)
	Game.set_blood(600.0)
	var kid: CombatActor = await _person(&"amb_t_small", Vector3(0.0, 0.05, -5.0), Vector3.ZERO, 5)
	await frames(240)
	assert_true(kid.perception.suspicion >= watch.detection.suspicion_investigate, "it has looked: %.0f" % kid.perception.suspicion)
	assert_eq(_deed("deed_seen_bloody", &""), 0)


func test_a_child_that_sees_somebody_fall_runs() -> void:
	await _village()
	var victim: CombatActor = await _person(&"amb_t_man", Vector3(0.0, 0.05, -4.0), Vector3.ZERO)
	var kid: CombatActor = await _person(&"amb_t_kid", Vector3(3.0, 0.05, -4.0), Vector3(0.0, 0.0, -4.0), 9)
	victim.die(null)                                          # not the player's doing: nobody else tells them
	await frames(30)
	assert_true(_mood(kid).history.has(int(R.FLEE)), str(_mood(kid).history))
	assert_false((kid.brain as VillagerBrain).provoked, "the child's way of running, not a fighter's")
