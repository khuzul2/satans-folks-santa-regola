class_name TestWoundTrack
extends TestCase
## GD 8.3: wound points 0..9, tiers, the cap below Grievous, bleed-out, bandage, fading.

var t: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning


func test_tier_rows() -> void:
	var rows: Array[Vector2i] = [
		Vector2i(0, Enums.WoundTier.UNHURT),
		Vector2i(1, Enums.WoundTier.GLANCING), Vector2i(2, Enums.WoundTier.GLANCING),
		Vector2i(3, Enums.WoundTier.MINOR), Vector2i(4, Enums.WoundTier.MINOR),
		Vector2i(5, Enums.WoundTier.MAJOR), Vector2i(6, Enums.WoundTier.MAJOR),
		Vector2i(7, Enums.WoundTier.GRIEVOUS), Vector2i(8, Enums.WoundTier.GRIEVOUS),
		Vector2i(9, Enums.WoundTier.DEAD),
	]
	for row: Vector2i in rows:
		assert_eq(WoundTrack.tier(row.x, t), row.y, "points %d" % row.x)


func test_hits_add_their_severity() -> void:
	assert_eq(WoundTrack.add_hit(0, 1, t), 1)
	assert_eq(WoundTrack.add_hit(0, 2, t), 2)
	assert_eq(WoundTrack.add_hit(0, 3, t), 3)
	assert_eq(WoundTrack.add_hit(3, 2, t), 5)


func test_a_hit_from_below_grievous_cannot_pass_8() -> void:
	assert_eq(WoundTrack.add_hit(6, 3, t), 8)
	assert_eq(WoundTrack.add_hit(5, 3, t), 8)
	assert_eq(WoundTrack.add_hit(6, 2, t), 8)
	assert_eq(WoundTrack.add_hit(6, 1, t), 7)
	assert_eq(WoundTrack.add_hit(4, 3, t), 7)
	assert_false(WoundTrack.is_dead(WoundTrack.add_hit(6, 3, t), t))


func test_only_a_grievous_player_can_die() -> void:
	assert_eq(WoundTrack.add_hit(7, 2, t), 9)
	assert_eq(WoundTrack.add_hit(7, 1, t), 8)
	assert_eq(WoundTrack.add_hit(8, 1, t), 9)
	assert_eq(WoundTrack.add_hit(7, 3, t), 9, "clamped to 9")
	assert_true(WoundTrack.is_dead(9, t))
	for start: int in range(0, 7):
		assert_false(WoundTrack.is_dead(WoundTrack.add_hit(start, 3, t), t), "from %d" % start)


func test_bleed_out_in_45_seconds() -> void:
	assert_almost(WoundTrack.bleed_out_left(0.0, t), 45.0)
	assert_almost(WoundTrack.bleed_out_left(30.0, t), 15.0)
	assert_false(WoundTrack.bled_out(44.9, t))
	assert_true(WoundTrack.bled_out(45.0, t))
	assert_almost(WoundTrack.bleed_out_left(60.0, t), 0.0)


func test_bandage_only_when_grievous_with_a_charge_once_a_night() -> void:
	assert_true(WoundTrack.can_bandage(7, true, false, t))
	assert_true(WoundTrack.can_bandage(8, true, false, t))
	assert_false(WoundTrack.can_bandage(6, true, false, t), "Major: no")
	assert_false(WoundTrack.can_bandage(9, true, false, t), "dead")
	assert_false(WoundTrack.can_bandage(8, false, false, t), "one charge")
	assert_false(WoundTrack.can_bandage(8, true, true, t), "not twice in one night")


func test_bandage_result_and_duration() -> void:
	assert_eq(WoundTrack.bandage_result_points(t), 6)
	assert_eq(WoundTrack.tier(6, t), Enums.WoundTier.MAJOR)
	assert_almost(WoundTrack.bandage_duration_s(false, t), 10.0)
	assert_almost(WoundTrack.bandage_duration_s(true, t), 13.0, 0.0001, "Black Veins stage 2")
	assert_almost(t.bandage_walk_speed, 1.0)


func test_glancing_fades_one_point_per_40_s() -> void:
	assert_eq(WoundTrack.points_after_fade(2, 39.9, t), 2)
	assert_eq(WoundTrack.points_after_fade(2, 40.0, t), 1)
	assert_eq(WoundTrack.points_after_fade(2, 80.0, t), 0)
	assert_eq(WoundTrack.points_after_fade(1, 400.0, t), 0)
	assert_eq(WoundTrack.points_after_fade(3, 400.0, t), 3, "Minor does not fade")
	assert_eq(WoundTrack.points_after_fade(7, 400.0, t), 7)


func test_true_healing() -> void:
	assert_eq(WoundTrack.points_after_inn(8, t), 2)
	assert_eq(WoundTrack.points_after_inn(1, t), 1, "never raises")
	assert_eq(WoundTrack.points_after_herbalist(8), 0)
	assert_almost(t.inn_heal_s, 30.0)
	assert_almost(t.herbalist_heal_s, 15.0)


func test_tier_effects() -> void:
	assert_almost(WoundTrack.stamina_regen_multiplier(2, t), 1.0)
	assert_almost(WoundTrack.stamina_regen_multiplier(3, t), 0.9)
	assert_almost(WoundTrack.max_stamina_multiplier(4, t), 1.0)
	assert_almost(WoundTrack.max_stamina_multiplier(5, t), 0.75)
	assert_almost(WoundTrack.speed_multiplier(4, t), 1.0)
	assert_almost(WoundTrack.speed_multiplier(5, t), 0.9)
	assert_almost(WoundTrack.speed_multiplier(7, t), 0.5)
	assert_true(WoundTrack.can_sprint(6, t))
	assert_false(WoundTrack.can_sprint(7, t))
	assert_false(WoundTrack.leaves_blood_drops(2, t))
	assert_true(WoundTrack.leaves_blood_drops(3, t))
	assert_false(WoundTrack.steady_bleeding_trail(4, t))
	assert_true(WoundTrack.steady_bleeding_trail(5, t))
