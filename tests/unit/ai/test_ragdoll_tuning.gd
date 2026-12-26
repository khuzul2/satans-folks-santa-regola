extends TestCase
## The death ragdoll's data: which fall a killing blow gives, and which way it goes.


func _info(tags: int, kind: Enums.MoveKind, move: StringName) -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.tags = tags
	h.kind = kind
	h.move_id = move
	return h


func test_each_weapon_and_part_has_its_fall() -> void:
	var t: RagdollTuning = RagdollTuning.load_default()
	var club: HitInfo = _info(Enums.TAG_BLUNT, Enums.MoveKind.LIGHT, &"mv_club_light_1")
	assert_eq(t.kind_of(club, Enums.BodyPart.HEAD), RagdollTuning.CLUB_HEAD)
	assert_eq(t.kind_of(club, Enums.BodyPart.TORSO), RagdollTuning.CLUB_BODY)
	assert_eq(t.kind_of(club, Enums.BodyPart.LEG_R), RagdollTuning.CLUB_LEG)
	assert_eq(t.kind_of(_info(Enums.TAG_SLASH, Enums.MoveKind.HEAVY, &"mv_sword_heavy"), Enums.BodyPart.TORSO), RagdollTuning.CUT)
	assert_eq(t.kind_of(_info(Enums.TAG_PIERCE, Enums.MoveKind.LIGHT, &"mv_pitchfork_light_1"), Enums.BodyPart.TORSO), RagdollTuning.THRUST)
	assert_eq(t.kind_of(_info(Enums.TAG_PIERCE | Enums.TAG_SLASH, Enums.MoveKind.LIGHT, &"mv_knife_light_1"), Enums.BodyPart.TORSO), RagdollTuning.THRUST)
	assert_eq(t.kind_of(_info(Enums.TAG_PIERCE, Enums.MoveKind.SHOT, &"wpn_crossbow"), Enums.BodyPart.TORSO), RagdollTuning.MISSILE)
	assert_eq(t.kind_of(null, Enums.BodyPart.TORSO), RagdollTuning.NONE)
	for kind: StringName in [RagdollTuning.CLUB_HEAD, RagdollTuning.CLUB_BODY, RagdollTuning.CLUB_LEG, RagdollTuning.CUT,
			RagdollTuning.THRUST, RagdollTuning.MISSILE, RagdollTuning.NONE]:
		assert_true(t.falls.has(kind), "a fall for %s" % kind)
	assert_eq(t.joints.size(), ActorRagdoll.plan().size() - 1, "a joint for every part but the pelvis")


func test_an_upward_thrust_still_pushes_away_from_the_attacker() -> void:
	var info: HitInfo = _info(Enums.TAG_PIERCE, Enums.MoveKind.LIGHT, &"mv_pitchfork_light_1")
	info.direction = Vector3(0.05, 0.99, 0.1).normalized()
	var b: RagdollBlow = RagdollBlow.make(info, RagdollTuning.THRUST, Enums.BodyPart.TORSO, Vector3.ZERO, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	assert_true(b.flat.angle_to(Vector3.FORWARD) < deg_to_rad(20.0) and absf(b.flat.y) < 0.001, "flat %s" % b.flat)


func test_the_swing_side_turns_the_heading() -> void:
	var info: HitInfo = _info(Enums.TAG_SLASH, Enums.MoveKind.LIGHT, &"mv_sword_light_1")
	info.direction = Vector3(1.0, 0.0, 0.0)
	var b: RagdollBlow = RagdollBlow.make(info, RagdollTuning.CUT, Enums.BodyPart.TORSO, Vector3.ZERO, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	assert_true(b.flat.x > 0.3 and b.flat.z < -0.5, "flat %s" % b.flat)


func test_every_long_skirted_body_is_one_that_exists() -> void:
	var t: RagdollTuning = RagdollTuning.load_default()
	assert_true(t.long_skirt_models.size() > 0)
	for model: String in t.long_skirt_models:
		assert_true(ResourceLoader.exists("res://assets/forged/characters/%s/%s.glb" % [model, model]), model)


func test_the_skirt_settle_numbers_are_sane() -> void:
	var t: RagdollTuning = RagdollTuning.load_default()
	assert_true(t.settle_knee_m > 0.0 and t.settle_knee_m < t.settle_cap_m and t.settle_cap_m < t.settle_hips_near_m,
			"knee %.2f, cap %.2f, hips %.2f" % [t.settle_knee_m, t.settle_cap_m, t.settle_hips_near_m])
	assert_true(t.settle_ramp_from_m < t.settle_ramp_to_m and t.settle_ramp_to_m < 0.5, "the ramp ends on the thigh")
	assert_true(t.settle_widen >= 0.0 and t.settle_widen < 0.5 and t.settle_ease_s > 0.0 and t.settle_cull_margin_m > 0.0)


## The three body shaders share one settle: each includes it and calls it behind the same single uniform branch.
func test_every_body_shader_carries_the_same_settle() -> void:
	for path: String in ["res://shaders/master_skin.gdshader", "res://shaders/exact_skin.gdshader", "res://shaders/exact_inside.gdshader"]:
		var code: String = (load(path) as Shader).code
		assert_true(code.contains("#include \"res://shaders/inc/skirt_settle.gdshaderinc\""), path)
		assert_true(code.contains("if (settle_hip.w > 0.0 && !hide)"), path)
		assert_true(code.contains("skirt_settle(MODEL_MATRIX, seg, VERTEX, NORMAL, "), path)
