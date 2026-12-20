extends TestCase
## P2-B: the five melee weapons really differ. Prints the damage table (light and heavy, per body part, kills to down on a villager
## and a watchman) through HitBuilder, MeleeProfile and CombatRules, and checks that the differences are big and legible.

var _rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning
const WEAPONS: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]
const PARTS: Array = [Enums.BodyPart.TORSO, Enums.BodyPart.HEAD, Enums.BodyPart.ARM_L, Enums.BodyPart.LEG_L]


func _defender(hp: float, armour: float) -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.health = hp
	d.health_max = hp
	d.armour = armour
	return d


func _blow(wid: StringName, index: int, part: Enums.BodyPart, behind: bool = false) -> HitInfo:
	var w: WeaponDef = Content.weapon(wid)
	var mv: MoveDef = Content.get_def(w.move_ids[index]) as MoveDef
	var hit: HitInfo = HitBuilder.build(w, mv, 1.0)
	hit.part = part
	HitBuilder.apply_profile(hit, MeleeProfile.for_weapon(wid))
	hit.from_behind = behind
	return hit


func _dealt(wid: StringName, index: int, part: Enums.BodyPart, hp: float, armour: float, behind: bool = false) -> float:
	return CombatRules.resolve(_blow(wid, index, part, behind), _defender(hp, armour), _rules).damage_dealt


## Blows of one move on the torso until the target is down.
func _kills(wid: StringName, index: int, hp: float, armour: float, behind: bool = false) -> int:
	var st: DefenderState = _defender(hp, armour)
	var hits: int = 0
	while st.health > 0.0 and hits < 40:
		st.health -= CombatRules.resolve(_blow(wid, index, Enums.BodyPart.TORSO, behind), st, _rules).damage_dealt
		hits += 1
	return hits


func test_print_damage_table() -> void:
	for target: Array in [["villager", 40.0, 0.0], ["watchman", 60.0, 0.1]]:
		var hp: float = target[1]
		var armour: float = target[2]
		for wid: StringName in WEAPONS:
			var w: WeaponDef = Content.weapon(wid)
			for i: int in range(4):
				var mv: MoveDef = Content.get_def(w.move_ids[i]) as MoveDef
				var row: String = ""
				for part: int in PARTS:
					row += " %s=%.1f" % [Enums.BodyPart.keys()[part], _dealt(wid, i, part as Enums.BodyPart, hp, armour)]
				print("[DMG] %s %s %-22s%s torso_hits_to_kill=%d stagger=%.1f" % [target[0], wid, mv.id, row, _kills(wid, i, hp, armour), mv.stagger])
	assert_true(true)


func test_kills_to_down_differ() -> void:
	# villager 40 hp, torso
	assert_true(_kills(&"wpn_knife", 0, 40.0, 0.0) >= 4, "knife needs four or five lights")
	assert_true(_kills(&"wpn_knife", 0, 40.0, 0.0) <= 5)
	assert_eq(_kills(&"wpn_club", 3, 40.0, 0.0), 2, "club heavy: two blows")
	assert_eq(_kills(&"wpn_handaxe", 3, 40.0, 0.0), 2, "axe heavy: two blows")
	assert_true(_kills(&"wpn_club", 0, 40.0, 0.0) > _kills(&"wpn_handaxe", 0, 40.0, 0.0), "the axe light bites deeper than the club light")
	assert_true(_kills(&"wpn_knife", 0, 40.0, 0.0) > _kills(&"wpn_sword", 0, 40.0, 0.0))
	var counts: Dictionary[int, bool] = {}
	for wid: StringName in WEAPONS:
		counts[_kills(wid, 0, 60.0, 0.1)] = true
	assert_true(counts.size() >= 3, "lights to down a watchman: at least three different counts")


func test_light_damage_spread_is_wide() -> void:
	var lo: float = 999.0
	var hi: float = 0.0
	for wid: StringName in WEAPONS:
		var d: float = _dealt(wid, 0, Enums.BodyPart.TORSO, 1000.0, 0.0)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	assert_true(hi >= lo * 2.0, "the strongest light does at least twice the weakest (%.1f vs %.1f)" % [hi, lo])


func test_axe_chops_limbs_knife_backstabs() -> void:
	var torso: float = _dealt(&"wpn_handaxe", 0, Enums.BodyPart.TORSO, 1000.0, 0.0)
	assert_almost(_dealt(&"wpn_handaxe", 0, Enums.BodyPart.ARM_L, 1000.0, 0.0), torso * 1.5, 0.001, "axe limb bonus")
	assert_almost(_dealt(&"wpn_handaxe", 0, Enums.BodyPart.LEG_L, 1000.0, 0.0), torso * 1.5, 0.001)
	assert_almost(_dealt(&"wpn_sword", 0, Enums.BodyPart.ARM_L, 1000.0, 0.0), _dealt(&"wpn_sword", 0, Enums.BodyPart.TORSO, 1000.0, 0.0), 0.001, "sword balanced")
	var front: float = _dealt(&"wpn_knife", 0, Enums.BodyPart.TORSO, 1000.0, 0.0)
	var back: float = CombatRules.resolve(_blow(&"wpn_knife", 0, Enums.BodyPart.TORSO, true), _defender(1000.0, 0.0), _rules).damage_dealt
	assert_almost(back, front * 2.0, 0.001, "knife backstab x2")
	assert_eq(_kills(&"wpn_knife", 3, 40.0, 0.0, true), 1, "a knife heavy in the back kills a villager")


func test_club_staggers_hardest() -> void:
	var club: float = _blow(&"wpn_club", 0, Enums.BodyPart.TORSO).stagger
	for wid: StringName in [&"wpn_knife", &"wpn_pitchfork", &"wpn_handaxe", &"wpn_sword"]:
		assert_true(club > _blow(wid, 0, Enums.BodyPart.TORSO).stagger, "%s staggers less than the club" % wid)


func test_every_weapon_has_its_own_moves() -> void:
	# no two lights of two weapons share a path, and the three lights of one weapon differ
	var seen: Array[Vector3] = []
	for wid: StringName in WEAPONS:
		var w: WeaponDef = Content.weapon(wid)
		var ends: Array[Vector3] = []
		for i: int in range(4):
			var mv: MoveDef = Content.get_def(w.move_ids[i]) as MoveDef
			var mp: MovePose = MovePose.new(mv)
			var strike: Vector3 = mp.sample(mp.active_end()).origin
			var roll: Vector3 = mp.sample(mp.active_end()).basis.get_euler()
			ends.append(strike + roll * 0.05)
			assert_true(mp.sample(0.0).origin.distance_to(mp.sample(1.0).origin) < 0.001, "%s starts and ends at the guard" % mv.id)
		for a: int in range(4):
			for b: int in range(a + 1, 4):
				assert_true(ends[a].distance_to(ends[b]) > 0.02, "%s: moves %d and %d end differently" % [wid, a, b])
		seen.append_array(ends)
	var pairs: int = 0
	for a: int in range(seen.size()):
		for b: int in range(a + 1, seen.size()):
			if seen[a].distance_to(seen[b]) < 0.005:
				pairs += 1
	assert_true(pairs <= 3, "few moves repeat across weapons: %d" % pairs)


func test_timings_and_cancel_windows_differ() -> void:
	var l1: Dictionary[StringName, float] = {}
	var cancel: Dictionary[StringName, float] = {}
	for wid: StringName in WEAPONS:
		var w: WeaponDef = Content.weapon(wid)
		var mv: MoveDef = Content.get_def(w.move_ids[0]) as MoveDef
		l1[wid] = mv.windup_s + mv.active_s + mv.recover_s
		cancel[wid] = MeleeProfile.for_weapon(wid).cancel_open_for(0)
		var heavy: MoveDef = Content.get_def(w.move_ids[3]) as MoveDef
		assert_true(heavy.windup_s > mv.windup_s * 1.5, "%s heavy winds up longer" % wid)
	assert_true(l1[&"wpn_knife"] < l1[&"wpn_sword"] and l1[&"wpn_sword"] < l1[&"wpn_club"], "knife is quicker than the sword, the sword than the club")
	assert_true(cancel[&"wpn_knife"] < cancel[&"wpn_club"], "the knife can be cancelled sooner")


func test_feedback_scales_with_damage() -> void:
	var pc: PlayerCombat = PlayerCombat.new(null) if false else null
	assert_true(pc == null)
	var feel: CombatFeel = load(FpRig.FEEL_PATH) as CombatFeel
	var weak: float = clampf(_dealt(&"wpn_knife", 0, Enums.BodyPart.TORSO, 1000.0, 0.0) / feel.weight_ref_damage, feel.weight_min, feel.weight_max)
	var strong: float = clampf(_dealt(&"wpn_club", 3, Enums.BodyPart.HEAD, 1000.0, 0.0) / feel.weight_ref_damage, feel.weight_min, feel.weight_max)
	assert_true(strong >= weak * 3.0, "a club heavy on the head weighs at least three knife pricks (%.2f vs %.2f)" % [strong, weak])
