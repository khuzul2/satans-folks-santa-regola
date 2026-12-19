extends AiTestBase
## M2-18: the fodder tier of the night ambushes in the yard. A horde never has more than 4 fodder and 2 elite melee
## attackers striking at once, also while the player backs off; light swings hit up to 2 fodder (the arming sword 3), a shove
## lays fodder down along a line, and the fodder is grey.

const FWD_BACK: Vector2 = Vector2(0.0, -1.0)


func _count_attackers(list: Array[CombatActor], fodder: bool) -> int:
	var n: int = 0
	for a: CombatActor in list:
		if is_instance_valid(a) and a.is_alive() and a.is_fodder() == fodder and a.brain.is_attacking():
			n += 1
	return n


func _ring(count: int, radius: float, first_ang: float = 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in range(count):
		var ang: float = first_ang + TAU * float(i) / float(count)
		out.append(Vector3(cos(ang), 0.05, sin(ang)) * radius)
	return out


func test_never_more_than_four_fodder_and_two_elite_attackers() -> void:
	await make_world(21)
	var list: Array[CombatActor] = []
	var spots: Array[Vector3] = _ring(14, 9.0)
	for i: int in range(spots.size()):
		list.append(spawn(&"en_elite_proto" if i % 5 == 0 else &"en_fodder_proto", spots[i], true))
	var coord: AttackCoordinator = AttackCoordinator.of(player)
	var worst_f: int = 0
	var worst_e: int = 0
	var back_off: int = 0
	for f: int in range(60 * 30):
		if f > 60 * 12 and f < 60 * 18:
			player.feed(PlayerCommand.make(FWD_BACK))      # the player backs off for six seconds
			back_off += 1
		else:
			player.feed(PlayerCommand.new())
		await frames(1)
		worst_f = maxi(worst_f, _count_attackers(list, true))
		worst_e = maxi(worst_e, _count_attackers(list, false))
		assert_true(coord.count(AttackCoordinator.Kind.FODDER) <= 4, "fodder tokens")
		assert_true(coord.count(AttackCoordinator.Kind.MELEE) <= 2, "elite tokens")
		if Game.state.player.wound_points >= 8:
			Game.set_wounds(0, 0.0)
	var attackers: int = 0
	for a: CombatActor in list:
		if a.attacks_started > 0:
			attackers += 1
	print("[HORDE] peak fodder attackers=%d elite=%d tokens f=%d m=%d granted=%d attackers=%d" % [worst_f, worst_e, coord.peak_fodder, coord.peak_melee, coord.granted_total, attackers])
	assert_true(worst_f <= 4, "never more than 4 fodder attackers (saw %d)" % worst_f)
	assert_true(worst_e <= 2, "never more than 2 elite attackers (saw %d)" % worst_e)
	assert_true(coord.peak_fodder <= 4 and coord.peak_melee <= 2)
	assert_true(worst_f >= 2, "the horde does strike together (%d)" % worst_f)
	assert_true(attackers >= 8, "nobody starves: %d of 14 attacked" % attackers)
	assert_true(back_off > 300)


func test_fodder_is_grey_and_slow() -> void:
	await make_world(22)
	var f: CombatActor = spawn(&"en_fodder_proto", Vector3(0.0, 0.05, -12.0), false)
	var v: CombatActor = spawn(&"en_villager", Vector3(3.0, 0.05, -12.0), false)
	await frames(3)
	assert_true(f.is_fodder())
	assert_false(v.is_fodder())
	assert_true(f.actor_def.health >= 10.0 and f.actor_def.health <= 20.0, "fodder dies to one light blow of any weapon (the knife does 14)")
	assert_eq(f.actor_def.severity, 1)
	assert_true(f.archetype.attacks[0].windup_s >= 0.5 and f.archetype.attacks[0].windup_s <= 0.65, "windup 0.5 to 0.65 s")
	assert_true(f.archetype.run_speed < v.archetype.run_speed, "slower than a villager")
	var tinted: int = 0
	for node: Node in f.model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count()):
			var m: ShaderMaterial = mi.get_surface_override_material(s) as ShaderMaterial
			if m == null:
				continue
			var tint: Color = f.archetype.skin_tint
			var got: Variant = m.get_shader_parameter(&"tint")
			if got is Color:
				var have: Color = got
				if have.is_equal_approx(tint):
					tinted += 1
	assert_true(tinted > 0, "the body wears the grey tint (%d surfaces)" % tinted)
	for node: Node in v.model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count()):
			assert_true(mi.get_surface_override_material(s) == null, "a villager keeps its own material")


func test_a_light_swing_hits_two_fodder_and_the_sword_three() -> void:
	var seen: Dictionary[StringName, int] = {}
	for slot: int in [3, 5]:
		await make_world(23)
		player.combat.equip_slot(slot - 1)
		await frames(40)
		var clump: Array[CombatActor] = []
		for x: float in [-0.9, -0.45, 0.0, 0.45, 0.9]:
			clump.append(spawn(&"en_fodder_proto", Vector3(x, 0.05, -1.05), false))
		for a: CombatActor in clump:
			a.set_physics_process(false)                    # they stand where they are
		await frames(2)
		var atk: Array[StringName] = [InputActions.ATTACK]
		player.feed(PlayerCommand.make(Vector2.ZERO, atk, atk))
		await frames(1)
		player.feed(PlayerCommand.new())
		await frames(40)
		var hit: int = 0
		for a: CombatActor in clump:
			if a.hits_taken > 0:
				hit += 1
		seen[player.combat.weapon.id] = hit
		print("[HORDE] %s one light swing hit %d fodder of 5" % [player.combat.weapon.id, hit])
		root.queue_free()
		await frames(2)
	assert_true(seen[&"wpn_club"] <= 2, "an axe hits at most two (%d)" % seen[&"wpn_club"])
	assert_true(seen[&"wpn_sword"] <= 3, "the sword hits at most three (%d)" % seen[&"wpn_sword"])
	assert_true(seen[&"wpn_club"] >= 1 and seen[&"wpn_sword"] >= 2, "and they do hit more than one")


func test_a_shove_lays_fodder_down_along_a_line() -> void:
	await make_world(24)
	var line: Array[CombatActor] = []
	for z: float in [-1.0, -2.1]:
		line.append(spawn(&"en_fodder_proto", Vector3(0.0, 0.05, z), false))
	var off: CombatActor = spawn(&"en_fodder_proto", Vector3(2.5, 0.05, -1.5), false)
	await frames(2)
	var sh: Array[StringName] = [InputActions.SHOVE]
	player.feed(PlayerCommand.make(Vector2.ZERO, sh, sh))
	await frames(1)
	player.feed(PlayerCommand.new())
	await frames(25)
	var down: int = 0
	for a: CombatActor in line:
		if a.body == CombatActor.Body.KNOCKDOWN or a.body == CombatActor.Body.STAGGER:
			down += 1
	print("[HORDE] shove: %d of 2 in the line went down, side one body=%d" % [down, off.body])
	assert_eq(down, 2, "both in the line are down, one of them 2 m out")
	assert_eq(off.body, CombatActor.Body.LIVE, "the one off to the side stands")
	assert_true(line[0].body == CombatActor.Body.KNOCKDOWN, "the first is on the ground")


func test_humans_keep_single_target_hits() -> void:
	await make_world(25)
	player.combat.equip_slot(4)
	await frames(40)
	var two: Array[CombatActor] = [spawn(&"en_villager", Vector3(-0.35, 0.05, -1.05), false), spawn(&"en_villager", Vector3(0.35, 0.05, -1.05), false)]
	for a: CombatActor in two:
		a.set_physics_process(false)
	await frames(2)
	var atk: Array[StringName] = [InputActions.ATTACK]
	player.feed(PlayerCommand.make(Vector2.ZERO, atk, atk))
	await frames(1)
	player.feed(PlayerCommand.new())
	await frames(30)
	var hit: int = 0
	for a: CombatActor in two:
		if a.hits_taken > 0:
			hit += 1
	assert_true(hit <= 1, "one swing, one human (%d)" % hit)
