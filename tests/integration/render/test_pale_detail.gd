extends AiTestBase
## LOOK-9, the pale detail: mounted only on the enemy types that carry one, worn at night beyond lamp light, taken off by day, in the
## lantern's light and on a body that is down; hidden with a severed segment; and it gives its overlay slot to the reveal's rim and back.

const WITH: Array[StringName] = [&"en_revived", &"en_penitent", &"en_demon", &"en_shade", &"en_elite_revived", &"en_cross_bearer"]
const WITHOUT: Array[StringName] = [&"en_struck", &"en_brigand", &"en_villager", &"en_straw_man", &"en_elite_struck", &"en_thrall"]
const FAR: Vector3 = Vector3(-10.0, 0.05, -4.0)                  # beyond the lantern and clear of the wall torches


func _night(hour: float) -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	if env != null:
		env.follow_clock = false
		env.apply_hour(hour)
	Game.state.time.hour = hour


func _spawn(id: StringName, at: Vector3 = FAR) -> CombatActor:
	var a: CombatActor = EnemySpawner.spawn(arena, id, at, false, player.global_position, 0)
	a.set_physics_process(false)
	return a


func _pale(a: CombatActor) -> PaleDetail:
	return a.get_node_or_null(^"PaleDetail") as PaleDetail


func _body(a: CombatActor) -> MeshInstance3D:
	for node: Node in a.model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.skin != null:
			return mi
	return null


func test_only_the_marked_types_wear_it() -> void:
	await make_world(3)
	_night(23.0)
	for id: StringName in WITH:
		var a: CombatActor = _spawn(id)
		var p: PaleDetail = _pale(a)
		assert_not_null(p, "%s has one" % id)
		if p != null:
			p.refresh(INF)
			assert_true(p.worn() and p.level > 0.9, "%s wears it at night, far from any lamp (%.2f)" % [id, p.level])
		a.free()
	for id: StringName in WITHOUT:
		var b: CombatActor = _spawn(id)
		assert_null(_pale(b), "%s has none" % id)
		assert_null(_body(b).material_overlay, "%s: no overlay" % id)
		b.free()


func test_it_is_off_by_day_in_lantern_light_and_on_a_body_that_is_down() -> void:
	await make_world(3)
	var a: CombatActor = _spawn(&"en_shade", Vector3(0.0, 0.05, -3.0))
	var p: PaleDetail = _pale(a)
	_night(12.0)
	p.refresh(INF)
	assert_false(p.worn(), "by day")
	assert_null(_body(a).material_overlay, "by day nothing is drawn")
	_night(23.0)
	p.refresh(INF)
	assert_true(p.worn(), "at night in the dark")
	player.set_lantern_lit(true)
	await frames(60)
	p.refresh(INF)
	assert_false(p.worn(), "in the lantern's light (level %.2f)" % p.level)
	a.global_position = FAR
	p.refresh(INF)
	assert_true(p.worn(), "beyond the lantern")
	a.body = CombatActor.Body.DEAD
	p.refresh(INF)
	assert_false(p.worn(), "not on a corpse")


func test_a_severed_part_takes_it_along() -> void:
	await make_world(3)
	_night(23.0)
	var a: CombatActor = _spawn(&"en_shade")
	var p: PaleDetail = _pale(a)
	p.refresh(INF)
	var mi: MeshInstance3D = _body(a)
	var code: String = (p.material.shader as Shader).code
	assert_true(code.contains("severed_mask : instance_index(3)") and code.contains("keep_only : instance_index(4)"),
			"the body's own instance slots")
	var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	assert_true(cutter.sever(DismemberRules.HAND_R), "the hand comes off")
	var mask: int = mi.get_instance_shader_parameter(&"severed_mask")
	assert_true((mask & DismemberRules.bit(DismemberRules.HAND_R)) != 0 and p.worn(), "one mask hides the hand in both passes")


func test_the_reveal_rim_takes_its_place_and_gives_it_back() -> void:
	await make_world(3)
	_night(23.0)
	var a: CombatActor = _spawn(&"en_revived")
	var p: PaleDetail = _pale(a)
	p.refresh(INF)
	var mi: MeshInstance3D = _body(a)
	var rim: ShaderMaterial = AmbushReveal.rim_material(AmbushTuning.load_default())
	assert_true(AmbushReveal.overlay_rim(a, rim).has(mi), "the rim takes the body's slot")
	p.refresh(INF)
	assert_true(mi.material_overlay == rim, "and keeps it")
	mi.material_overlay = null                          # as the reveal strips it
	p.refresh(INF)
	assert_true(mi.material_overlay == p.material, "back again")


func test_a_darkened_body_gets_its_look_back_while_it_strikes() -> void:
	await make_world(3)
	_night(23.0)
	var a: CombatActor = _spawn(&"en_revived")
	var p: PaleDetail = _pale(a)
	p.refresh(INF)
	assert_almost(p.dim, a.archetype.pale_body_dim, 0.001, "dark while it walks")
	for state: int in [Brain.S.WINDUP, Brain.S.ACTIVE]:
		a.brain.state = state as Brain.S
		p.refresh(INF)
		assert_eq(p.dim, 0.0, "as forged while it strikes")
		assert_true(p.worn(), "the pale part stays")
	a.brain.state = Brain.S.RECOVER
	p.refresh(INF)
	assert_almost(p.dim, a.archetype.pale_body_dim, 0.001, "dark again")


func test_the_hours() -> void:
	var t: PaleDetailTuning = load(PaleDetail.TUNING_PATH) as PaleDetailTuning
	for h: float in [7.0, 12.0, 18.0]:
		assert_eq(PaleDetail.night_at(h, t), 0.0, "%.1f" % h)
	for h: float in [21.0, 0.0, 3.0]:
		assert_eq(PaleDetail.night_at(h, t), 1.0, "%.1f" % h)


func test_the_prewarm_leaves_nothing_behind() -> void:
	await make_world(3)
	var tree: SceneTree = arena.get_tree()
	var groups: Array[StringName] = [GroupNames.ACTOR, GroupNames.HOSTILE, &"combat_actor", GroupNames.LAMP]
	var before: Array[int] = []
	for g: StringName in groups:
		before.append(tree.get_nodes_in_group(g).size())
	var children: int = arena.get_child_count()
	await PaleDetail.prewarm(arena)
	await frames(2)
	assert_eq(arena.get_child_count(), children, "its viewport is gone")
	for i: int in range(groups.size()):
		assert_eq(tree.get_nodes_in_group(groups[i]).size(), before[i], "nothing joined %s" % groups[i])

