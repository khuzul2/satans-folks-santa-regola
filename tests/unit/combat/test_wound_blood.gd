extends TestCase
## P2-C: the blood bar behind each wound point. Overflow math, the cap below Grievous, blocked blows, and that the enemy
## archetypes' own damage values now give clearly different results (wolf bite, villager punch, watchman sword).

const PER_POINT: float = 20.0
var _rules: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning
var _wounds: WoundTuning = load("res://content/rules/wounds.tres") as WoundTuning


func test_a_small_blow_drains_the_bar_and_adds_no_point() -> void:
	var s: WoundBlood.Step = WoundBlood.drain(0, 1.0, 8.0, PER_POINT, _rules)
	assert_eq(s.points, 0)
	assert_almost(s.blood, 0.6, 0.0001)


func test_the_bar_empties_into_a_point_and_refills_with_the_overflow_carried() -> void:
	var points: int = 0
	var blood: float = 1.0
	var seen: Array[int] = []
	for i: int in range(3):
		var s: WoundBlood.Step = WoundBlood.drain(points, blood, 8.0, PER_POINT, _rules)
		points = s.points
		blood = s.blood
		seen.append(points)
	assert_eq(seen, [0, 0, 1] as Array[int], "three blows of 8: the third empties the first bar")
	assert_almost(blood, 0.8, 0.0001, "and 4 of 8 carried into the next bar")


func test_an_exact_bar_adds_one_point_and_a_full_bar() -> void:
	var s: WoundBlood.Step = WoundBlood.drain(0, 1.0, 20.0, PER_POINT, _rules)
	assert_eq(s.points, 1)
	assert_almost(s.blood, 1.0, 0.0001)


func test_a_heavy_blow_crosses_several_points() -> void:
	var s: WoundBlood.Step = WoundBlood.drain(0, 1.0, 70.0, PER_POINT, _rules)
	assert_eq(s.points, 3)
	assert_almost(s.blood, 0.5, 0.0001)
	var t: WoundBlood.Step = WoundBlood.drain(2, 0.25, 10.0, PER_POINT, _rules)
	assert_eq(t.points, 3, "2.75 + 0.5 crosses to 3")
	assert_almost(t.blood, 0.75, 0.0001)


func test_the_cap_from_below_grievous_and_death_from_grievous() -> void:
	var a: WoundBlood.Step = WoundBlood.drain(5, 1.0, 400.0, PER_POINT, _rules)
	assert_eq(a.points, _rules.wound_cap_from_below, "Grievous is a moment, never a surprise death")
	assert_almost(a.blood, 1.0, 0.0001)
	var b: WoundBlood.Step = WoundBlood.drain(7, 1.0, 100.0, PER_POINT, _rules)
	assert_eq(b.points, _rules.wound_points_max, "from Grievous a blow can kill")


func test_a_blocked_blow_is_worth_less_and_a_bare_severity_is_a_whole_point() -> void:
	assert_almost(WoundBlood.blow_damage(40.0, 1, 2, PER_POINT), 20.0, 0.0001, "severity 2 blocked to 1: half")
	assert_almost(WoundBlood.blow_damage(40.0, 0, 2, PER_POINT), 0.0, 0.0001, "fully blocked")
	assert_almost(WoundBlood.blow_damage(0.0, 2, 2, PER_POINT), 40.0, 0.0001, "no damage value: severity x bar")


func _first_blow(archetype_path: String, weapon_id: StringName, attack_index: int, profile_severity: int) -> HitInfo:
	var arch: ArchetypeDef = load(archetype_path) as ArchetypeDef
	var weapon: WeaponDef = null
	if weapon_id != &"":
		weapon = Content.get_def(weapon_id) as WeaponDef
	return EnemyHit.build(&"t", Enums.Faction.VILLAGE, arch.attacks[attack_index], weapon, profile_severity)


func _points_of(info: HitInfo) -> float:
	return WoundBlood.blow_damage(info.damage, clampi(info.severity, 1, 3), clampi(info.severity, 1, 3), _wounds.blood_per_point) / _wounds.blood_per_point


func test_enemy_archetypes_hurt_by_their_own_damage() -> void:
	var fodder: float = _points_of(_first_blow("res://content/actors/arch_fodder_proto.tres", &"", 0, 1))
	var wolf: float = _points_of(_first_blow("res://content/actors/arch_wolf.tres", &"", 0, 1))
	var sword: float = _points_of(_first_blow("res://content/actors/arch_watchman.tres", &"wpn_sword", 0, 1))
	var heavy: float = _points_of(_first_blow("res://content/actors/arch_watchman.tres", &"wpn_sword", 1, 1))
	print("[P2C] wound points per blow: fodder %.2f, wolf %.2f, watchman sword %.2f, watchman heavy %.2f" % [fodder, wolf, sword, heavy])
	assert_true(fodder < 1.0 and wolf < 1.0, "teeth and rakes take many blows to make a point")
	assert_true(wolf > fodder, "a wolf bite beats a fodder rake")
	assert_true(sword > wolf * 2.0, "a sword is clearly worse than a bite")
	assert_true(heavy > sword * 1.4, "a heavy blow is clearly worse than a light one")
