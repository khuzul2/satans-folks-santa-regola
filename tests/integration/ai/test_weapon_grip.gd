extends AiTestBase
## P3-50: the club carriers hold the club in a closed right hand, in every clip: the handle crosses the palm at a slant (it used to lie along the
## open hand and through the forearm), finger pads and thumb lie on it. Only the hand is posed: the arm is the clip's, the wrist turns a little.

const BODIES: Array[StringName] = [&"en_brigand", &"en_brigand", &"en_brigand", &"en_zealot"]
const VARIANTS: Array[int] = [0, 1, 2, 0]
const LOGICAL: Array[StringName] = [&"idle", &"walk", &"run", &"block", &"stagger"]
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const PAD_REACH_M: float = 0.018         # a finger's bone is this far from the surface it presses on, at most
const WRIST_MAX_DEG: float = 25.0

var _probes: Dictionary[String, BoneAttachment3D] = {}


func _body(id: StringName, variant: int) -> CombatActor:
	var a: CombatActor = (load("res://scenes/actors/%s.tscn" % id) as PackedScene).instantiate() as CombatActor
	a.variant = variant
	arena.add_child(a)
	a.global_position = Vector3(0.0, 0.05, -8.0)
	a.staged = true
	a.set_physics_process(false)
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_probe(a)
	return a


func _probe(a: CombatActor) -> void:
	_probes.clear()
	var names: Array[String] = ["hand_r", "lowerarm_r", "thumb_04_leaf_r", "thumb_03_r"]
	for f: String in FINGERS:
		names.append_array(["%s_01_r" % f, "%s_02_r" % f, "%s_03_r" % f, "%s_04_leaf_r" % f])
	for n: String in names:
		var p: BoneAttachment3D = BoneAttachment3D.new()
		p.bone_name = n
		a.skeleton.add_child(p)
		_probes[n] = p


func _show(a: CombatActor, clip: StringName, frac: float) -> void:
	a.animator.play(clip, 1.0, true)
	a.animator.tick(5.0)
	a.animator.tree.advance(0.0)
	a.animator.tree.advance(a.animator.length_of(clip) * frac)
	for i: int in range(3):
		await tree.process_frame


func _at(bone: String) -> Vector3:
	return _probes[bone].global_position


## The handle as it is drawn: [a point low on its axis, a point high on it, (its radius, 0, 0)], in the world.
func _handle(a: CombatActor) -> Array[Vector3]:
	var mi: MeshInstance3D = a.weapon_node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var ends: Array[Vector3] = []
	var radius: float = 0.0
	for span: Vector2 in [Vector2(-0.155, -0.12), Vector2(-0.03, 0.02)]:
		var box: AABB = AABB()
		var first: bool = true
		for v: Vector3 in mi.mesh.get_faces():
			if v.y > span.x and v.y < span.y:
				box = AABB(v, Vector3.ZERO) if first else box.expand(v)
				first = false
		ends.append(mi.global_transform * box.get_center())
		radius = maxf(radius, box.size.x * 0.5)
	ends.append(Vector3(radius, 0.0, 0.0))
	return ends


func _off(p: Vector3, low: Vector3, axis: Vector3) -> Vector3:
	var rel: Vector3 = p - low
	return rel - axis * rel.dot(axis)


func _bent(sk: Skeleton3D, bone: StringName) -> float:
	var i: int = sk.find_bone(bone)
	return rad_to_deg(sk.get_bone_rest(i).basis.get_rotation_quaternion().angle_to(sk.get_bone_pose_rotation(i)))


func test_the_fist_is_closed_on_the_handle_in_every_clip() -> void:
	await make_world(50)
	for k: int in range(BODIES.size()):
		var id: StringName = BODIES[k]
		var a: CombatActor = _body(id, VARIANTS[k])
		var sk: Skeleton3D = a.skeleton
		var tip: Vector3 = WeaponTip.of(a.archetype)
		var clips: Array[StringName] = []
		for l: StringName in LOGICAL:
			clips.append(a.clip_of(l))
		for atk: AttackDef in a.archetype.attacks:
			clips.append(atk.clip)
		for clip: StringName in clips:
			for frac: float in [0.1, 0.5, 0.8]:
				await _show(a, clip, frac)
				var tag: String = "%s:%d %s@%.1f " % [id, VARIANTS[k], clip, frac]
				var line: Array[Vector3] = _handle(a)
				var low: Vector3 = line[0]
				var r: float = line[2].x
				var axis: Vector3 = (line[1] - low).normalized()
				assert_true(_off(_at("hand_r"), low, axis).length() > r + 0.04, tag + "the handle keeps off the wrist")
				for f: String in FINGERS:
					var pad: Vector3 = _off(_at(f + "_04_leaf_r").lerp(_at(f + "_03_r"), 0.5), low, axis)
					var knuckle: Vector3 = _off(_at(f + "_02_r"), low, axis)
					assert_true(pad.length() < r + PAD_REACH_M and pad.length() > r * 0.9, tag + "%s pad %.3f from the axis (r %.3f)" % [f, pad.length(), r])
					assert_true(knuckle.length() < r + 0.03, tag + "%s knuckle %.3f" % [f, knuckle.length()])
					var root: Vector3 = _off(_at(f + "_01_r"), low, axis)
					var round_deg: float = rad_to_deg(root.angle_to(knuckle) + knuckle.angle_to(pad))             # the little finger is short and its root is off the slanted handle
					assert_true(round_deg > (95.0 if f == "pinky" else 120.0), tag + "%s goes round the handle (%.0f deg)" % [f, round_deg])
				var thumb: Vector3 = _off(_at("thumb_04_leaf_r").lerp(_at("thumb_03_r"), 0.5), low, axis)
				assert_true(thumb.length() < r + PAD_REACH_M and thumb.length() > r * 0.9, tag + "thumb %.3f" % thumb.length())
				# outside the skeleton's update the bones have the clip's pose again: the arm that is drawn is that one
				var fore: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"lowerarm_r"))
				var hand: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"hand_r"))
				assert_true(_probes["lowerarm_r"].global_transform.is_equal_approx(fore), tag + "the forearm is the clip's")
				assert_true(_at("hand_r").distance_to(hand.origin) < 0.001, tag + "the wrist is where the clip has it")
				var turned: float = rad_to_deg(_probes["hand_r"].global_basis.orthonormalized().get_rotation_quaternion().angle_to(hand.basis.orthonormalized().get_rotation_quaternion()))
				assert_true(turned < WRIST_MAX_DEG, tag + "the wrist turns by %.0f deg" % turned)
				# ...and the point the telegraph rules measure is the club's drawn end
				var drawn: Vector3 = a.weapon_node.global_transform * (ActorGrip.weapon_place_in_clip(a.archetype).affine_inverse() * tip)
				assert_true((hand * tip).distance_to(drawn) < 0.005, tag + "WeaponTip and the drawn club, %.3f m" % (hand * tip).distance_to(drawn))
		a.queue_free()
		await tree.process_frame


func test_a_disarmed_hand_opens_without_a_snap() -> void:
	await make_world(51)
	for id: StringName in [&"en_brigand", &"en_zealot"]:
		var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -9.0))
		a.staged = true
		_probe(a)
		await frames(20)
		var held: Transform3D = a.weapon_node.global_transform
		a.disarm(Vector3.FORWARD)
		var fallen: DroppedWeapon = null
		for n: Node in a.get_parent().get_children():
			if n is DroppedWeapon and not n.is_queued_for_deletion():
				fallen = n as DroppedWeapon
		assert_not_null(fallen)
		assert_true(fallen.global_position.distance_to(held.origin) < 0.05, "%s: the club falls from where it was drawn" % id)
		var bone: StringName = &"middle_02_r"
		var i: int = a.skeleton.find_bone(bone)
		var last: Quaternion = _probes[bone].global_basis.orthonormalized().get_rotation_quaternion()
		var worst: float = 0.0
		for f: int in range(60):
			await tree.process_frame
			var now: Quaternion = _probes[bone].global_basis.orthonormalized().get_rotation_quaternion()
			worst = maxf(worst, rad_to_deg(last.angle_to(now)))
			last = now
		assert_true(worst < 35.0, "%s: %.0f degrees in a frame" % [id, worst])
		var clip: Transform3D = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(i)
		assert_true(rad_to_deg(last.angle_to(clip.basis.orthonormalized().get_rotation_quaternion())) < 1.0, "%s: the fingers are the clip's again" % id)
		assert_true(a.torch_light != null and a.torch_grip.holding, "%s: the other hand keeps the torch" % id)
		fallen.queue_free()
		a.queue_free()
		await tree.process_frame


func test_a_severed_weapon_arm_comes_off_with_its_fist_closed() -> void:
	await make_world(52)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -9.0))
	await frames(20)
	var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	assert_true(cutter.sever(DismemberRules.ARM_LO_R))
	var limb: SeveredLimb = null
	for n: Node in a.get_parent().get_children():
		if n is SeveredLimb:
			limb = n as SeveredLimb
	assert_not_null(limb)
	assert_true(_bent(limb.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D, &"middle_01_r") > 50.0, "closed as it was seen")
	assert_true(a.disarmed and a.weapon_node == null)


func test_a_corpse_keeps_what_it_held() -> void:
	await make_world(53)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -9.0))
	_probe(a)
	await frames(10)
	a.die(null)
	await frames(60)
	if a.weapon_node == null:
		return                                       # let go: nothing to hold
	var line: Array[Vector3] = _handle(a)
	var axis: Vector3 = (line[1] - line[0]).normalized()
	var pad: Vector3 = _off(_at("middle_04_leaf_r").lerp(_at("middle_03_r"), 0.5), line[0], axis)
	assert_true(pad.length() < line[2].x + PAD_REACH_M, "the dead fist is still on the handle, %.3f" % pad.length())


## Whoever copies the pose calls apply by hand; done twice with no animation in between, the wrist is not turned twice.
func test_the_wrist_is_turned_once() -> void:
	await make_world(54)
	var a: CombatActor = _body(&"en_brigand", 0)
	await _show(a, a.clip_of(&"idle"), 0.3)
	var i: int = a.skeleton.find_bone(&"hand_r")
	a.weapon_grip.apply(0.0)
	var once: Quaternion = a.skeleton.get_bone_pose_rotation(i)
	a.weapon_grip.apply(0.0)
	assert_true(once.is_equal_approx(a.skeleton.get_bone_pose_rotation(i)))


## Clip after clip as the brain plays them: the hand and the club never jump, and nothing but the hand is this node's business.
func test_only_the_hand_belongs_to_the_grip() -> void:
	await make_world(55)
	var a: CombatActor = _body(&"en_brigand", 0)
	assert_true(a.weapon_grip.moves(a.skeleton.find_bone(&"hand_r")))
	assert_false(a.weapon_grip.moves(a.skeleton.find_bone(&"lowerarm_r")))
	assert_false(a.weapon_grip.moves(a.skeleton.find_bone(&"hand_l")))
	var z: CombatActor = _body(&"en_zealot", 0)
	assert_false(z.weapon_grip.moves(z.skeleton.find_bone(&"hand_r")), "no turn of the wrist: nothing moved")
	var w: CombatActor = _body(&"en_watchman", 0)
	assert_null(w.weapon_grip, "no grip authored: as before")
	assert_not_null(w.weapon_node)
