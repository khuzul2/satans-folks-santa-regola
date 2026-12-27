extends AiTestBase
## Every film body of the village in the arena: it walks, runs and works with its feet and clips right, takes a cut, the exact cuts at
## every gore level and the executions of Ire, and falls.

const SLIDE_SHARE: float = 0.10
const PLANTED_M: float = 0.025
const HZ: float = 60.0
const CLIPS: Array[StringName] = [&"idle", &"act_talk", &"act_arms", &"act_harvest", &"act_plant", &"act_water", &"act_fix", &"act_pray",
		&"act_reach", &"act_pick", &"act_lantern", &"act_sit_down", &"act_sit", &"act_sit_talk", &"act_sit_up"]
const PARTS: Array[Enums.BodyPart] = [Enums.BodyPart.HEAD, Enums.BodyPart.ARM_L, Enums.BodyPart.LEG_R]

var _was_enabled: bool = false
var _was_gore: int = 0


func before_each() -> void:
	super.before_each()
	_was_enabled = ExactCuts.enabled
	_was_gore = Settings.gore_level


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	Settings.gore_level = _was_gore
	DismemberGuard.clear()
	super.after_each()


func _looks() -> Array[VillageLooks.Look]:
	var out: Array[VillageLooks.Look] = []
	var seen: Dictionary[StringName, bool] = {}
	for look: VillageLooks.Look in VillageLooks.load_default().all_looks():
		if not seen.has(look.body):
			seen[look.body] = true
			out.append(look)
	return out


func _make(look: VillageLooks.Look, id: StringName, where: Vector3) -> CombatActor:
	var watch: bool = look.body == VillageLooks.WATCH_BODY
	var a: CombatActor = look.scene().instantiate() as CombatActor
	var arch: ArchetypeDef = (Content.get_def(&"arch_watchman" if watch else &"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	var clips: Dictionary[StringName, StringName] = arch.clips.duplicate()
	clips.merge(VillageDirector.ACT_CLIPS)
	arch.clips = clips
	VillageDirector.fit_archetype(arch, look.body)
	a.archetype = arch
	a.actor_def = (Content.actor(&"en_watchman" if watch else &"en_villager") as ActorDef).duplicate() as ActorDef
	a.fixed_id = id
	a.variant = 0
	a.stride = VillageLooks.size_of(look.body).x
	VillageDirector.dress_body(a, look)
	arena.add_child(a)
	a.global_position = where
	return a


## Median speed of the planted ball of the foot, as a share of `speed`, while the body moves forward at it and the clip plays at `rate`.
func _slide(body: StringName, anim: Animation, speed: float, rate: float) -> float:
	var model: Node3D = (load("res://assets/forged/characters/%s/%s.glb" % [body, body]) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player_node: AnimationPlayer = AnimationPlayer.new()
	model.add_child(player_node)
	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation(&"clip", anim)
	player_node.add_animation_library(&"", lib)
	player_node.play(&"clip")
	player_node.pause()
	var frames: int = roundi(anim.length * HZ)
	var dt: float = anim.length / float(frames)
	var planted: PackedFloat32Array = PackedFloat32Array()
	var at: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var bones: Array[int] = [skeleton.find_bone("ball_l"), skeleton.find_bone("ball_r")]
	for k: int in range(frames):
		player_node.seek(dt * k, true)
		for side: int in range(2):
			at[side].append((skeleton.global_transform * skeleton.get_bone_global_pose(bones[side])).origin)
	for side: int in range(2):
		var low: float = INF
		for point: Vector3 in at[side]:
			low = minf(low, point.y)
		for k: int in range(frames):
			var here: Vector3 = at[side][k]
			var next: Vector3 = at[side][(k + 1) % frames]
			if here.y < low + PLANTED_M * VillageLooks.size_of(body).x and next.y < low + PLANTED_M * VillageLooks.size_of(body).x:
				var v: Vector3 = (next - here) / (dt / rate) + Vector3(0.0, 0.0, speed)
				planted.append(Vector2(v.x, v.z).length())
	root.remove_child(model)
	model.free()
	planted.sort()
	return planted[planted.size() / 2] / speed if not planted.is_empty() else INF


func test_planted_feet_stay_put_on_every_body() -> void:
	await make_world(5)
	for look: VillageLooks.Look in _looks():
		var watch: bool = look.body == VillageLooks.WATCH_BODY
		var arch: ArchetypeDef = Content.get_def(&"arch_watchman" if watch else &"arch_villager") as ArchetypeDef
		var lib: AnimationLibrary = load(arch.clip_library) as AnimationLibrary
		var k: float = VillageLooks.size_of(look.body).x
		var walk: float = _slide(look.body, lib.get_animation(arch.clips[&"walk"]), arch.walk_speed * k, 1.0)
		# the run keeps the archetype's speed: the same clip, quicker steps (CombatActor.play_locomotion)
		var run: float = _slide(look.body, lib.get_animation(arch.clips[&"run"]), arch.run_speed, 1.0 / k)
		print("[WARDROBE] %s leg %.3f walk %.2f m/s slides %.1f%%, run %.1f%%" % [look.body, k, arch.walk_speed * k, walk * 100.0, run * 100.0])
		assert_true(walk <= SLIDE_SHARE, "%s: walk %.1f%%" % [look.body, walk * 100.0])
		assert_true(run <= SLIDE_SHARE * 2.0, "%s: run %.1f%%" % [look.body, run * 100.0])
		assert_true(1.0 / k <= 1.3, "%s: the run clip's quickest rate reaches it" % look.body)


func test_every_body_plays_the_village_s_clips_takes_a_cut_and_falls() -> void:
	await make_world(5)
	ExactCuts.enabled = false
	var n: int = 0
	for look: VillageLooks.Look in _looks():
		var a: CombatActor = _make(look, StringName("amb_t%d" % n), Vector3(0.0, 0.05, -6.0))
		n += 1
		await frames(5)
		assert_not_null(a.skeleton, "%s: skeleton" % look.body)
		assert_true(a.zones.size() > 8, "%s: hit zones %d" % [look.body, a.zones.size()])
		a.set_physics_process(false)
		for clip: StringName in CLIPS:
			assert_true(a.animator._library.has_animation(a.clip_of(clip)), "%s: clip %s" % [look.body, clip])
			a.play(clip)
			await frames(3)
		a.set_physics_process(true)
		var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
		assert_true(cutter.is_bound() and cutter.segment_map().is_segmented(), "%s: segments" % look.body)
		assert_true(cutter.execute(DismemberRules.EXECUTE_DECAPITATE), "%s: beheaded" % look.body)
		assert_true(cutter.execute(DismemberRules.EXECUTE_LIMBS), "%s: limbs" % look.body)
		a.die(null)
		await frames(90)
		assert_true(a.is_dead(), "%s: dead" % look.body)
		a.queue_free()
		DismemberGuard.clear()
		await frames(3)


func test_exact_cuts_at_every_gore_level_on_every_body() -> void:
	await make_world(5)
	ExactCuts.enabled = true
	var was_wait: int = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000
	var n: int = 0
	for look: VillageLooks.Look in _looks():
		for gore: int in range(3):
			Settings.gore_level = gore
			var a: CombatActor = _make(look, StringName("amb_g%d" % n), Vector3(0.0, 0.05, -6.0))
			n += 1
			await frames(3)
			a.set_physics_process(false)
			var exact: ExactBody = ExactBody.of(a)
			assert_not_null(exact, "%s: cut exactly" % look.body)
			if exact == null:
				a.queue_free()
				continue
			var info: HitInfo = hit_info(42.0, 30.0, PARTS[gore], Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true)
			var segments: Array[int] = [1, 3, 11]
			var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, segments[gore])
			var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.5)
			var axis: Vector3 = (a.skeleton.global_transform.basis * (line[1] - line[0])).normalized()
			var blow_made: BladePlane.Blow = BladePlane.Blow.new()
			blow_made.wound = ExactCuts.tuning().class_for(&"wpn_sword", Content.weapon(&"wpn_sword").tags)
			blow_made.may_sever = true
			blow_made.may_part = true
			blow_made.plane = Plane((axis + Vector3(0.0, 0.25, 0.2)).normalized(), at)
			blow_made.eye = at + a.forward() * 1.2 + Vector3(0.0, 0.3, 0.0)
			blow_made.along = axis.cross((at - blow_made.eye).normalized()).normalized()
			blow_made.contact = at
			blow_made.drawn = [PackedVector3Array([at - blow_made.along * 0.3, at + blow_made.along * 0.3])]
			var result: HitResult = HitResult.new()
			result.outcome = Enums.HitOutcome.HIT
			result.part = PARTS[gore]
			result.killed = true
			result.wants_sever = true
			result.damage_dealt = 40.0
			exact.on_hit(blow_made, info, result)
			assert_true(exact.booked_cut, "%s gore %d: a cut at %s" % [look.body, gore, PARTS[gore]])
			exact.flush()
			a.set_physics_process(true)
			a.die(null)
			await frames(20)
			a.queue_free()
			DismemberGuard.clear()
			await frames(3)
	ExactCuts.tuning().wait_ticks_max = was_wait
