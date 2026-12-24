extends TestCase
## P3-61: which killing blows end a Revived for good (CombatActor.is_final_head_blow).

const MIN: float = 27.0


func _ends(kind: Enums.MoveKind, damage: float, part: Enums.BodyPart = Enums.BodyPart.HEAD, posture: CombatActor.Body = CombatActor.Body.LIVE) -> bool:
	var h: HitInfo = HitInfo.new()
	h.kind = kind
	h.damage = damage
	return CombatActor.is_final_head_blow(h, part, posture, MIN)


func test_the_shipped_threshold() -> void:
	assert_almost(AmbushTuning.load_default().revive_head_blow_damage, MIN, 0.001)


func test_strength() -> void:
	assert_false(_ends(Enums.MoveKind.LIGHT, 26.9), "a weak light blow")
	assert_true(_ends(Enums.MoveKind.LIGHT, MIN), "a light blow at the threshold")
	assert_true(_ends(Enums.MoveKind.LIGHT, 40.0), "a light blow above it")
	assert_true(_ends(Enums.MoveKind.HEAVY, 1.0), "any heavy")
	assert_true(_ends(Enums.MoveKind.EXECUTION, 42.0), "an execution")
	assert_true(_ends(Enums.MoveKind.RIPOSTE, 20.0), "any riposte, the knife's too")


func test_only_melee_to_the_head_of_one_in_the_fight() -> void:
	assert_false(_ends(Enums.MoveKind.SHOT, 90.0), "arrow or bolt")
	assert_false(_ends(Enums.MoveKind.THROW, 90.0), "thrown knife")
	assert_false(_ends(Enums.MoveKind.HEAVY, 90.0, Enums.BodyPart.TORSO), "torso")
	assert_false(_ends(Enums.MoveKind.HEAVY, 90.0, Enums.BodyPart.ARM_L), "arm")
	assert_true(_ends(Enums.MoveKind.HEAVY, 90.0, Enums.BodyPart.HEAD, CombatActor.Body.STAGGER), "staggered is still on its feet")
	assert_false(_ends(Enums.MoveKind.HEAVY, 90.0, Enums.BodyPart.HEAD, CombatActor.Body.DOWNED), "lying in the earth")
	assert_true(_ends(Enums.MoveKind.HEAVY, 90.0, Enums.BodyPart.HEAD, CombatActor.Body.KNOCKDOWN), "knocked down is still in the fight")
	assert_false(CombatActor.is_final_head_blow(null, Enums.BodyPart.HEAD, CombatActor.Body.LIVE, MIN), "no blow")
