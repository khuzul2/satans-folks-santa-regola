extends AiTestBase
## A blow moved to the head that was aimed at (P3-61) is counted while the drawn blade may still be at the arm or the
## shoulder: its exact wound lies on the head all the same, where the contact is, for every kind of weapon.

const SLOTS: Dictionary[String, int] = {"sword": 4, "club": 2, "handaxe": 3, "pitchfork": 1}
const AT_M: Dictionary[String, Array] = {"sword": [1.1, 1.5], "club": [1.1, 1.3], "handaxe": [1.1, 1.3], "pitchfork": [1.1, 1.5]}
const NEAR_M: float = 0.06            # of the aimed point, as seen from the eye
const BARE: int = 2                   # en_brigand's hooded body: under an iron helm or a felt hat a chop or a club leaves no wound
const ON_SKIN: Array[String] = ["club", "handaxe"]     # (the others land on any of its bodies)

var _was_enabled: bool = false
var _parts: Array[int] = []


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	ExactCuts.enabled = true


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	DismemberGuard.clear()
	super.after_each()


func _on_hit(info: HitInfo, _result: HitResult, _point: Vector3) -> void:
	_parts.append(info.part)


## Every point of the last wound is on the head, above the neck.
func _on_the_head(a: CombatActor, e: ExactBody, how: String) -> void:
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.HEAD)
	var up: Vector3 = (line[1] - line[0]).normalized()
	assert_true(e.last_wound != null and not e.last_posed.is_empty(), "%s: wounded" % how)
	for p: Vector3 in e.last_posed:
		var over: float = (p - line[0]).dot(up)
		var off: float = p.distance_to(Geometry3D.get_closest_point_to_segment(p, line[0], line[1]))
		assert_true(over > -0.03 and off < 0.22, "%s: on the head (%.2f m over the neck, %.2f m off it)" % [how, over, off])


func _blow_of(weapon: String, a: CombatActor, aimed: Vector3) -> BladePlane.Blow:
	var def: WeaponDef = Content.weapon(StringName("wpn_" + weapon))
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.wound = ExactCuts.tuning().class_for(def.id, def.tags)
	blow.eye = player.camera.global_position
	blow.aimed = aimed
	blow.contact = aimed
	blow.may_sever = false
	# the drawn blade is still out at the left upper arm, coming across toward the head
	var arm: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.ARM_UP_L)
	var at: Vector3 = a.skeleton.global_transform * arm[0].lerp(arm[1], 0.5)
	var way: Vector3 = (aimed - at).normalized()
	blow.along = way
	blow.sweep = way
	blow.flat = way.cross(at - blow.eye).normalized()
	blow.plane = Plane((at - blow.eye).cross(way).normalized(), aimed)
	blow.drawn = [PackedVector3Array([at - way * 0.5, at - way * 0.05]), PackedVector3Array([at - way * 0.45, at])]
	if blow.wound.tines:
		for x: float in [-0.08, 0.0, 0.08]:
			blow.tines.append(player.camera.global_basis.x * x)
	return blow


func test_the_wound_is_on_the_head_while_the_blade_is_at_the_arm() -> void:
	await make_world(3)
	for weapon: String in ["sword", "handaxe", "club", "knife", "pitchfork"]:
		var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -1.4))
		a.staged = true
		await frames(10)
		a.set_physics_process(false)
		a.health = 1000.0
		var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.HEAD)
		var centre: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.7)
		# high on the head and to its far side from the arm the blade comes from
		var aimed: Vector3 = centre + (player.camera.global_position - centre).normalized() * 0.09 - a.global_basis.x * 0.04
		var blow: BladePlane.Blow = _blow_of(weapon, a, aimed)
		var info: HitInfo = hit_info(20.0, 10.0, Enums.BodyPart.HEAD)
		var result: HitResult = HitResult.new()
		result.outcome = Enums.HitOutcome.HIT
		result.part = Enums.BodyPart.HEAD
		result.damage_dealt = 20.0
		var e: ExactBody = ExactBody.of(a)
		assert_true(e.on_hit(blow, info, result), "%s: taken" % weapon)
		e.flush()
		_on_the_head(a, e, weapon)
		if e.last_wound != null:
			var eye: Vector3 = blow.eye
			var mid: Vector3 = Vector3.ZERO
			for p: Vector3 in e.last_posed:
				mid += a.skeleton.global_transform * p / float(e.last_posed.size())
			# as seen: how far from the line of sight to the aimed point
			var seen: float = (mid - eye).cross((aimed - eye).normalized()).length()
			print("[AIM] %s: %.3f m from the point struck" % [weapon, seen])
			assert_true(seen < NEAR_M, "%s: %.2f m from the point struck" % [weapon, seen])
		a.queue_free()
		await frames(3)


func test_a_real_blow_aimed_at_the_head_wounds_the_head() -> void:
	var i: int = 0
	for weapon: String in AT_M:
		for dist: float in AT_M[weapon]:
			await make_world(81 + i)
			i += 1
			player.combat.equip_slot(SLOTS[weapon])
			await frames(30)
			player.hit_landed.connect(_on_hit)
			var a: CombatActor = EnemySpawner.spawn(arena, &"en_brigand", Vector3(0.0, 0.05, -dist), false, player.global_position,
					BARE if ON_SKIN.has(weapon) else -1)
			await frames(20)
			a.set_physics_process(false)
			a.health = 1000.0
			player.global_position = Vector3(0.0, 0.05, 0.0)
			player.velocity = Vector3.ZERO
			await frames(5)
			var head: Vector3 = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(a.skeleton.find_bone(&"Head")).origin
			var to: Vector3 = head - player.camera.global_position
			player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
			_parts = []
			var attack: Array[StringName] = [InputActions.ATTACK]
			var none: Array[StringName] = []
			player.stamina.value = player.tuning.stamina_max
			player.feed(PlayerCommand.make(Vector2.ZERO, attack, attack))
			await frames(1)
			for k: int in range(45):
				player.feed(PlayerCommand.make(Vector2.ZERO, attack, none))
				await frames(1)
			for k: int in range(90):
				player.feed(PlayerCommand.new())
				await frames(1)
			var how: String = "%s at %.1f m" % [weapon, dist]
			assert_false(_parts.is_empty(), "%s: landed" % how)
			if _parts.is_empty() or _parts[0] != Enums.BodyPart.HEAD:
				assert_true(false, "%s: counted on the head" % how)
				continue
			var e: ExactBody = a.get_node_or_null(ExactBody.NAME) as ExactBody
			assert_not_null(e, how)
			if e != null:
				e.flush()
				_on_the_head(a, e, how)
