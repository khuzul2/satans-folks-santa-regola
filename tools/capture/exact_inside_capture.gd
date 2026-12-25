extends "res://tools/capture/exact_cut_capture.gd"
## Pictures of the dark inside of cut bodies (exact cuts): a wounded standing body, an arm off (stump and piece) and a body
## parted through the trunk, at noon and by the lantern. Same seed and cameras every run, so two builds can be compared.
## godot <project> res://tools/capture/exact_inside_capture.tscn -- --out=<dir> --size=640x360


func _run_shots() -> void:
	ExactCuts.enabled = true
	await _inside()


func _inside() -> void:
	var foe: CombatActor = await _foe(_spawn + Vector3(0.0, 0.0, -1.5))
	var body: MeshInstance3D = (foe.get_node("Dismemberment") as Dismemberment).body_mesh()
	var exact_body: ExactBody = ExactBody.of(foe)
	_hand_wounds(exact_body.wounds, body)
	exact_body.wounds.tick(0.0)
	var chest: Vector3 = foe.global_position + Vector3(0.0, 1.22, 0.0)
	await _view(1.45, chest, 62.0)
	await _pair("1_wounded", chest)
	_side(chest + Vector3(0.0, -0.3, 0.0), Vector3(0.9, -0.55, 0.9), 45.0)
	await _both("2_wounded_from_below")
	apply_hour(23.0)
	await _view(1.3, chest, 55.0)
	_sever_right_arm(foe, exact_body)
	await _settle(45)
	var line: PackedVector3Array = ExactCutProbe.line(foe.skeleton, DismemberRules.ARM_UP_R)
	var stump: Vector3 = line[0].lerp(line[1], 0.4)
	var outward: Vector3 = (line[1] - line[0]).normalized()
	_side(stump, (outward + Vector3(0.0, 0.35, 0.6)).normalized() * 0.55, 34.0)
	await _both("3_stump")
	var piece: Vector3 = exact_body.last_piece.global_position
	_p.global_position = Vector3(piece.x, _spawn.y, piece.z + 0.9)
	_side(piece, Vector3(0.35, 0.6, 0.45), 45.0)
	await _both("4_severed_piece")
	await _parted()


func _parted() -> void:
	var at: Vector3 = _spawn + Vector3(2.4, 0.0, -1.5)
	var foe: CombatActor = await _foe(at)
	var exact: ExactBody = ExactBody.of(foe)
	await _view(1.3, foe.global_position + Vector3(0.0, 1.1, 0.0), 55.0)
	var trunk: PackedVector3Array = ExactCutProbe.line(foe.skeleton, DismemberRules.TORSO)
	var middle: Vector3 = trunk[0].lerp(trunk[1], 0.3)
	var eye: Vector3 = _p.camera.global_position
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.plane = Plane(Vector3(0.18, 1.0, 0.0).normalized(), middle)
	blow.along = Vector3.RIGHT
	blow.eye = eye
	blow.contact = middle
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Content.weapon(&"wpn_sword").tags)
	blow.may_sever = true
	blow.may_part = true
	var info: HitInfo = HitInfo.new()
	info.kind = Enums.MoveKind.HEAVY
	info.damage = 60.0
	info.tags = Content.weapon(&"wpn_sword").tags
	info.is_ire = true
	info.direction = middle - eye
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.TORSO
	result.killed = true
	result.damage_dealt = 60.0
	foe.set_physics_process(true)
	exact.on_hit(blow, info, result)
	foe.die(info)
	exact.flush()
	await _settle(90)
	var upper: ActorRagdoll = exact.last_piece.get_meta(&"ragdoll") if exact.last_piece != null else null
	if upper == null:
		print("[CAPTURE] FAIL the body was not parted")
		return
	var top: Vector3 = upper.bones[0].global_position
	var low: Vector3 = foe.ragdoll.bones[0].global_position
	var centre: Vector3 = (top + low) * 0.5
	_p.global_position = Vector3(centre.x, _spawn.y, centre.z + 1.2)
	_side(centre, Vector3(0.6, 1.5, 1.1), 50.0)
	await _both("5_parted")
	for pair: Array in [["6_opening_upper", top, low], ["7_opening_lower", low, top]]:
		var here: Vector3 = pair[1]
		var other: Vector3 = pair[2]
		var toward: Vector3 = Vector3(other.x - here.x, 0.0, other.z - here.z).normalized()
		_side(here, toward * 0.7 + Vector3(0.0, 0.45, 0.0), 45.0)
		var label: String = pair[0]
		await _both(label)


func _settle(n: int) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _frames(n)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _pair(label: String, target: Vector3) -> void:
	apply_hour(12.0)
	await save_shot(label + "_noon")
	apply_hour(23.0)
	await _view(1.45, target, 62.0)
	await save_shot(label + "_night")


func _both(label: String) -> void:
	apply_hour(12.0)
	await save_shot(label + "_noon")
	apply_hour(23.0)
	await save_shot(label + "_night")
