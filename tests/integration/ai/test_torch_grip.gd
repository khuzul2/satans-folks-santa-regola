extends AiTestBase
## P3-44: the torch carriers hold the torch in a closed left hand, in every clip they play: the shaft crosses the palm (it used to lie along the
## open fingers and over the wrist), the finger pads lie on it with the knuckles on its other side, it stands, and the light is in the flame.

const BODIES: Array[StringName] = [&"en_brigand", &"en_brigand", &"en_brigand", &"en_zealot"]
const VARIANTS: Array[int] = [0, 1, 2, 0]
const LOGICAL: Array[StringName] = [&"idle", &"walk", &"run", &"block", &"stagger"]
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const PAD_REACH_M: float = 0.022      # a finger's bone is this far from the surface it presses on, at most
const HEAD_CLEAR_M: float = 0.3

var _probes: Dictionary[String, BoneAttachment3D] = {}


func _body(id: StringName, variant: int) -> CombatActor:
	var a: CombatActor = (load("res://scenes/actors/%s.tscn" % id) as PackedScene).instantiate() as CombatActor
	a.variant = variant
	arena.add_child(a)
	a.global_position = Vector3(0.0, 0.05, -8.0)
	a.staged = true
	a.set_physics_process(false)
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_probes.clear()
	var names: Array[String] = ["hand_l", "thumb_04_leaf_l", "thumb_03_l", "Head"]
	for f: String in FINGERS:
		names.append_array(["%s_02_l" % f, "%s_03_l" % f, "%s_04_leaf_l" % f])
	for n: String in names:
		var p: BoneAttachment3D = BoneAttachment3D.new()
		p.bone_name = n
		a.skeleton.add_child(p)
		_probes[n] = p
	return a


func _show(a: CombatActor, clip: StringName, frac: float) -> void:
	a.animator.play(clip, 1.0, true)
	a.animator.tick(5.0)
	a.animator.tree.advance(0.0)
	a.animator.tree.advance(a.animator.length_of(clip) * frac)
	a.torch_grip.settle()                    # settled: the arm's own following is not what is measured
	for i: int in range(3):
		await tree.process_frame


func _at(bone: String) -> Vector3:
	return _probes[bone].global_position


## The shaft as it is drawn: [a point low on its axis, a point under the head, (its radius, 0, 0)], in the world.
func _shaft(a: CombatActor) -> Array[Vector3]:
	var mount: Node3D = a.skeleton.get_node("TorchMount") as Node3D
	var mi: MeshInstance3D = mount.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var ends: Array[Vector3] = []
	var radius: float = 0.0
	for span: Vector2 in [Vector2(-0.2, -0.05), Vector2(0.15, 0.235)]:
		var box: AABB = AABB()
		var first: bool = true
		for v: Vector3 in mi.mesh.get_faces():
			if v.y > span.x and v.y < span.y:
				box = AABB(v, Vector3.ZERO) if first else box.expand(v)
				first = false
		ends.append(mi.global_transform * box.get_center())
		radius = maxf(radius, box.size.x * 0.5 * mi.global_transform.basis.get_scale().x)
	ends.append(Vector3(radius, 0.0, 0.0))
	return ends


func _off(p: Vector3, low: Vector3, axis: Vector3) -> Vector3:
	var rel: Vector3 = p - low
	return rel - axis * rel.dot(axis)


func test_the_fist_is_closed_on_the_shaft_in_every_clip() -> void:
	await make_world(44)
	for k: int in range(BODIES.size()):
		var id: StringName = BODIES[k]
		var a: CombatActor = _body(id, VARIANTS[k])
		var clips: Array[StringName] = []
		for l: StringName in LOGICAL:
			clips.append(a.clip_of(l))
		for atk: AttackDef in a.archetype.attacks:
			clips.append(atk.clip)
		for clip: StringName in clips:
			for frac: float in [0.1, 0.5, 0.8]:
				await _show(a, clip, frac)
				var tag: String = "%s:%d %s@%.1f " % [id, VARIANTS[k], clip, frac]
				var line: Array[Vector3] = _shaft(a)
				var low: Vector3 = line[0]
				var top: Vector3 = line[1]
				var r: float = line[2].x
				var axis: Vector3 = (top - low).normalized()
				assert_true(_off(_at("hand_l"), low, axis).length() > 0.07, tag + "the shaft keeps off the wrist")
				for f: String in FINGERS:
					var pad: Vector3 = _off(_at(f + "_04_leaf_l").lerp(_at(f + "_03_l"), 0.5), low, axis)
					var knuckle: Vector3 = _off(_at(f + "_02_l"), low, axis)
					assert_true(pad.length() < r + PAD_REACH_M and pad.length() > r * 0.7, tag + "%s pad %.3f from the axis (r %.3f)" % [f, pad.length(), r])
					assert_true(knuckle.length() < r + PAD_REACH_M, tag + "%s knuckle %.3f" % [f, knuckle.length()])
					assert_true(rad_to_deg(pad.angle_to(knuckle)) > 75.0, tag + "%s goes round the shaft (%.0f deg)" % [f, rad_to_deg(pad.angle_to(knuckle))])
				var thumb: Vector3 = _off(_at("thumb_04_leaf_l").lerp(_at("thumb_03_l"), 0.5), low, axis)
				assert_true(thumb.length() < r + PAD_REACH_M + 0.006, tag + "thumb %.3f" % thumb.length())
				assert_true(a.torch_light.global_position.distance_to(_at("Head")) > HEAD_CLEAR_M, tag + "the flame is off the face, %.2f m" % a.torch_light.global_position.distance_to(_at("Head")))
				var tilt: float = rad_to_deg(axis.angle_to(Vector3.UP))
				if clip == a.clip_of(&"idle"):
					assert_true(tilt < 25.0, tag + "upright, %.0f deg" % tilt)
				assert_true(axis.y > 0.5, tag + "the flame is up, %.0f deg" % tilt)
		a.queue_free()
		await tree.process_frame


func test_the_light_sits_in_the_flame() -> void:
	await make_world(45)
	for k: int in range(BODIES.size()):
		var a: CombatActor = _body(BODIES[k], VARIANTS[k])
		await _show(a, a.clip_of(&"walk"), 0.4)
		var flame: Node3D = a.skeleton.get_node("TorchMount").find_children("*", "CPUParticles3D", true, false)[0] as Node3D
		# The owner wants fire that dances: the light wanders with its flame, never further than the torch's own travel.
		var travel: float = (FlameMotion.SHAPE[FlameMotion.Kind.TORCH] as PackedFloat32Array)[7]
		var gap: float = a.torch_light.global_position.distance_to(flame.global_position)
		assert_true(gap < 0.02 + travel, "%s: light and flame, %.3f m" % [BODIES[k], gap])
		a.queue_free()
		await tree.process_frame


func test_a_fallen_body_lets_the_arm_go_but_not_the_torch() -> void:
	await make_world(46)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -9.0))
	await frames(5)
	assert_true(a.torch_grip.holding)
	a.die(null)
	await frames(60)
	assert_false(a.torch_grip.holding, "the ragdoll has the arm")
	assert_true(a.torch_grip.moved.is_equal_approx(Transform3D.IDENTITY), "nothing raises a dead arm")
	assert_false(a.torch_grip.moves(a.skeleton.find_bone(&"upperarm_l")))
	assert_true(a.torch_grip.moves(a.skeleton.find_bone(&"index_03_l")))


func test_a_severed_torch_arm_comes_off_with_its_fist_closed() -> void:
	await make_world(47)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -9.0))
	await frames(20)
	var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
	assert_true(cutter.sever(DismemberRules.ARM_LO_L))
	var limb: SeveredLimb = null
	for n: Node in a.get_parent().get_children():
		if n is SeveredLimb:
			limb = n as SeveredLimb
	assert_not_null(limb)
	var rig: Skeleton3D = limb.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var i: int = rig.find_bone(&"middle_02_l")
	assert_true(rad_to_deg(rig.get_bone_rest(i).basis.get_rotation_quaternion().angle_to(rig.get_bone_pose_rotation(i))) > 50.0, "closed as it was seen")


## Played through as the brain would, clip after clip: the shaft never jumps (the arm's own correction follows at a limited rate).
func test_the_torch_never_jumps_between_clips() -> void:
	await make_world(48)
	for id: StringName in [&"en_brigand", &"en_zealot"]:
		var a: CombatActor = _body(id, 0)
		a.set_physics_process(true)
		a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		var mount: Node3D = a.skeleton.get_node("TorchMount") as Node3D
		var clips: Array[StringName] = [a.clip_of(&"idle"), a.clip_of(&"walk"), a.clip_of(&"run"), a.clip_of(&"block"), a.archetype.attacks[0].clip, a.clip_of(&"idle")]
		a.animator.play(clips[0], 1.0, true)
		for i: int in range(20):
			await tree.process_frame
		var last: Vector3 = mount.global_transform.basis.z.normalized()
		var worst: float = 0.0
		var where: StringName = &""
		for clip: StringName in clips:
			a.animator.play(clip, 1.0, true)
			for i: int in range(50):
				await tree.process_frame
				var now: Vector3 = mount.global_transform.basis.z.normalized()
				if rad_to_deg(last.angle_to(now)) > worst:
					worst = rad_to_deg(last.angle_to(now))
					where = clip
				last = now
		assert_true(worst < 14.0, "%s: %.1f degrees in a frame, in %s" % [id, worst, where])
		a.queue_free()
		await tree.process_frame


func test_the_grip_costs_little() -> void:
	await make_world(49)
	var a: CombatActor = _body(&"en_brigand", 0)
	await _show(a, a.clip_of(&"walk"), 0.3)
	var t0: int = Time.get_ticks_usec()
	for i: int in range(500):
		a.torch_grip.apply(1.0 / 60.0)
	var each: float = float(Time.get_ticks_usec() - t0) / 500.0
	print("[GRIP] %.1f us per update" % each)
	assert_true(each < 400.0, "%.0f us per carrier and frame" % each)
