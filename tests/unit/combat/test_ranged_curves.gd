extends TestCase
## P2-A: the bow's draw curves (speed and damage grow steeply with the draw) and the crossbow's one-press crank timing.

func _tun() -> RangedTuning:
	return load("res://content/rules/ranged.tres") as RangedTuning


func test_draw_curve_is_a_power_curve() -> void:
	assert_almost(ProjectileRules.draw_curve(0.0, 1.9), 0.0, 0.0001)
	assert_almost(ProjectileRules.draw_curve(1.0, 1.9), 1.0, 0.0001)
	assert_almost(ProjectileRules.draw_curve(0.5, 2.0), 0.25, 0.0001)
	assert_almost(ProjectileRules.draw_curve(-1.0, 2.0), 0.0, 0.0001, "clamped")
	assert_almost(ProjectileRules.draw_curve(3.0, 2.0), 1.0, 0.0001, "clamped")


func test_a_short_draw_lobs_and_hits_well_under_half_of_a_full_one() -> void:
	var t: RangedTuning = _tun()
	var w: WeaponDef = Content.weapon(&"wpn_bow")
	var full_dmg: float = PlayerRanged.bow_damage_at(1.0, t, w)
	var full_speed: float = PlayerRanged.bow_speed_at(1.0, t)
	assert_almost(full_dmg, w.draw_damage_max, 0.001)
	assert_almost(full_speed, t.bow_speed_max, 0.001)
	for f: float in [0.0, 0.15, 0.3, 0.45]:
		assert_true(PlayerRanged.bow_damage_at(f, t, w) < full_dmg * 0.5, "draw share %.2f: damage under half of full (%.1f of %.1f)" % [f, PlayerRanged.bow_damage_at(f, t, w), full_dmg])
	assert_true(PlayerRanged.bow_speed_at(0.3, t) < full_speed * 0.5, "a short draw is slow (%.1f m/s)" % PlayerRanged.bow_speed_at(0.3, t))
	var prev_d: float = -1.0
	var prev_s: float = -1.0
	for i: int in range(0, 11):
		var f: float = float(i) / 10.0
		assert_true(PlayerRanged.bow_damage_at(f, t, w) >= prev_d, "damage never falls as the draw grows")
		assert_true(PlayerRanged.bow_speed_at(f, t) >= prev_s, "speed never falls as the draw grows")
		prev_d = PlayerRanged.bow_damage_at(f, t, w)
		prev_s = PlayerRanged.bow_speed_at(f, t)
	assert_true(full_dmg > Content.weapon(&"wpn_throwing_knife").damage_light, "a full draw out-hits a thrown knife")


func test_a_short_draw_drops_where_a_full_draw_flies_flat() -> void:
	var t: RangedTuning = _tun()
	var spec: ProjectileSpec = Content.get_def(&"proj_arrow") as ProjectileSpec
	var origin: Vector3 = Vector3(0.0, 1.5, 0.0)
	var slow: float = PlayerRanged.bow_speed_at(0.15, t)
	var fast: float = PlayerRanged.bow_speed_at(1.0, t)
	# Both aimed flat at the crosshair (no solver lift): the drop over 25 m.
	var d_slow: Dictionary = ProjectileRules.at_distance(origin, Vector3(0.0, 0.0, -slow), 25.0, t.gravity, spec.gravity_scale, spec.drag)
	var d_fast: Dictionary = ProjectileRules.at_distance(origin, Vector3(0.0, 0.0, -fast), 25.0, t.gravity, spec.gravity_scale, spec.drag)
	var p_slow: Vector3 = d_slow["point"]
	var p_fast: Vector3 = d_fast["point"]
	var drop_slow: float = origin.y - p_slow.y
	var drop_fast: float = origin.y - p_fast.y
	assert_true(drop_fast < 1.0, "a full draw drops under 1 m over 25 m (%.2f)" % drop_fast)
	assert_true(drop_slow > drop_fast * 4.0, "a short draw drops far more (%.2f against %.2f)" % [drop_slow, drop_fast])


func test_crank_is_one_press_of_three_seconds() -> void:
	var t: RangedTuning = _tun()
	assert_almost(t.crank_s, 3.0, 0.0001)
	assert_true(t.stab_damage_bow < Content.weapon(&"wpn_knife").damage_light, "a stab with an arrow is lighter than a knife's light blow")
	assert_true(t.stab_damage_crossbow < Content.weapon(&"wpn_knife").damage_light)
	assert_true(t.stab_damage_knife <= Content.weapon(&"wpn_knife").damage_light)
	assert_almost(t.stab_reach_m, 1.8, 0.0001)
