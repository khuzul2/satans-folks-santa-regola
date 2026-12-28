extends AiTestBase
## The children in their own film bodies (studio/village/plan-children.md): who wears which, the pace of their legs, no infant in
## sight, no folded arms where a thumb comes through, and on the real bodies what the rules promise: nothing harms them with the
## setting off, and with it on they die but nothing is ever cut off them.

const BODIES: Dictionary[StringName, StringName] = {&"en_child_b1": &"amb_61", &"en_child_g1": &"amb_59", &"en_child_b2": &"amb_58",
		&"en_child_g2": &"amb_57", &"en_child_b3": &"amb_56", &"en_child_g3": &"amb_66"}
const SPOT: Vector2 = Vector2(5.0, 9.0)
const SEVERABLE: Array[Enums.BodyPart] = [Enums.BodyPart.HEAD, Enums.BodyPart.ARM_L, Enums.BodyPart.LEG_R]

var _was_harm: bool = false
var _was_exact: bool = false
var _was_gore: int = 0
var _slice: VillageSlice
var _tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning


func before_each() -> void:
	_was_harm = Settings.children_can_be_harmed
	_was_exact = ExactCuts.enabled
	_was_gore = Settings.gore_level
	tree = Engine.get_main_loop() as SceneTree


func after_each() -> void:
	Settings.children_can_be_harmed = _was_harm
	ExactCuts.enabled = _was_exact
	Settings.gore_level = _was_gore
	DismemberGuard.clear()
	if _slice != null:
		_slice.queue_free()
		_slice = null
		await frames(5)
		Game.new_game(1)
	super.after_each()


func _village() -> VillageDirector:
	Game.new_game(1)
	_slice = VillageSlice.build(tree.root, 10.5, SPOT)
	await _slice.settle()
	await frames(200)
	return _slice.director


func test_the_fifteen_wear_the_body_of_their_sex_and_age_and_the_infants_none() -> void:
	assert_true(_tuning.children_present, "the children are in")
	var d: VillageDirector = await _village()
	var worn: Dictionary[StringName, int] = {}
	var houses: Dictionary[String, Array] = {}
	var seen: int = 0
	assert_eq(d.children.kids.size(), 15)
	for p: VillageDirector.Person in d.children.kids:
		var sex: String = d.looks.child_sex[String(p.id)]
		var band: int = VillageChildren.band_of(p.age)
		var body_id: StringName = StringName("en_child_%s%d" % ["b" if sex == "m" else "g", band + 1])
		assert_eq(p.wear.body, body_id, "%s, %d" % [p.id, p.age])
		worn[body_id] = worn.get(body_id, 0) + 1
		var house: String = VillageChildren.house_of(p.own_home)
		var there: Array = houses.get(house, [])
		assert_false(there.has(body_id), "%s looks like a sibling in %s" % [p.id, house])
		there.append(body_id)
		houses[house] = there
		var legs: float = VillageLooks.size_of(body_id).x * d.children.scale_of(p.age)
		var base: float = (Content.get_def(&"arch_villager") as ArchetypeDef).walk_speed
		assert_almost(p.arch.walk_speed, base * legs, 0.001, "%s: the walk of their legs" % p.id)
		var run: float = (Content.get_def(&"arch_villager") as ArchetypeDef).run_speed
		assert_almost(p.arch.run_speed, run * legs, 0.001, "%s: the run" % p.id)
		assert_true(p.own_speed / p.arch.walk_speed <= VillageChildren.WALK_RATE_MAX, "%s: their own pace slides no foot" % p.id)
		var body: CombatActor = d.body_of(p.id)
		if body == null:
			continue
		seen += 1
		assert_eq(body.model_root.scene_file_path.get_file(), "%s.glb" % body_id, String(p.id))
		assert_almost(body.model_root.scale.y, d.children.scale_of(p.age), 0.001)
		assert_almost(body.stride, 1.0, 0.001)
		assert_true(body.is_child())
	print("[CHILDREN] %s, %d with a body" % [worn, seen])
	assert_eq(worn.size(), 6, "all six bodies are worn")
	assert_true(seen >= 3, "%d bodies" % seen)
	assert_eq(d.infants().size(), 3)
	assert_false(ResourceLoader.exists("res://scenes/actors/en_infant.tscn"), "no scene of the infant")
	for id: StringName in d.infants():
		assert_null(d.body_of(id))
		assert_null(Content.actor(id).scene, "%s: no scene" % id)
	# the infant's body is seen in a cradle or in the arms (InfantBody's scene), and nowhere else in the village
	var meshes: int = 0
	for n: Node in tree.root.find_children("*", "Node3D", true, false):
		if not n.scene_file_path.contains("characters/en_infant"):
			continue
		meshes += 1
		var holder: Node = n.get_parent()
		while holder != null and not holder is InfantBody:
			holder = holder.get_parent()
		assert_not_null(holder, String(n.get_path()))
		while holder != null and not (holder is Cradle or holder is InfantInArms or holder is BoneAttachment3D):
			assert_false(holder is CombatActor, String(n.get_path()))
			holder = holder.get_parent()
		assert_not_null(holder, "%s: in a cradle or in the arms" % n.get_path())
	assert_eq(meshes, 6, "three infants, a detailed and a light mesh each")


func test_no_folded_arms_on_the_bodies_a_thumb_shows_through() -> void:
	var d: VillageDirector = await _village()
	var kept: int = 0
	var taken: int = 0
	for p: VillageDirector.Person in d._people:
		if p.wear == null:
			continue
		for activity: StringName in VillageDirector.ACTS:
			var acts: Array[StringName] = []
			var listed: Array = VillageDirector.ACTS[activity]
			acts.assign(listed)
			var had: bool = acts.has(&"act_arms")
			var given: Array[StringName] = d._arms_free(p, acts)
			assert_false(given.is_empty(), "%s %s" % [p.id, activity])
			if VillageDirector.NO_FOLDED_ARMS.has(p.wear.body):
				assert_false(given.has(&"act_arms"), "%s in %s" % [p.id, p.wear.body])
				taken += 1 if had else 0
			elif had and p.wear.body == VillageLooks.WATCH_BODY:
				assert_true(given.has(&"act_arms"), "%s: the watch folds its arms" % p.id)
				kept += 1
	assert_true(kept > 0 and taken > 0, "%d kept, %d taken" % [kept, taken])


## A child of the content in its own body, as the director makes it, standing in the arena.
func _kid(body_id: StringName, where: Vector3) -> CombatActor:
	var def: ActorDef = Content.actor(BODIES[body_id]).duplicate() as ActorDef
	var looks: VillageLooks = VillageLooks.load_default()
	var look: VillageLooks.Look = looks.child_look(def.id, VillageChildren.band_of(def.age_years))
	assert_eq(look.body, body_id)
	var children: VillageChildren = VillageChildren.new(null, _tuning)
	var arch: ArchetypeDef = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	children.size_archetype(arch, look.body, def.age_years)
	var a: CombatActor = look.scene().instantiate() as CombatActor
	a.archetype = arch
	a.actor_def = def
	a.fixed_id = def.id
	a.civil = true
	a.variant = 0
	VillageDirector.dress_body(a, look)
	children.fit(a, def.age_years)
	arena.add_child(a)
	a.global_position = where
	await frames(10)
	return a


func _monster_blow(a: CombatActor, by: StringName) -> void:
	var info: HitInfo = hit_info(500.0, 100.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY)
	info.attacker_id = by
	var result: HitResult = HitResult.new()
	result.damage_dealt = 500.0
	result.killed = true
	result.wants_sever = true
	a.apply_hit(info, result)


func test_off_no_source_of_harm_touches_a_child_body() -> void:
	Settings.children_can_be_harmed = false
	ExactCuts.enabled = true
	Settings.gore_level = DismemberGuard.Gore.EXTREME
	for body_id: StringName in BODIES:
		await make_world(5)
		var a: CombatActor = await _kid(body_id, Vector3(0.0, 0.05, -4.0))
		var health: float = a.health
		for z: HitZone in a.zones:
			assert_null(z.receiver(), "%s: swings, shots, shoves and fire meet nobody" % body_id)
		# blows of the player in Ire, of monsters
		blow(a, hit_info(500.0, 100.0, Enums.BodyPart.HEAD, Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true))
		_monster_blow(a, &"en_wolf_timber")
		_monster_blow(a, &"en_demon")
		# a bolt into the chest
		var bolt: HitInfo = Projectile.default_hit(&"proj_bolt", &"en_brigand_bow")
		Projectile.fire(arena, &"proj_bolt", a.chest() + Vector3(0.0, 0.0, 3.0), Vector3(0.0, 0.0, -30.0), bolt, player)
		# fire under its feet, and burning
		FireArea.ignite(arena, a.global_position + Vector3.UP * 0.3)
		a.apply_fire(1000.0, 1.0)
		a.apply_bleed(1000.0, 5.0)
		a.knock_down(Vector3.FORWARD)
		a.apply_knockback(Vector3.FORWARD, 3.0)
		a.apply_stagger(2.0)
		a.die(null)
		Game.kill_npc(a.actor_id, &"player", 0)
		await frames(60)
		# a fall from the roof
		a.global_position = Vector3(0.0, 6.0, -4.0)
		await frames(150)
		# Ire's execution
		assert_false(PlayerExecution.is_valid_victim(a), String(body_id))
		var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
		assert_false(cutter.execute(DismemberRules.EXECUTE_DECAPITATE), "%s: nothing is cut off" % body_id)
		assert_true(a.is_alive() and Game.npc(a.actor_id).alive, String(body_id))
		assert_almost(a.health, health, 0.001, String(body_id))
		assert_eq(a.body, CombatActor.Body.LIVE, String(body_id))
		assert_eq(a.hits_taken, 0, String(body_id))
		assert_almost(a.bleed_left_s, 0.0, 0.001)
		assert_eq(cutter.severed_mask, 0, String(body_id))
		assert_null(a.get_node_or_null(NodePath(String(ExactBody.NAME))), "%s: no wound" % body_id)
		assert_eq(DismemberGuard.live_count(), 0)


## Pieces of flesh thrown so far: their node may still be there from a test before this file, so its being there says nothing.
func _thrown() -> int:
	return FleshPieces.instance().thrown if FleshPieces.instance() != null else 0


func test_on_a_child_body_dies_and_nothing_is_cut_off_at_any_gore_level() -> void:
	Settings.children_can_be_harmed = true
	ExactCuts.enabled = true
	for gore: int in [DismemberGuard.Gore.NORMAL, DismemberGuard.Gore.HIGH, DismemberGuard.Gore.EXTREME]:
		Settings.gore_level = gore
		for body_id: StringName in BODIES:
			for part: Enums.BodyPart in SEVERABLE:
				await make_world(5)
				var a: CombatActor = await _kid(body_id, Vector3(0.0, 0.05, -1.5))
				assert_false(a.ready_exact(), "%s: no exact cuts" % body_id)
				var info: HitInfo = hit_info(500.0, 100.0, part, Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true)
				var thrown_before: int = _thrown()
				var result: HitResult = blow(a, info)
				assert_true(result.damage_dealt > 0.0, "%s wounded" % body_id)
				await frames(30)
				var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
				assert_false(cutter.execute(DismemberRules.EXECUTE_LIMBS), String(body_id))
				assert_false(a.is_alive(), "%s dies of it" % body_id)
				assert_eq(cutter.severed_mask, 0, "%s gore %d part %d" % [body_id, gore, part])
				assert_false(a.is_beheaded(), String(body_id))
				assert_null(a.get_node_or_null(NodePath(String(ExactBody.NAME))), "%s: no exact wound" % body_id)
				assert_eq(DismemberGuard.live_count(), 0, "%s: no limb" % body_id)
				assert_eq(_thrown(), thrown_before, "%s: no pieces" % body_id)


func test_no_child_of_the_village_is_ever_a_lust_target() -> void:
	var seen: int = 0
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		if def.age_group != Enums.AgeGroup.CHILD or not String(def.id).begins_with("amb_") \
				or not def.resource_path.begins_with("res://content/"):               # other tests leave their made-up people behind
			continue
		seen += 1
		for harm: bool in [false, true]:
			Settings.children_can_be_harmed = harm
			assert_false(def.can_lust, String(def.id))
			assert_false(CedeRules.lust_target_allowed(def), String(def.id))
			var forced: ActorDef = def.duplicate() as ActorDef
			forced.can_lust = true
			assert_false(CedeRules.lust_target_allowed(forced), "%s even if a file said so" % def.id)
	assert_eq(seen, 18)
