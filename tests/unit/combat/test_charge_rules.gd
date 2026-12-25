extends TestCase
## P3-98: the pure part of the charged blow (HitBuilder.charge_at, HitBuilder.charged): from the light blow's numbers to the heavy's.

const MELEE: Array[StringName] = [&"knife", &"pitchfork", &"club", &"handaxe", &"sword"]


func _built(key: StringName, move: String) -> HitInfo:
	return HitBuilder.build(Content.weapon(StringName("wpn_%s" % key)), Content.get_def(StringName("mv_%s_%s" % [key, move])) as MoveDef, 1.0)


func test_charge_grows_from_the_threshold_to_full() -> void:
	var feel: CombatFeel = load(FpRig.FEEL_PATH) as CombatFeel
	assert_almost(feel.heavy_hold_s, 0.18, 0.0001)
	assert_almost(feel.heavy_full_s, 0.5, 0.0001)
	assert_almost(HitBuilder.charge_at(0.0, 0.18, 0.5), 0.0, 0.0001)
	assert_almost(HitBuilder.charge_at(0.18, 0.18, 0.5), 0.0, 0.0001)
	assert_almost(HitBuilder.charge_at(0.34, 0.18, 0.5), 0.5, 0.0001)
	assert_almost(HitBuilder.charge_at(0.5, 0.18, 0.5), 1.0, 0.0001)
	assert_almost(HitBuilder.charge_at(3.0, 0.18, 0.5), 1.0, 0.0001)


func test_damage_and_stagger_at_no_half_and_full_charge() -> void:
	for key: StringName in MELEE:
		var light: HitInfo = _built(key, "light_1")
		var heavy: HitInfo = _built(key, "heavy")
		var none: HitInfo = HitBuilder.charged(_built(key, "heavy"), light, 0.0)
		assert_almost(none.damage, light.damage, 0.0001, "%s 0" % key)
		assert_almost(none.stagger, light.stagger, 0.0001, "%s 0" % key)
		assert_eq(none.kind, Enums.MoveKind.LIGHT, "%s 0" % key)
		var half: HitInfo = HitBuilder.charged(_built(key, "heavy"), light, 0.5)
		assert_almost(half.damage, (light.damage + heavy.damage) * 0.5, 0.0001, "%s 0.5" % key)
		assert_almost(half.stagger, (light.stagger + heavy.stagger) * 0.5, 0.0001, "%s 0.5" % key)
		assert_eq(half.kind, Enums.MoveKind.LIGHT, "%s: only a full charge is a heavy" % key)
		var full: HitInfo = HitBuilder.charged(_built(key, "heavy"), light, 1.0)
		for field: String in ["damage", "stagger", "kind", "severity", "armour_pierce", "tags", "move_id"]:
			assert_eq(full.get(field), heavy.get(field), "%s full: %s" % [key, field])
