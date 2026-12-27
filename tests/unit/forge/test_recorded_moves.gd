extends TestCase
## The recorded walks and runs (tools/forge/mocap, architecture.md 6.5) on every body that plays them: the archetype's
## walk and run are those clips, baked for its speeds; the planted foot stays put when the body moves at walk_speed
## with the clip at rate 1; the loops have no seam. Sidesteps and backward walks, where a body has them, keep the foot
## planted when the body moves their way at the recipe's own speed.

const RECIPES: String = "res://content_src/characters/mocap/recorded_moves.json"
const BODY_DIR: String = "res://assets/forged/characters/"
const HZ: float = 60.0
const PLANTED_M: float = 0.025          ## a ball of the foot this close to its lowest height is on the ground
const SLIDE_SHARE: float = 0.10         ## horizontal speed of the planted foot, as a share of walk_speed
const SEAM_DEG: float = 0.5
const SWING_SHARE: float = 0.22         ## most a walking pelvis may run ahead of or behind walk_speed, as a share of it
## Optional moves and the way the body travels in each, in model space: it faces +Z, so Godot's RIGHT (+X) is its own left.
## FORWARD is -Z, its back.
const SIDE_MOVES: Dictionary[String, Vector3] = {"strafe_l": Vector3.RIGHT, "strafe_r": Vector3.LEFT, "walk_back": Vector3.FORWARD}

var _holder: Node3D


func before_each() -> void:
	_holder = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_holder)


func after_each() -> void:
	_holder.queue_free()


func _recipes() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECIPES))
	return data["bodies"]


func _archetype(spec: Dictionary) -> ArchetypeDef:
	return load("res://content/actors/%s.tres" % str(spec["archetype"])) as ArchetypeDef


## walk, run and whichever sidesteps and backward walk the recipe has.
func _kinds(spec: Dictionary) -> Array[String]:
	var out: Array[String] = ["walk", "run"]
	for kind: String in SIDE_MOVES:
		if spec.has(kind):
			out.append(kind)
	return out


## The bodies an actor of this archetype can wear; the one the recipe was made on comes first.
func _bodies(spec: Dictionary, arch: ArchetypeDef) -> Array[String]:
	var own: String = BODY_DIR + "%s/%s.glb" % [str(spec["body"]), str(spec["body"])]
	var out: Array[String] = [own]
	var worn: Array[String] = []
	for path: String in arch.model_candidates:
		if ResourceLoader.exists(path):
			worn.append(path)
	if worn.is_empty():
		for scene: PackedScene in arch.models:
			worn.append(scene.resource_path)
	for path: String in worn:
		if path != own:
			out.append(path)
	return out


func test_archetypes_use_the_recorded_clips() -> void:
	var recipes: Dictionary = _recipes()
	assert_eq(recipes.size(), 14, "human-shaped bodies with recorded moves")
	for id: String in recipes:
		var spec: Dictionary = recipes[id]
		var arch: ArchetypeDef = _archetype(spec)
		var lib: AnimationLibrary = load(arch.clip_library) as AnimationLibrary
		assert_not_null(lib, id + ": clip library " + arch.clip_library)
		for kind: String in ["walk", "run"]:
			var move: Dictionary = spec[kind]
			var clip: StringName = StringName(str(move["clip"]))
			var speed: float = move["speed"]
			if spec.has("waits"):
				assert_true(arch.clips[StringName(kind)] != clip, "%s waits, so its %s stays keyframed" % [id, kind])
			else:
				assert_eq(arch.clips[StringName(kind)], clip, "%s: the archetype's %s" % [id, kind])
			assert_almost(speed, arch.walk_speed if kind == "walk" else arch.run_speed, 0.001, "%s: %s clip baked for another speed; run the converter again" % [id, kind])
			assert_true(lib.has_animation(clip), "%s: %s in %s" % [id, clip, arch.clip_library])
			if not lib.has_animation(clip):
				continue
			var anim: Animation = lib.get_animation(clip)
			assert_eq(anim.loop_mode, Animation.LOOP_LINEAR, "%s loops" % clip)
			assert_true(anim.has_marker(&"footstep_l") and anim.has_marker(&"footstep_r"), "%s has footstep markers" % clip)
		for kind: String in SIDE_MOVES:
			if not spec.has(kind):
				continue
			var move: Dictionary = spec[kind]
			var clip: StringName = StringName(str(move["clip"]))
			if arch.clips.has(StringName(kind)):
				assert_eq(arch.clips[StringName(kind)], clip, "%s: the archetype's %s" % [id, kind])
			assert_true(lib.has_animation(clip), "%s: %s in %s" % [id, clip, arch.clip_library])
			if not lib.has_animation(clip):
				continue
			var anim: Animation = lib.get_animation(clip)
			assert_eq(anim.loop_mode, Animation.LOOP_LINEAR, "%s loops" % clip)
			assert_true(anim.has_marker(&"footstep_l") and anim.has_marker(&"footstep_r"), "%s has footstep markers" % clip)


func test_no_loop_seam() -> void:
	var recipes: Dictionary = _recipes()
	for id: String in recipes:
		var spec: Dictionary = recipes[id]
		var lib: AnimationLibrary = load(_archetype(spec).clip_library) as AnimationLibrary
		for kind: String in _kinds(spec):
			var move: Dictionary = spec[kind]
			var clip: StringName = StringName(str(move["clip"]))
			var anim: Animation = lib.get_animation(clip)
			var worst_seam: float = 0.0
			var worst_extra: float = 0.0
			var where: String = ""
			for t: int in range(anim.get_track_count()):
				var keys: int = anim.track_get_key_count(t)
				if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D or keys < 3:
					continue
				var first: Quaternion = anim.track_get_key_value(t, 0)
				var last: Quaternion = anim.track_get_key_value(t, keys - 1)
				worst_seam = maxf(worst_seam, rad_to_deg(first.angle_to(last)))
				assert_almost(anim.track_get_key_time(t, keys - 1), anim.length, 0.001, "%s: the last key is the end" % clip)
				# how much the step changes from one key to the next: over the seam against the rest of the loop (a fast toe
				# may be the fastest step of all; a seam is a change of speed that happens nowhere else)
				var steps: PackedFloat32Array = PackedFloat32Array()
				for k: int in range(keys - 1):
					var a: Quaternion = anim.track_get_key_value(t, k)
					var b: Quaternion = anim.track_get_key_value(t, k + 1)
					steps.append(rad_to_deg(a.angle_to(b)))
				var inner: float = 0.0
				for k: int in range(steps.size() - 1):
					inner = maxf(inner, absf(steps[k + 1] - steps[k]))
				var over: float = absf(steps[0] - steps[steps.size() - 1])
				if over - inner > worst_extra:
					worst_extra = over - inner
					where = String(anim.track_get_path(t).get_concatenated_subnames())
			assert_true(worst_seam < SEAM_DEG, "%s: last key %.2f deg from the first" % [clip, worst_seam])
			assert_true(worst_extra < 2.0, "%s: the step changes %.1f deg more over the seam than anywhere else (%s)" % [clip, worst_extra, where])
			var p: int = anim.find_track(NodePath("Armature/Skeleton3D:pelvis"), Animation.TYPE_POSITION_3D)
			var p0: Vector3 = anim.track_get_key_value(p, 0)
			var p1: Vector3 = anim.track_get_key_value(p, anim.track_get_key_count(p) - 1)
			assert_true(p0.distance_to(p1) < 0.001, "%s: pelvis seam %.4f m" % [clip, p0.distance_to(p1)])


## World speed (m/s) of the planted foot while the body moves at velocity `travel` (model space), two ways:
## x = the median over every step a ball of a foot spends on the ground (the swing that skims past is the outlier),
## y = the mean over the loop of the quieter foot (a walk always has one foot down).
func _slide(path: String, anim: Animation, travel: Vector3) -> Vector2:
	var root: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	_holder.add_child(root)
	var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player: AnimationPlayer = AnimationPlayer.new()
	root.add_child(player)
	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation(&"clip", anim)
	player.add_animation_library(&"", lib)
	player.play(&"clip")
	player.pause()
	var frames: int = roundi(anim.length * HZ)
	var dt: float = anim.length / float(frames)
	var at: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var bones: Array[int] = [skeleton.find_bone("ball_l"), skeleton.find_bone("ball_r")]
	for k: int in range(frames):
		player.seek(dt * k, true)
		for side: int in range(2):
			at[side].append((skeleton.global_transform * skeleton.get_bone_global_pose(bones[side])).origin)
	var planted: PackedFloat32Array = PackedFloat32Array()
	var quieter: PackedFloat32Array = PackedFloat32Array()
	quieter.resize(frames)
	quieter.fill(INF)
	for side: int in range(2):
		var low: float = INF
		for point: Vector3 in at[side]:
			low = minf(low, point.y)
		for k: int in range(frames):
			var here: Vector3 = at[side][k]
			var next: Vector3 = at[side][(k + 1) % frames]
			var v: Vector3 = (next - here) / dt + travel
			var flat: float = Vector2(v.x, v.z).length()
			quieter[k] = minf(quieter[k], flat)
			if here.y < low + PLANTED_M and next.y < low + PLANTED_M:
				planted.append(flat)
	root.free()
	planted.sort()
	var sum: float = 0.0
	for value: float in quieter:
		sum += value
	return Vector2(planted[planted.size() / 2] if not planted.is_empty() else INF, sum / float(frames))


## Lowest and highest forward speed of the pelvis as shares of `speed`, the body moving forward at `speed`.
func _pelvis_speed(path: String, anim: Animation, speed: float) -> Vector2:
	var root: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	_holder.add_child(root)
	var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player: AnimationPlayer = AnimationPlayer.new()
	root.add_child(player)
	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation(&"clip", anim)
	player.add_animation_library(&"", lib)
	player.play(&"clip")
	player.pause()
	var frames: int = roundi(anim.length * HZ)
	var dt: float = anim.length / float(frames)
	var pelvis: int = skeleton.find_bone("pelvis")
	var at: PackedFloat32Array = PackedFloat32Array()
	for k: int in range(frames):
		player.seek(dt * k, true)
		at.append((skeleton.global_transform * skeleton.get_bone_global_pose(pelvis)).origin.z)
	var out: Vector2 = Vector2(INF, -INF)
	for k: int in range(frames):
		var share: float = 1.0 + (at[(k + 1) % frames] - at[k]) / dt / speed
		out = Vector2(minf(out.x, share), maxf(out.y, share))
	root.free()
	return out


func test_a_walking_pelvis_keeps_an_even_pace() -> void:
	var recipes: Dictionary = _recipes()
	for id: String in recipes:
		var spec: Dictionary = recipes[id]
		var arch: ArchetypeDef = _archetype(spec)
		var lib: AnimationLibrary = load(arch.clip_library) as AnimationLibrary
		var move: Dictionary = spec["walk"]
		var walk: Animation = lib.get_animation(StringName(str(move["clip"])))      # the baked clip, in use or waiting
		for path: String in _bodies(spec, arch):
			var speed: float = arch.walk_speed * CombatActor.legs_of(path, arch.model_candidates)      # at playback rate 1 (CombatActor.legs)
			var range_of: Vector2 = _pelvis_speed(path, walk, speed)
			print("[SWING] %s %s %.2f..%.2f m/s at %.2f" % [id, path.get_file(), range_of.x * speed, range_of.y * speed, speed])
			assert_true(range_of.x > 1.0 - SWING_SHARE and range_of.y < 1.0 + SWING_SHARE,
					"%s on %s: the pelvis walks at %.0f%%..%.0f%% of walk_speed" % [id, path.get_file(), range_of.x * 100.0, range_of.y * 100.0])


func test_planted_feet_stay_put_at_walk_speed() -> void:
	var recipes: Dictionary = _recipes()
	for id: String in recipes:
		var spec: Dictionary = recipes[id]
		var arch: ArchetypeDef = _archetype(spec)
		var lib: AnimationLibrary = load(arch.clip_library) as AnimationLibrary
		var move: Dictionary = spec["walk"]
		var walk: Animation = lib.get_animation(StringName(str(move["clip"])))      # the baked clip, in use or waiting
		for path: String in _bodies(spec, arch):
			var speed: float = arch.walk_speed * CombatActor.legs_of(path, arch.model_candidates)
			var share: Vector2 = _slide(path, walk, Vector3(0.0, 0.0, speed)) / speed
			print("[SLIDE] %s %s planted %.1f%% quieter foot %.1f%%" % [id, path.get_file(), share.x * 100.0, share.y * 100.0])
			assert_true(share.x < SLIDE_SHARE and share.y < SLIDE_SHARE,
					"%s on %s: the planted foot slides at %.1f%% / %.1f%% of walk_speed" % [id, path.get_file(), share.x * 100.0, share.y * 100.0])


func test_planted_feet_stay_put_on_sidesteps_and_backwards() -> void:
	var recipes: Dictionary = _recipes()
	var measured: int = 0
	for id: String in recipes:
		var spec: Dictionary = recipes[id]
		var arch: ArchetypeDef = _archetype(spec)
		var lib: AnimationLibrary = load(arch.clip_library) as AnimationLibrary
		for kind: String in SIDE_MOVES:
			if not spec.has(kind):
				continue
			var move: Dictionary = spec[kind]
			var clip: StringName = StringName(str(move["clip"]))
			var speed: float = move["speed"]
			assert_true(lib.has_animation(clip), "%s: %s in %s" % [id, clip, arch.clip_library])
			if not lib.has_animation(clip):
				continue
			for path: String in _bodies(spec, arch):
				var own: float = speed * CombatActor.legs_of(path, arch.model_candidates)
				var share: Vector2 = _slide(path, lib.get_animation(clip), SIDE_MOVES[kind] * own) / own
				measured += 1
				print("[SLIDE] %s %s %s planted %.1f%% quieter foot %.1f%%" % [id, kind, path.get_file(), share.x * 100.0, share.y * 100.0])
				assert_true(share.x < SLIDE_SHARE and share.y < SLIDE_SHARE,
						"%s %s on %s: the planted foot slides at %.1f%% / %.1f%% of its speed" % [id, kind, path.get_file(), share.x * 100.0, share.y * 100.0])
	assert_true(measured >= SIDE_MOVES.size(), "sidesteps and backward walks measured: %d" % measured)
