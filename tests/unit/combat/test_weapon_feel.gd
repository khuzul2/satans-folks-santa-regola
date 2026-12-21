extends TestCase
## P3-D: the five melee weapons are told apart by timing, weight and reaction, not only by damage: the knife is the quickest and
## lightest, the club the slowest and heaviest, the axe sticks, the sword flows and thrusts, the pitchfork keeps its reach.

const WEAPONS: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]


func _mv(wid: StringName, index: int) -> MoveDef:
	return Content.get_def(Content.weapon(wid).move_ids[index]) as MoveDef


func _cycle(wid: StringName, index: int) -> float:
	var m: MoveDef = _mv(wid, index)
	return m.windup_s + m.active_s + m.recover_s


func test_knife_is_quickest_and_club_slowest() -> void:
	for w: StringName in WEAPONS:
		if w != &"wpn_knife":
			assert_true(_cycle(&"wpn_knife", 0) < _cycle(w, 0) - 0.05, "%s light is clearly slower than the knife's" % w)
		if w != &"wpn_club":
			assert_true(_cycle(&"wpn_club", 0) > _cycle(w, 0) + 0.05, "%s light is clearly quicker than the club's" % w)
	# art-direction.md 5.6: anticipation of a heavy lives in its hold, not in a longer windup (limit 0.40 s with the blend); the club keeps
	# its identity as the longest raise of the five heavies (a tie counts), with the longest recovery.
	var club_heavy: MoveDef = _mv(&"wpn_club", 3)
	for w: StringName in WEAPONS:
		assert_true(club_heavy.windup_s >= _mv(w, 3).windup_s, "the club heavy has the longest windup of the heavies (%s)" % w)
		assert_true(club_heavy.recover_s >= _mv(w, 3).recover_s, "the club heavy recovers the slowest (%s)" % w)
	assert_true(_mv(&"wpn_knife", 0).windup_s <= 0.06, "the knife has a tiny wind-up")


func test_weight_of_the_blow_follows_the_weapon() -> void:
	var knife: MeleeProfile = MeleeProfile.for_weapon(&"wpn_knife")
	var club: MeleeProfile = MeleeProfile.for_weapon(&"wpn_club")
	var axe: MeleeProfile = MeleeProfile.for_weapon(&"wpn_handaxe")
	var sword: MeleeProfile = MeleeProfile.for_weapon(&"wpn_sword")
	assert_true(_mv(&"wpn_club", 0).hit_stop_s * club.hit_stop_mult > 3.0 * _mv(&"wpn_knife", 0).hit_stop_s * knife.hit_stop_mult, "club hit-stop dwarfs the knife's")
	assert_true(club.shake_mult > sword.shake_mult and sword.shake_mult >= knife.shake_mult * 0.99)
	assert_true(club.knockdown_heavy and not knife.knockdown_heavy and not sword.knockdown_heavy)
	assert_true(club.knockback_heavy_m > 1.0 and axe.knockback_heavy_m < 0.0, "the club throws, the axe hooks")
	assert_true(axe.drag_s > 0.0 and axe.drag_rate < 0.5 and knife.drag_s == 0.0 and club.drag_s == 0.0, "only the axe sticks")
	assert_true(knife.bleeds and not club.bleeds)
	assert_true(knife.move_mult > sword.move_mult and sword.move_mult > club.move_mult, "walking speed while swinging: knife, sword, club")
	assert_true(knife.lunge_for(3) > 0.5 and sword.lunge_for(3) > 0.5 and club.lunge_for(0) == 0.0, "the knife and sword heavies lunge")
	assert_true(sword.chain_open_for(0) < club.chain_open_for(0), "the sword flows into the next cut sooner than the club")


func test_every_weapon_has_its_own_hit_sound() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for w: StringName in WEAPONS:
		var cue: StringName = MeleeProfile.for_weapon(w).hit_cue
		assert_true(cue != &"" and CombatCues.WEAPON_HITS.has(cue), "%s has a hit cue" % w)
		assert_true(Content.get_def(StringName("cue_" + String(cue))) != null, "%s exists in content" % cue)
		seen[cue] = true
	assert_eq(seen.size(), 5, "five different hit sounds")
