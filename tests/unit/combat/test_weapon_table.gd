extends TestCase
## M2-04, P2-B: the five slice weapons against game-design.md 8.5 and 8.2 (P2-B spread the light and heavy values apart so that the weapons feel different; the reach, AP and hands are unchanged), through HitBuilder and CombatRules.resolve.
## Columns: id, light, heavy, reach, armour pierce, hands.

const TABLE: Array = [
	[&"wpn_knife", 9.0, 20.0, 0.9, 0.0, 1],
	[&"wpn_pitchfork", 14.0, 28.0, 2.2, 0.1, 2],
	[&"wpn_club", 13.0, 36.0, 1.1, 0.2, 1],
	[&"wpn_handaxe", 22.0, 38.0, 1.0, 0.1, 1],
	[&"wpn_sword", 24.0, 42.0, 1.3, 0.2, 1],
]
var _rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning


func _npc(armour: float = 0.0) -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.health = 1000.0
	d.health_max = 1000.0
	d.armour = armour
	return d


func _f(row: Dictionary, key: String) -> float:
	var v: float = row[key]
	return v


func _row(r: Array) -> Dictionary:
	return {"id": r[0], "light": r[1], "heavy": r[2], "reach": r[3], "ap": r[4], "hands": r[5]}


func test_weapon_values_match_the_table() -> void:
	for raw: Array in TABLE:
		var row: Dictionary = _row(raw)
		var wid: StringName = row["id"]
		var w: WeaponDef = Content.weapon(wid)
		assert_not_null(w, "%s missing" % wid)
		if w == null:
			continue
		assert_almost(w.damage_light, _f(row, "light"), 0.0001, "%s light" % w.id)
		assert_almost(w.damage_heavy, _f(row, "heavy"), 0.0001, "%s heavy" % w.id)
		assert_almost(w.reach, _f(row, "reach"), 0.0001, "%s reach" % w.id)
		assert_almost(w.armour_pierce, _f(row, "ap"), 0.0001, "%s ap" % w.id)
		assert_eq(w.hands, row["hands"], "%s hands" % w.id)
		assert_eq(w.move_ids.size(), 4, "%s moves" % w.id)
	assert_almost(Content.weapon(&"wpn_sword").parry_bonus_s, 0.04, 0.0001, "sword parry window +40 ms")


func test_damage_through_combat_rules() -> void:
	for raw: Array in TABLE:
		var row: Dictionary = _row(raw)
		var wid: StringName = row["id"]
		var w: WeaponDef = Content.weapon(wid)
		for i: int in range(4):
			var mv: MoveDef = Content.get_def(w.move_ids[i]) as MoveDef
			var want: float = (_f(row, "heavy") if i == 3 else _f(row, "light")) * mv.damage_scale
			var hit: HitInfo = HitBuilder.build(w, mv, 1.0)
			var res: HitResult = CombatRules.resolve(hit, _npc(), _rules)
			assert_almost(res.damage_dealt, want, 0.0001, "%s damage" % mv.id)
			# Armour 0.5: share removed before AP.
			var armoured: HitResult = CombatRules.resolve(hit, _npc(0.5), _rules)
			assert_almost(armoured.damage_dealt, want * (1.0 - 0.5 * (1.0 - _f(row, "ap"))), 0.0001, "%s vs armour" % mv.id)
			# Head: x2 and a 1.2 s stun.
			hit.part = Enums.BodyPart.HEAD
			var head: HitResult = CombatRules.resolve(hit, _npc(), _rules)
			assert_almost(head.damage_dealt, want * 2.0, 0.0001, "%s head" % mv.id)
			assert_almost(head.stagger_s, 1.2, 0.0001, "%s head stun" % mv.id)


func test_soul_multiplier_scales_every_blow() -> void:
	var w: WeaponDef = Content.weapon(&"wpn_handaxe")
	var mv: MoveDef = Content.get_def(w.move_ids[3]) as MoveDef
	var hit: HitInfo = HitBuilder.build(w, mv, 1.25)
	assert_almost(CombatRules.resolve(hit, _npc(), _rules).damage_dealt, 38.0 * 1.25, 0.0001)


func test_stamina_stagger_and_chain_data() -> void:
	for raw: Array in TABLE:
		var row: Dictionary = _row(raw)
		var wid: StringName = row["id"]
		var w: WeaponDef = Content.weapon(wid)
		for i: int in range(4):
			var mv: MoveDef = Content.get_def(w.move_ids[i]) as MoveDef
			if i < 3:
				assert_true(mv.stamina >= 8.0 and mv.stamina <= 14.0, "%s light stamina %.1f" % [mv.id, mv.stamina])
				assert_eq(mv.kind, Enums.MoveKind.LIGHT, "%s kind" % mv.id)
			else:
				assert_true(mv.stamina >= 20.0 and mv.stamina <= 30.0, "%s heavy stamina %.1f" % [mv.id, mv.stamina])
				assert_eq(mv.kind, Enums.MoveKind.HEAVY, "%s kind" % mv.id)
			assert_almost(mv.stagger, CombatRules.stagger_for(mv.kind, w.tags, _rules), 0.0001, "%s stagger" % mv.id)
			assert_true(mv.grip_path != null and mv.grip_path.point_count == mv.grip_rotation.size(), "%s path and rotations" % mv.id)
			assert_not_null(mv.timing, "%s timing" % mv.id)
			if i < 2:
				assert_eq(mv.next_moves, [w.move_ids[i + 1]] as Array[StringName], "%s chains on" % mv.id)
			# the first light move leaves a hit inside 250 ms of the press
			if i == 0:
				assert_true(mv.windup_s <= 0.16, "%s windup %.2f" % [mv.id, mv.windup_s])
		var l1: MoveDef = Content.get_def(w.move_ids[0]) as MoveDef
		var l3: MoveDef = Content.get_def(w.move_ids[2]) as MoveDef
		assert_true(l1.stamina <= l3.stamina + 0.001, "the third blow costs the most")


func test_stagger_values() -> void:
	# 25 light, 60 heavy, x1.5 for the club.
	assert_almost((Content.get_def(&"mv_sword_light_1") as MoveDef).stagger, 25.0, 0.0001)
	assert_almost((Content.get_def(&"mv_sword_heavy") as MoveDef).stagger, 60.0, 0.0001)
	assert_almost((Content.get_def(&"mv_club_light_1") as MoveDef).stagger, 37.5, 0.0001)
	assert_almost((Content.get_def(&"mv_club_heavy") as MoveDef).stagger, 90.0, 0.0001)


func test_move_pose_follows_data() -> void:
	var mv: MoveDef = Content.get_def(&"mv_sword_light_1") as MoveDef
	var mp: MovePose = MovePose.new(mv)
	var start: Transform3D = mp.sample(0.0)
	var end: Transform3D = mp.sample(1.0)
	assert_true(start.origin.distance_to(end.origin) < 0.001, "a move starts and ends at the guard")
	var strike: Transform3D = mp.sample(mp.active_end())
	assert_true(strike.origin.distance_to(start.origin) > 0.2, "the strike is far from the guard")
	assert_true(mp.active_start() < mp.active_end())
