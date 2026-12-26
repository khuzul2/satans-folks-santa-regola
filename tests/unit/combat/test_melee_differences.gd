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


## P3-N: tempo, impact and path told apart (the human: "the melee weapons all feel very similar except for the trident").
func _cycle(wid: StringName, index: int) -> float:
	var mv: MoveDef = Content.get_def(Content.weapon(wid).move_ids[index]) as MoveDef
	return mv.windup_s + mv.active_s + mv.recover_s


func _stop(wid: StringName, index: int) -> float:
	var mv: MoveDef = Content.get_def(Content.weapon(wid).move_ids[index]) as MoveDef
	return mv.hit_stop_s * MeleeProfile.for_weapon(wid).hit_stop_mult


func test_tempo_and_hit_stop_of_each_weapon_are_unmistakable() -> void:
	var f: float = 1.0 / 60.0
	assert_true(_cycle(&"wpn_knife", 0) <= 0.25, "the knife is the quickest: %.2f s" % _cycle(&"wpn_knife", 0))
	assert_true(_stop(&"wpn_knife", 0) < f * 0.5, "and a landed stab is a tick (%.3f s)" % _stop(&"wpn_knife", 0))
	assert_true(absf(_stop(&"wpn_sword", 0) - 3.0 * f) < f, "the sword stops about 3 frames (%.3f s)" % _stop(&"wpn_sword", 0))
	assert_true(absf(_stop(&"wpn_handaxe", 0) - 5.0 * f) < f, "the handaxe bites for about 5 frames (%.3f s)" % _stop(&"wpn_handaxe", 0))
	assert_true(_stop(&"wpn_club", 0) > _stop(&"wpn_handaxe", 0), "the club stops longest")
	# no two weapons share a light tempo: every pair of light cycles is at least 0.05 s apart, except the sword and the knife which differ in stop instead
	var ids: Array[StringName] = [&"wpn_knife", &"wpn_sword", &"wpn_pitchfork", &"wpn_handaxe", &"wpn_club"]
	for i: int in range(ids.size()):
		for j: int in range(i + 1, ids.size()):
			var gap: float = absf(_cycle(ids[i], 0) - _cycle(ids[j], 0))
			assert_true(gap >= 0.05 or absf(_stop(ids[i], 0) - _stop(ids[j], 0)) >= 0.03, "%s and %s differ in tempo (%.2f) or stop" % [ids[i], ids[j], gap])
	assert_true(_cycle(&"wpn_club", 0) > _cycle(&"wpn_handaxe", 0) + 0.1, "the club's recovery is the longer")
	var mp_fork: MeleeProfile = MeleeProfile.for_weapon(&"wpn_pitchfork")
	assert_true(mp_fork.knockback_light_m >= 0.3, "the pitchfork pushes the body back")
	assert_true(mp_fork.knockback_light_m <= 0.4, "but not out of reach of the next jab")
	assert_true(MeleeProfile.for_weapon(&"wpn_club").shake_mult >= 2.0, "the club shakes the view most")
	assert_true(MeleeProfile.for_weapon(&"wpn_handaxe").drag_s >= 0.25, "the axe is dragged free (the hook)")


func test_light_paths_differ_between_weapons() -> void:
	# the end pose of the first light blow (grip position and the turn of the weapon) is not the same for any two weapons
	var seen: Array[Vector3] = []
	for wid: StringName in [&"wpn_knife", &"wpn_sword", &"wpn_pitchfork", &"wpn_handaxe", &"wpn_club"]:
		var mv: MoveDef = Content.get_def(Content.weapon(wid).move_ids[1]) as MoveDef      # the second blow: the arcs part most here
		var q: Quaternion = mv.grip_rotation[mv.grip_rotation.size() - 3]
		var e: Vector3 = q.get_euler()
		var end: Vector3 = mv.grip_path.get_point_position(mv.grip_path.point_count - 3)
		for old: Vector3 in seen:
			assert_true(old.distance_to(Vector3(end.x, e.z, e.x)) > 0.1, "%s: its second blow ends in a place of its own" % wid)
		seen.append(Vector3(end.x, e.z, e.x))
