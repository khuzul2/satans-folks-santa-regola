extends AiTestBase
## P3-F: the other four night ambushes of game-design.md 8.8 (the Straw Men, the Penitents, the Mob, the Three Sisters): the tell (a sound, its
## visual twin, a subtitle), the bodies, and the perk of each; and the chooser, which has a page of its own for the eight ambushes.

const NEW_TYPES: Array[StringName] = [WaveDirector.TYPE_STRAW, WaveDirector.TYPE_PENITENTS, WaveDirector.TYPE_MOB, WaveDirector.TYPE_SISTERS]


func _start(type_id: StringName, tell_scale: float = 0.25) -> WaveDirector:
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	return WaveDirector.start(arena, player, tell_scale, type_id)


func _dark_lamps() -> void:
	for node: Node in tree.get_nodes_in_group(GroupNames.LAMP):
		(node as Light3D).visible = false


# --- every new type: tell, visuals, bodies, names ------------------------------------------------------------------------

func test_every_new_type_has_a_tell_a_visual_twin_its_bodies_and_a_name() -> void:
	for type_id: StringName in NEW_TYPES:
		await make_world(71)
		var d: WaveDirector = _start(type_id)
		var t: AmbushType = d.type
		assert_eq(t.id, type_id)
		assert_true(WaveDirector.TYPES.has(type_id))
		assert_true(d.subtitle_log.has(t.subtitle_open), "%s: the first subtitle line" % type_id)
		assert_ne(tr(t.subtitle_open), String(t.subtitle_open), "%s: the line is translated" % type_id)
		assert_ne(tr(t.subtitle_close), String(t.subtitle_close))
		assert_ne(tr(t.name_key), String(t.name_key), "%s: the chooser has a name" % type_id)
		assert_eq(t.controller, type_id)
		for id: StringName in [t.fodder_actor, t.elite_actor]:
			var def: ActorDef = Content.actor(id)
			assert_not_null(def, "%s: the actor def %s" % [type_id, id])
			assert_ne(tr(def.name_key), String(def.name_key))
		var seen_marks: int = 0
		while d.phase == WaveDirector.Phase.TELL:
			await frames(6)
			seen_marks = maxi(seen_marks, d.tell.visible_marks())
		assert_true(seen_marks >= 1, "%s: the visual twin showed (%d)" % [type_id, seen_marks])
		assert_true(d.sound_log.size() >= 2, "%s: the tell made sounds (%s)" % [type_id, str(d.sound_log)])
		for cue: StringName in [t.tell_cue, t.tell_cue2]:
			if cue != &"":
				assert_not_null(Content.get_def(AudioRules.cue_id(cue)), "%s: cue %s exists" % [type_id, cue])
		assert_true(d.subtitle_log.has(t.subtitle_close), "%s: the second subtitle line" % type_id)
		d.tuning.alive_max = 30
		d.type.alive_max = 30
		var done: int = await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 75)      # P3-Q: the straw wave comes in over about a minute
		assert_true(done >= 0, "%s: every burst came in" % type_id)
		assert_eq(d.spawned_fodder, d.fodder_planned)
		assert_eq(d.spawned_elites, d.elites_planned)
		match type_id:
			WaveDirector.TYPE_STRAW:
				assert_true(d.spawned_fodder >= 10 and d.spawned_fodder <= 13, "10 to 13 straw men (%d)" % d.spawned_fodder)
				assert_eq(d.spawned_elites, 0)
			WaveDirector.TYPE_PENITENTS:
				assert_true(d.spawned_fodder >= 6 and d.spawned_fodder <= 10, "6 to 10 penitents (%d)" % d.spawned_fodder)
				assert_eq(d.spawned_elites, 1, "and the cross-bearer")
			WaveDirector.TYPE_MOB:
				assert_true(d.spawned_fodder >= 8 and d.spawned_fodder <= 12, "8 to 12 villagers (%d)" % d.spawned_fodder)
				assert_eq(d.spawned_elites, 1, "and the zealot")
			WaveDirector.TYPE_SISTERS:
				assert_true(d.spawned_fodder >= 4 and d.spawned_fodder <= 6, "4 to 6 thralls (%d)" % d.spawned_fodder)
				assert_eq(d.spawned_elites, 3, "three sisters")
		for a: CombatActor in d.actors:
			assert_true(a.actor_def.id == t.fodder_actor or a.actor_def.id == t.elite_actor, "%s: a body of the type" % type_id)
		for a: CombatActor in d.actors:
			if is_instance_valid(a) and a.is_alive():
				a.die(null)
		await frames(3)
		assert_true(d.is_done(), "%s: over when the last is down" % type_id)
		root.queue_free()
		root = null
		await frames(2)


# --- the Straw Men --------------------------------------------------------------------------------------------------------

func test_a_straw_man_stands_still_in_view_and_walks_when_nobody_looks() -> void:
	await make_world(72)
	_dark_lamps()
	var s: CombatActor = spawn(&"en_straw_man", Vector3(1.5, 0.05, -8.0), true)   # P3-J: not in the line of the training post at z = -6
	assert_true(s.is_fodder())
	player.set_look(0.0, 0.0)              # the player looks down -Z, at it
	await frames(5)
	var start: Vector3 = s.global_position
	await frames(90)
	assert_true(s.global_position.distance_to(start) < 0.3, "frozen in view (moved %.2f m)" % s.global_position.distance_to(start))
	assert_true((s.brain as StrawBrain).seen)
	assert_true((s.brain as StrawBrain).frozen_total_s > 1.0)
	assert_eq(s.animator.speed, 0.0, "its animation stands too")
	player.set_look(PI, 0.0)               # the player turns his back
	await frames(10)
	var from: Vector3 = s.global_position
	await frames(120)
	assert_false((s.brain as StrawBrain).seen)
	assert_true(s.global_position.distance_to(from) > 1.5, "it comes on when unseen (%.2f m)" % s.global_position.distance_to(from))


func test_a_straw_man_held_still_springs_when_the_eye_leaves_it_and_its_first_blow_stings_twice() -> void:
	await make_world(73)
	_dark_lamps()
	var s: CombatActor = spawn(&"en_straw_man", Vector3(1.0, 0.05, -6.5), true)
	var b: StrawBrain = s.brain as StrawBrain
	player.set_look(0.0, 0.0)              # held: the player looks at it
	await frames(90)
	assert_true(b.seen and b.frozen_total_s > b._tuning.straw_pounce_min_held_s, "held still")
	assert_eq(b.pounces, 0)
	var from: Vector3 = s.global_position
	player.set_look(PI, 0.0)               # the player turns his back: it is let go
	await frames(25)
	assert_eq(b.pounces, 1, "it pounced when the eye left it")
	var sprang: float = s.global_position.distance_to(from)
	assert_true(sprang > 2.0, "in under half a second it covered %.2f m (a walk would be %.2f)" % [sprang, s.archetype.run_speed * 25.0 / 60.0])
	assert_eq(b.attack.id if b.attack != null else &"", &"rake", "the blow it sprang for is the rake")
	assert_eq(b.attack.severity, 2, "it stings for two wound points")


func test_a_glance_that_never_held_a_straw_man_gives_it_no_pounce() -> void:
	await make_world(74)
	_dark_lamps()
	var s: CombatActor = spawn(&"en_straw_man", Vector3(1.0, 0.05, -6.5), true)
	var b: StrawBrain = s.brain as StrawBrain
	player.set_look(PI, 0.0)
	await frames(30)
	player.set_look(0.0, 0.0)              # a glance of a few frames
	await frames(15)
	player.set_look(PI, 0.0)
	await frames(30)
	assert_eq(b.pounces, 0, "held for less than the minimum: no pounce")


func test_a_wall_hides_a_straw_man_from_the_player() -> void:
	await make_world(73)
	_dark_lamps()
	var s: CombatActor = spawn(&"en_straw_man", Vector3(1.5, 0.05, -8.0), true)   # P3-J: not in the line of the training post at z = -6
	player.set_look(0.0, 0.0)
	await frames(5)
	assert_true((s.brain as StrawBrain).seen, "in plain sight")
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(6.0, 4.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	arena.add_child(wall)
	wall.global_position = Vector3(0.0, 2.0, -3.0)
	await frames(4)
	assert_false((s.brain as StrawBrain)._is_seen(), "behind a wall it is not seen")
	wall.queue_free()


func test_a_held_flame_sets_a_straw_man_alight_and_it_burns_down_running_at_the_holder() -> void:
	await make_world(74)
	_dark_lamps()
	YardFights.arm_off_hand(player, OffHand.Kind.TORCH)
	player.set_lantern_lit(true)
	await frames(3)
	var flame: Vector3 = AmbushLight.flame_position(player)
	assert_true(flame != Vector3.INF, "a lit torch is held")
	var far: CombatActor = spawn(&"en_straw_man", Vector3(0.0, 0.05, -9.0), true)
	var near: CombatActor = spawn(&"en_straw_man", Vector3(flame.x, 0.05, flame.z - 0.3), true)
	await frames(4)
	var nb: StrawBrain = near.brain as StrawBrain
	assert_true(nb.is_burning(), "the one at the flame is alight")
	assert_true(near.is_alive(), "and does not drop at once: it burns for a few seconds (P3-N)")
	await wait_for(func() -> bool: return near.is_dead(), 60 * 6)
	assert_true(near.is_dead(), "the one at the flame burned down")
	assert_true(near.is_burned())
	assert_true(far.is_alive(), "the one out of reach did not")


func test_a_severed_piece_of_a_straw_man_keeps_crawling() -> void:
	await make_world(75)
	_dark_lamps()
	var d: WaveDirector = _start(WaveDirector.TYPE_STRAW, 0.05)
	await wait_for(func() -> bool: return d.actors.size() > 0, 60 * 5)
	var s: CombatActor = d.actors[0]
	var cutter: Dismemberment = s.get_node("Dismemberment") as Dismemberment
	assert_true(cutter.is_bound(), "a body that can be cut")
	assert_true(cutter.sever(DismemberRules.ARM_LO_L), "the forearm comes off")
	var crawler: SeveredLimb = null
	for limb: SeveredLimb in DismemberGuard.live_limbs():
		if limb.crawl_target != null:
			crawler = limb
	assert_not_null(crawler, "the piece was told to crawl")
	var landed: bool = await wait_for(func() -> bool: return crawler._landed, 60 * 8) >= 0
	assert_true(landed, "it came to rest")
	player.global_position = crawler.global_position + Vector3(6.0, 0.0, 0.0)
	await frames(90)
	assert_true(crawler.crawled_m > 0.4, "and crawls (%.2f m)" % crawler.crawled_m)


# --- the Penitents ---------------------------------------------------------------------------------------------------------

func test_penitents_whip_themselves_until_the_player_comes_near_then_turn_on_him() -> void:
	await make_world(76)
	_dark_lamps()
	var a: CombatActor = spawn(&"en_penitent", Vector3(0.0, 0.05, -11.0), true)
	var b: CombatActor = spawn(&"en_penitent", Vector3(3.0, 0.05, -11.0), true)
	var pa: PenitentBrain = a.brain as PenitentBrain
	var pb: PenitentBrain = b.brain as PenitentBrain
	assert_true(a.is_fodder(), "a penitent is fodder of the wave")
	await frames(60)
	assert_true(pa.is_flailing() and pb.is_flailing(), "they flail")
	assert_eq(a.animator.current, a.clip_of(&"flail"))
	assert_true(a.global_position.distance_to(Vector3(0.0, 0.05, -11.0)) < 0.3, "and stay where they are")
	player.global_position = Vector3(0.0, 0.05, -4.0)         # 7 m: inside notice_m
	await frames(4)
	assert_true(pa.noticed, "the one the player came near notices")
	var turned: bool = await wait_for(func() -> bool: return b.global_position.distance_to(Vector3(3.0, 0.05, -11.0)) > 1.0, 60 * 4) >= 0
	assert_true(turned, "and the other comes at him: the band is called")


func test_penitents_hit_harder_and_faster_below_half_health() -> void:
	await make_world(77)
	var a: CombatActor = spawn(&"en_penitent", Vector3(0.0, 0.05, -8.0), true)
	var p: PenitentBrain = a.brain as PenitentBrain
	p.notice()
	await frames(3)
	assert_false(p.enraged)
	assert_almost(a.damage_mult, 1.0, 0.001)
	var calm: Brain.Plan = p._plan(a.archetype.attacks[0])
	a.health = a.actor_def.health * 0.4
	await frames(3)
	assert_true(p.enraged, "below half it rages")
	assert_almost(a.damage_mult, a.archetype.rage_damage_mult, 0.001, "it hits harder")
	var raged: Brain.Plan = p._plan(a.archetype.attacks[0])
	assert_true(raged.windup < calm.windup * 0.9, "and faster (%.2f against %.2f)" % [raged.windup, calm.windup])


func test_a_raised_relic_brings_the_weak_penitents_to_their_knees() -> void:
	await make_world(78)
	YardFights.arm_off_hand(player, OffHand.Kind.WARD)
	var weak: CombatActor = spawn(&"en_penitent", Vector3(0.0, 0.05, -7.0), true)
	var strong: CombatActor = spawn(&"en_penitent", Vector3(2.0, 0.05, -7.0), true)
	(weak.brain as PenitentBrain).notice()
	(strong.brain as PenitentBrain).notice()
	weak.health = weak.actor_def.health * 0.4
	await frames(10)
	assert_false((weak.brain as PenitentBrain).is_kneeling(), "the relic is not raised")
	player.combat.guarding = true
	await frames(15)
	assert_true(PenitentBrain.relic_raised(player))
	assert_true((weak.brain as PenitentBrain).is_kneeling(), "the weak one kneels")
	assert_false((strong.brain as PenitentBrain).is_kneeling(), "the strong one does not")
	var kneel_s: float = weak.archetype.kneel_s
	var pos: Vector3 = weak.global_position
	player.combat.guarding = false
	await frames(int((kneel_s - 1.0) * 60.0))
	assert_true((weak.brain as PenitentBrain).is_kneeling(), "it kneels for about %.0f s" % kneel_s)
	assert_true(weak.global_position.distance_to(pos) < 0.2, "and does not move")
	await frames(120)
	assert_false((weak.brain as PenitentBrain).is_kneeling(), "then it gets up")


func test_the_cross_bearer_dead_all_the_penitents_kneel_for_ten_seconds() -> void:
	await make_world(79)
	var d: WaveDirector = _start(WaveDirector.TYPE_PENITENTS, 0.05)
	d.tuning.alive_max = 30
	d.type.alive_max = 30
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 75)      # P3-Q: the straw wave comes in over about a minute
	var bearer: CombatActor = null
	for a: CombatActor in d.actors:
		if a.actor_def.id == &"en_cross_bearer":
			bearer = a
	assert_not_null(bearer)
	assert_false(bearer.is_fodder(), "an elite: its blows come from the melee pool")
	bearer.die(null)
	await frames(3)
	var kneeling: int = 0
	var n: int = 0
	for a: CombatActor in d.actors:
		if a != bearer and a.is_alive():
			n += 1
			kneeling += 1 if (a.brain as PenitentBrain).is_kneeling() else 0
	assert_true(n >= 5 and kneeling == n, "all %d kneel (%d)" % [n, kneeling])
	assert_true(d.subtitle_log.has(&"SUB_CROSS_FALLS"))
	await frames(int(d.tuning.penitent_cross_kneel_s * 60.0 * 0.9))
	var still: int = 0
	for a: CombatActor in d.actors:
		if a != bearer and a.is_alive() and (a.brain as PenitentBrain).is_kneeling():
			still += 1
	assert_eq(still, n, "still on their knees at 9 s")
	await frames(int(d.tuning.penitent_cross_kneel_s * 60.0 * 0.25))
	for a: CombatActor in d.actors:
		if a != bearer and a.is_alive():
			assert_false((a.brain as PenitentBrain).is_kneeling(), "up again after ten")


func test_the_penitents_scream_when_they_notice() -> void:
	await make_world(80)
	var d: WaveDirector = _start(WaveDirector.TYPE_PENITENTS, 0.05)
	d.tuning.alive_max = 30
	d.type.alive_max = 30
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 75)      # P3-Q: the straw wave comes in over about a minute
	for a: CombatActor in d.actors:
		if is_instance_valid(a):
			a.global_position = player.global_position + Vector3(0.0, 0.0, -12.0)
	player.global_position += Vector3(0.0, 0.0, 0.0)
	await frames(60 * 12)
	assert_true(d.subtitle_log.has(&"SUB_SINNER"), "Sinner!")
	assert_true((d.controller as PenitentController).noticed)


# --- the Mob ---------------------------------------------------------------------------------------------------------------

func _mob(seed_value: int, level: int = Difficulty.Level.MEDIUM) -> WaveDirector:
	Settings.difficulty = level
	await make_world(seed_value)
	AmbushReveal.mark_all_seen()
	var d: WaveDirector = _start(WaveDirector.TYPE_MOB, 0.05)
	d.tuning.alive_max = 30
	d.type.alive_max = 30
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 75)      # P3-Q: the straw wave comes in over about a minute
	return d


func _villagers(d: WaveDirector) -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for a: CombatActor in d.actors:
		if is_instance_valid(a) and a != (d.controller as MobController).zealot:
			out.append(a)
	return out


func _running(mob: Array[CombatActor]) -> int:
	var n: int = 0
	for a: CombatActor in mob:
		if not is_instance_valid(a) or a.brain.fled:     # one that was far off is already gone into the dark
			n += 1
	return n


func test_the_zealot_urges_the_mob_on_from_behind_until_the_player_is_on_him() -> void:
	var d: WaveDirector = await _mob(81)
	var zealot: CombatActor = (d.controller as MobController).zealot
	assert_not_null(zealot)
	assert_true(zealot.torch_light != null, "a torch in his hand")
	assert_eq(zealot.health_max, 80.0)
	var brain: HumanoidBrain = zealot.brain as HumanoidBrain
	assert_true(brain.is_holding_back(), "he hangs back")
	var nearest: float = INF
	var attacks: int = zealot.attacks_started
	for i: int in range(60 * 8):
		await frames(1)
		if i > 60 * 4 and brain.is_holding_back():
			nearest = minf(nearest, zealot.distance_to_target())
		if Game.state.player.wound_points >= 4:
			Game.set_wounds(0, 0.0)
	print("[AI] mob: the zealot keeps %.1f m at the nearest" % nearest)
	assert_true(nearest > 3.5, "behind the crowd (%.2f m)" % nearest)
	assert_eq(zealot.attacks_started, attacks, "and strikes nobody from there")
	player.global_position = zealot.global_position + Vector3(0.0, 0.05, 1.6)
	await frames(30)
	assert_false(brain.is_holding_back(), "the player on him: he fights")


func test_the_zealots_fall_shakes_the_mob_but_does_not_break_it() -> void:
	var d: WaveDirector = await _mob(81)
	var c: MobController = d.controller as MobController
	var mob: Array[CombatActor] = _villagers(d)
	assert_true(mob.size() >= 8, "a mob of %d" % mob.size())
	await frames(120)
	c.zealot.die(null)
	await frames(2)
	assert_true(d.subtitle_log.has(&"SUB_MOB_FALTERS"))
	assert_eq(_running(mob), 0, "nobody runs at once")
	var before: Dictionary[int, int] = {}
	for a: CombatActor in mob:
		before[a.get_instance_id()] = a.attacks_started
	await frames(100)                                   # 1.7 s of the 2.5 s of wavering
	var started: int = 0
	for a: CombatActor in mob:
		if is_instance_valid(a):
			started += a.attacks_started - before[a.get_instance_id()]
	assert_true(started <= 0, "no new blow while they waver (%d)" % started)
	await frames(90)
	var ran: int = _running(mob)
	assert_eq(ran, roundi(mob.size() * 0.25), "a quarter runs (%d of %d)" % [ran, mob.size()])
	assert_false(c.broken)
	assert_false(d.subtitle_log.has(&"SUB_MOB_BREAKS"))
	for a: CombatActor in mob:
		if is_instance_valid(a) and not a.brain.fled:
			assert_almost((a.brain as HumanoidBrain).rage_cooldown_mult, 0.7, 0.001, "the rest come on angrier")


func test_the_mob_breaks_when_few_of_all_its_villagers_still_fight() -> void:
	var d: WaveDirector = await _mob(81)
	var c: MobController = d.controller as MobController
	var mob: Array[CombatActor] = _villagers(d)
	c.zealot.die(null)
	await frames(180)
	while c.share_fighting() > Difficulty.now().mob_break_share + 1.0 / mob.size():
		for a: CombatActor in mob:
			if is_instance_valid(a) and a.is_alive() and not a.brain.fled:
				a.die(null)
				break
		await frames(2)
	await frames(40)
	assert_false(c.broken, "still %.2f of them fight" % c.share_fighting())
	for a: CombatActor in mob:
		if is_instance_valid(a) and a.is_alive() and not a.brain.fled:
			a.die(null)
			break
	await frames(40)
	assert_true(c.broken, "it breaks at %.2f" % c.share_fighting())
	assert_true(d.subtitle_log.has(&"SUB_MOB_BREAKS"))
	assert_eq(_running(mob.filter(func(a: CombatActor) -> bool: return is_instance_valid(a) and a.is_alive())),
			mob.filter(func(a: CombatActor) -> bool: return is_instance_valid(a) and a.is_alive()).size(), "all who live run")
	var over: bool = await wait_for(func() -> bool: return d.is_done(), 60 * 40) >= 0
	assert_true(over, "the wave is over though they live")
	assert_eq(d.alive_count(), 0, "none left standing in the yard")


func test_on_hard_nobody_runs_at_the_zealots_fall() -> void:
	var d: WaveDirector = await _mob(81, Difficulty.Level.HARD)
	var mob: Array[CombatActor] = _villagers(d)
	assert_almost(mob[0].health_max, (d.controller as MobController).tuning.mob_villager_health, 0.001, "a crowd is not made tougher")
	(d.controller as MobController).zealot.die(null)
	await frames(200)
	assert_eq(_running(mob), 0)
	Settings.difficulty = Difficulty.Level.MEDIUM


func test_no_more_than_two_hurt_villagers_run_at_a_time() -> void:
	var d: WaveDirector = await _mob(81)
	var mob: Array[CombatActor] = _villagers(d)
	for i: int in range(5):
		var h: HitInfo = hit_info(mob[i].health_max * 0.8, 5.0, Enums.BodyPart.TORSO)
		blow(mob[i], h)
	await frames(5)
	assert_eq(_running(mob), 2)


# --- the Three Sisters -----------------------------------------------------------------------------------------------------

func test_the_sisters_stand_in_the_triangle_and_die_only_in_order() -> void:
	await make_world(82)
	AmbushReveal.mark_all_seen()                  # LOOK-8: the wave itself, not its first-meeting reveal (test_ambush_reveal)
	var d: WaveDirector = _start(WaveDirector.TYPE_SISTERS, 0.05)
	d.tuning.alive_max = 30
	d.type.alive_max = 30
	var c: SisterController = d.controller as SisterController
	await wait_for(func() -> bool: return c.order.size() == 3, 60 * 5)
	assert_eq(c.order.size(), 3, "three sisters")
	assert_eq(d.tell.marks.size(), 3, "three lights")
	for i: int in range(3):
		var at: Vector3 = c.order[i].global_position
		assert_true(at.distance_to(d.tell.marks[i]) < 0.6, "sister %d stands in light %d" % [i, i])
		assert_true(Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length() < 9.5, "round the player")
	var second: CombatActor = c.order[1]
	var first: CombatActor = c.order[0]
	var health: float = second.health
	var result: HitResult = blow(second, hit_info(30.0, 10.0, Enums.BodyPart.TORSO))
	await frames(2)
	assert_almost(second.health, health, 0.001, "a blow out of order does nothing")
	assert_eq(c.denied, 1)
	assert_true(second.is_warded() and not first.is_warded(), "P3-J: only the sisters out of order are warded (a swing passes on, no knock-back)")
	blow(c.order[2], hit_info(30.0, 10.0, Enums.BodyPart.TORSO))
	assert_eq(c.denied, 2, "every blow out of order is denied...")
	assert_almost(c.lullaby_db, 3.0, 0.001, "...but one swing raises the lullaby once (P3-J)")
	assert_true(c.lullaby_db > 0.0, "and the lullaby rises")
	assert_true(d.subtitle_log.has(&"SUB_LULLABY_RISES"))
	var before: float = first.health
	blow(first, hit_info(10.0, 5.0, Enums.BodyPart.TORSO))
	assert_true(first.health < before, "the first sister can be hurt")
	assert_eq(c.next_sister(), first)
	first.die(null)
	await frames(2)
	assert_eq(c.next_sister(), second, "now the second")
	blow(second, hit_info(10.0, 5.0, Enums.BodyPart.TORSO))
	assert_true(second.health < health, "who can be hurt now")


func test_a_player_who_knows_the_rules_goes_for_the_next_sister_unless_a_thrall_is_at_the_elbow() -> void:
	await make_world(84)
	var d: WaveDirector = _start(WaveDirector.TYPE_SISTERS, 0.05)
	d.tuning.alive_max = 30
	d.type.alive_max = 30
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 30)
	var c: SisterController = d.controller as SisterController
	assert_eq(c.order.size(), 3, "three sisters")
	var thrall: CombatActor = null
	for a: CombatActor in d.actors:
		if a.actor_def.id == &"en_thrall" and a.is_alive():
			thrall = a
			break
	assert_true(thrall != null, "a thrall stands")
	var first: CombatActor = c.order[0]
	var sisters: Array[CombatActor] = [c.order[0], c.order[1], c.order[2]]
	assert_true(c.preferred_target(sisters, c.order[1].global_position) == first, "AN-18: a warded sister at the elbow does not turn the player from the next")
	assert_true(c.preferred_target(sisters, c.order[2].global_position) == first, "nor the third")
	var with_thrall: Array[CombatActor] = [first, thrall]
	assert_true(c.preferred_target(with_thrall, thrall.global_position) == null, "a thrall at the elbow must be dealt with first")
	var away: Vector3 = first.global_position + Vector3(1.5, 0.0, 0.0)
	thrall.global_position = away + Vector3(4.0, 0.0, 0.0)
	assert_true(c.preferred_target(with_thrall, away) == first, "with the thrall away, the next sister")


func test_the_thralls_fall_asleep_when_the_last_sister_dies() -> void:
	await make_world(83)
	var d: WaveDirector = _start(WaveDirector.TYPE_SISTERS, 0.05)
	d.tuning.alive_max = 30
	d.type.alive_max = 30
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 75)      # P3-Q: the straw wave comes in over about a minute
	var c: SisterController = d.controller as SisterController
	var thralls: Array[CombatActor] = []
	for a: CombatActor in d.actors:
		if a.actor_def.id == &"en_thrall":
			thralls.append(a)
	assert_true(thralls.size() >= 4)
	for i: int in range(3):
		assert_true(c.next_sister() != null)
		c.next_sister().die(null)
		await frames(2)
		if i < 2:
			var standing: int = 0
			for t: CombatActor in thralls:
				standing += 1 if t.is_alive() else 0
			assert_eq(standing, thralls.size(), "the thralls fight on while a sister lives")
	await frames(5)
	for t: CombatActor in thralls:
		assert_true(t.is_dead(), "asleep")
	assert_true(d.subtitle_log.has(&"SUB_THRALLS_SLEEP"))
	assert_true(d.is_done())


# --- the chooser -----------------------------------------------------------------------------------------------------------

func test_the_chooser_has_a_page_for_the_eight_night_ambushes() -> void:
	await make_world(84)
	var panel: FightPanel = FightPanel.new()
	root.add_child(panel)
	await frames(2)
	assert_eq(YardFights.AMBUSH_FIGHTS.size(), 8)
	assert_eq(panel.ambush_buttons.size(), 8)
	assert_eq(panel.fight_buttons.size(), YardFights.FIGHTS.size())
	for fight_id: StringName in YardFights.AMBUSH_FIGHTS:
		assert_ne(tr(YardFights.NAME_KEYS[fight_id]), String(YardFights.NAME_KEYS[fight_id]), "%s has a name" % fight_id)
		assert_true(WaveDirector.TYPES.has(YardFights.AMBUSH_FIGHTS[fight_id]))
	assert_true(panel.fights_page.visible)
	assert_false(panel.ambush_page.visible)
	panel.ambushes_button.pressed.emit()
	assert_true(panel.ambush_page.visible and not panel.fights_page.visible, "the ambushes have a page of their own")
	assert_eq(panel.page, FightPanel.Page.AMBUSHES)
	var got: Array[StringName] = []
	panel.fight_chosen.connect(func(id: StringName) -> void: got.append(id))
	panel.open()
	panel.show_page(FightPanel.Page.AMBUSHES)
	panel.ambush_buttons[YardFights.FIGHT_AMBUSH_SISTERS].pressed.emit()
	assert_eq(got, [YardFights.FIGHT_AMBUSH_SISTERS] as Array[StringName])
	assert_false(panel.is_open())
	panel.show_page(FightPanel.Page.AMBUSHES)
	panel.ambush_back_button.pressed.emit()
	assert_eq(panel.page, FightPanel.Page.FIGHTS)
	# the lists stay short: no page has more than seven rows of two (the 720 p screen shows eleven buttons of 60 px with the title)
	assert_true(panel.fights_page.get_child_count() <= 12)
	assert_true(panel.ambush_page.get_child_count() <= 12)


func test_every_new_type_is_startable_from_the_yard() -> void:
	for fight_id: StringName in [YardFights.FIGHT_AMBUSH_STRAW, YardFights.FIGHT_AMBUSH_PENITENTS, YardFights.FIGHT_AMBUSH_MOB, YardFights.FIGHT_AMBUSH_SISTERS]:
		await make_world(85)
		YardFights.start(arena, player, fight_id)
		var found: Array[Node] = tree.get_nodes_in_group(WaveDirector.GROUP)
		assert_eq(found.size(), 1, "%s: a wave" % fight_id)
		assert_eq((found[0] as WaveDirector).type_id, YardFights.AMBUSH_FIGHTS[fight_id])
		YardFights.clear(arena)
		await frames(3)
		assert_eq(tree.get_nodes_in_group(WaveDirector.GROUP).size(), 0, "%s: Clear the yard frees it" % fight_id)
		root.queue_free()
		root = null
		await frames(2)
