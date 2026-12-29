extends TestCase
## The graves of the village, their dead and the clips of those who bury them (scenes/props/burial/, tools/forge/forge_graves.py,
## forge_wrapped_dead.py, burial_clips.py): the names and properties the game works with.

const BODIES: Array[String] = ["en_villager_film", "en_folk_lad", "en_folk_oldm", "en_folk_smith", "en_folk_carter", "en_folk_baker", "en_folk_hunter", "en_folk_f", "en_folk_maid", "en_folk_keeper"]
const PAIRS: Array[Array] = [["en_villager_film", "en_villager_film"], ["en_folk_smith", "en_folk_lad"], ["en_folk_oldm", "en_folk_hunter"], ["en_folk_f", "en_folk_keeper"]]
const DT: float = 1.0 / 60.0
const OFF_M: float = 0.03                                # a fist from the middle of the shaft, a hand from where it holds the linen
const SLIP_M: float = 0.006                              # of a foot that bears weight, from where it was put, on a body of any size
const FLAT_M: float = 0.0035                             # a foot no higher than this over how it stands is on the ground
const DEPTHS: Array[float] = [0.35, 0.5, 0.75]           # of the pit a man steps down into, metres
const JUMP_M: float = 0.035                              # of any point of the earth when the work goes on by one of STEPS
const STEPS: int = 2500
const DIR: String = "res://scenes/props/burial/"
const LIBRARY: String = "res://assets/forged/characters/clips/villager_clips.res"
const LOOPS: Array[StringName] = [&"Dig", &"Dig_R", &"Dig_In_Pit", &"Dig_In_Pit_R", &"Dig_Lean", &"Fill_In", &"Fill_In_R", &"Carry_Head", &"Carry_Feet"]
const ONCE: Array[StringName] = [&"Pit_Climb_Out", &"Pit_Step_Down", &"Pit_Step_Down_R", &"Lift_Head", &"Lift_Feet", &"Lower_Head", &"Lower_Feet", &"Swing_Head", &"Swing_Feet"]
const MARKERS: Dictionary[StringName, Array] = {&"Dig": [&"bite", &"throw"], &"Dig_In_Pit": [&"bite", &"throw"], &"Fill_In": [&"bite", &"throw"],
		&"Dig_R": [&"bite", &"throw"], &"Dig_In_Pit_R": [&"bite", &"throw"], &"Fill_In_R": [&"bite", &"throw"], &"Pit_Climb_Out": [&"out"],
		&"Pit_Step_Down": [&"foot_down", &"in"], &"Pit_Step_Down_R": [&"foot_down", &"in"],
		&"Lower_Head": [&"down"], &"Lower_Feet": [&"down"], &"Swing_Head": [&"release"], &"Swing_Feet": [&"release"]}


class Man:
	var id: String
	var root: Node3D
	var skeleton: Skeleton3D
	var animator: ActorAnimator
	var spade: SpadeHeld
	var look: Callable                                   # called where the pose is the one that is drawn

	func hand(side: int) -> Transform3D:
		var bone: int = skeleton.find_bone(&"hand_l" if side == 0 else &"hand_r")
		var now: Transform3D = skeleton.get_bone_global_pose(bone)
		return Transform3D(now.basis.orthonormalized() * skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse(), now.origin)

	## The middle of what the fist holds, in the skeleton's space.
	func fist(side: int) -> Vector3:
		return hand(side) * Vector3(BurialPair.FIST.x * (1.0 if side == 0 else -1.0), BurialPair.FIST.y, 0.0)

	func world(bone: StringName) -> Vector3:
		return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin

	func tall() -> float:
		return skeleton.global_transform.basis.get_scale().y

	## How high a bone is over the ground when he stands.
	func stands(bone: StringName) -> float:
		return skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin.y * tall()


var _tree: SceneTree
var _men: Array[Man] = []


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree


func after_each() -> void:
	for m: Man in _men:
		m.root.queue_free()
	_men.clear()
	await _tree.process_frame


func _man(id: String) -> Man:
	var m: Man = Man.new()
	m.id = id
	m.root = Node3D.new()
	var model: Node3D = (load("res://assets/forged/characters/%s/%s.glb" % [id, id]) as PackedScene).instantiate() as Node3D
	model.rotation.y = PI                                # as a CombatActor wears it: he looks along -Z
	m.root.add_child(model)
	_tree.root.add_child(m.root)
	m.skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	m.animator = ActorAnimator.new(m.root, model, null, LOOPS + ONCE, LIBRARY)
	m.skeleton.skeleton_updated.connect(func() -> void:
		if m.look.is_valid():
			m.look.call())
	_men.append(m)
	return m


func _ticks(seconds: float) -> void:
	for i: int in range(ceili(seconds / DT)):
		for m: Man in _men:
			m.animator.tick(DT)
		await _tree.process_frame


func _add(file: String) -> Node3D:
	var out: Node3D = (load(DIR + file) as PackedScene).instantiate() as Node3D
	_tree.root.add_child(out)
	return out


func test_the_clips_are_there() -> void:
	var library: AnimationLibrary = load(LIBRARY) as AnimationLibrary
	for clip: StringName in LOOPS + ONCE:
		assert_true(library.has_animation(clip), String(clip))
		var a: Animation = library.get_animation(clip)
		assert_eq(a.loop_mode, Animation.LOOP_LINEAR if LOOPS.has(clip) else Animation.LOOP_NONE, "%s loops" % clip)
		for marker: StringName in MARKERS.get(clip, []):
			assert_true(a.has_marker(marker) and a.get_marker_time(marker) < a.length, "%s: %s" % [clip, marker])
	for act: StringName in BurialPair.ACTS:
		var head: Animation = library.get_animation(BurialPair.clip_of(act, BurialPair.End.HEAD))
		var feet: Animation = library.get_animation(BurialPair.clip_of(act, BurialPair.End.FEET))
		assert_almost(head.length, feet.length, 0.0001, "%s: both take as long" % act)
		assert_eq(head.get_marker_names(), feet.get_marker_names(), "%s: the same markers" % act)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/forged/characters/clips/villager_burial.json"))
	var written: Dictionary = data["pairs"]
	for act: StringName in BurialPair.ACTS:
		var facts: Dictionary = written[String(act)]
		var apart: float = facts["distance"]
		assert_almost(BurialPair.distance(act), apart, 0.002, "%s: as far apart as its json says" % act)
	var walk: Dictionary = written["Carry"]
	var speed: float = walk["speed"]
	assert_almost(speed, BurialPair.CARRY_MPS, 0.001, "the walk's speed as its json says")


func test_the_grave_gives_what_the_game_needs() -> void:
	var pit: GravePit = _add("grave_pit.tscn") as GravePit
	assert_false(pit.visible, "untouched ground")
	assert_eq(pit.cut_rect(), Rect2())
	pit.depth = 1.0
	assert_true(pit.visible)
	assert_almost(pit.floor_y(), -1.5, 0.001)
	assert_true(pit.cut_rect().encloses(Rect2(-0.5, -1.1, 1.0, 2.2)), str(pit.cut_rect()))
	pit.dead = 1
	pit.fill = 1.0
	assert_eq(pit.cut_rect(), Rect2(), "the mound needs no hole")
	pit.queue_free()
	var common: CommonGrave = _add("common_grave.tscn") as CommonGrave
	assert_eq(common.cut_rect(), Rect2())
	common.depth = 1.0
	assert_true(common.cut_rect().encloses(Rect2(-2.25, -1.1, 4.5, 2.2)), str(common.cut_rect()))
	assert_almost(common.floor_y(), -1.6, 0.001)
	for n: int in [0, 3, 12, 40, 60] as Array[int]:
		common.dead = n
		assert_eq(common.dead, n)
	for i: int in range(CommonGrave.MOST):
		var lies: Transform3D = common.landing(i)
		var top: float = lies.origin.y
		for s: int in range(CommonGrave.LYING.slice_z.size()):
			top = maxf(top, (lies * Vector3(0.0, CommonGrave.LYING.slice_top[s], CommonGrave.LYING.slice_z[s])).y)
		assert_true(top <= -CommonGrave.TOP_M and top > -CommonGrave.DEEP_M, "dead %d: %.2f, never nearer to the rim" % [i, top])
	assert_true(common.floor_y() < -CommonGrave.TOP_M and common.floor_y() > -1.1, "a man stands on the layer: %.2f" % common.floor_y())
	common.earth = 1.0
	common.queue_free()
	await _tree.process_frame


func test_the_rest_is_there() -> void:
	var dead: WrappedDead = _add("wrapped_dead.tscn") as WrappedDead
	for v: int in range(3):
		dead.variant = v
	dead.sag = 1.0
	var bier: HandBier = _add("hand_bier.tscn") as HandBier
	for i: int in range(HandBier.ROOM):
		assert_true(bier.place_of(i).origin.y > 0.2)
	var spade: SpadeHeld = _add("spade_held.tscn") as SpadeHeld
	spade.rest = SpadeHeld.Rest.STUCK
	var pair: BurialPair = _add("burial_pair.tscn") as BurialPair
	for n: Node in [dead, bier, spade, pair] as Array[Node]:
		n.queue_free()
	await _tree.process_frame


## A part of the earth with some of its points: where they are for the depth and fill of the moment.
class Part:
	var node: MeshInstance3D
	var places: PackedVector3Array = PackedVector3Array()
	var shapes: Array[PackedVector3Array] = []

	func _init(of: MeshInstance3D, every: int) -> void:
		node = of
		for s: int in range(of.mesh.get_surface_count()):
			var all: PackedVector3Array = of.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var morphs: Array[Array] = of.mesh.surface_get_blend_shape_arrays(s)
			while shapes.size() < morphs.size():
				shapes.append(PackedVector3Array())
			for v: int in range(0, all.size(), every):
				places.append(all[v])
				for k: int in range(morphs.size()):
					var there: PackedVector3Array = morphs[k][Mesh.ARRAY_VERTEX]
					shapes[k].append(there[v])

	func now() -> PackedVector3Array:
		var out: PackedVector3Array = PackedVector3Array()
		var relative: bool = (node.mesh as ArrayMesh).blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
		for v: int in range(places.size()):
			var at: Vector3 = places[v]
			for k: int in range(shapes.size()):
				var w: float = node.get_blend_shape_value(k)
				at += (shapes[k][v] if relative else shapes[k][v] - places[v]) * w
			out.append(node.global_transform * at)
		return out


## The earth changes without a jump, however slowly they dig, and nothing that still stands over the ground comes or goes at once.
func _check_smooth(grave: BurialEarth, what: String, change: Callable) -> void:
	var parts: Array[Part] = []
	for node: MeshInstance3D in [grave.walls, grave.bed, grave.rim, grave.heap] as Array[MeshInstance3D]:
		parts.append(Part.new(node, 41))
	var was: Array[PackedVector3Array] = []
	var seen: Array[bool] = []
	var worst: Dictionary[String, Vector2] = {}
	for i: int in range(STEPS + 1):
		change.call(i / float(STEPS))
		for p: int in range(parts.size()):
			var now: PackedVector3Array = parts[p].now()
			var on: bool = grave.visible and parts[p].node.visible
			var most: float = 0.0
			if i > 0:
				if on and seen[p]:
					for v: int in range(now.size()):
						if now[v].y > -1.55 or was[p][v].y > -1.55:
							most = maxf(most, now[v].distance_to(was[p][v]))
				elif on != seen[p]:
					for at: Vector3 in now:
						most = maxf(most, at.y - 0.03)
				var name_of: String = parts[p].node.name
				if not worst.has(name_of) or most > worst[name_of].x:
					worst[name_of] = Vector2(most, i / float(STEPS))
				was[p] = now
				seen[p] = on
			else:
				was.append(now)
				seen.append(on)
	print("[BURIAL] %s: farthest a point goes in a 1/%d of it (at): %s" % [what, STEPS, worst])
	for name_of: String in worst:
		assert_true(worst[name_of].x < JUMP_M, "%s: %s jumps %.3f m at %.3f" % [what, name_of, worst[name_of].x, worst[name_of].y])


func test_the_earth_moves_without_a_jump() -> void:
	var pit: GravePit = _add("grave_pit.tscn") as GravePit
	_check_smooth(pit, "a grave dug", func(x: float) -> void: pit.depth = x)
	_check_smooth(pit, "a grave filled", func(x: float) -> void: pit.fill = x)
	pit.queue_free()
	var common: CommonGrave = _add("common_grave.tscn") as CommonGrave
	_check_smooth(common, "the common grave dug", func(x: float) -> void: common.depth = x)
	common.queue_free()
	await _tree.process_frame


func test_the_rim_covers_the_edge_of_the_cut_on_a_slope() -> void:
	var pit: GravePit = _add("grave_pit.tscn") as GravePit
	pit.depth = 1.0
	for lean: Vector2 in [Vector2.ZERO, Vector2(0.1, 0.03)] as Array[Vector2]:
		pit.fit_ground(func(at: Vector2) -> float: return lean.x * at.x + lean.y * at.y)
		var rim: PackedVector3Array = Part.new(pit.rim, 1).now()
		var cut: Rect2 = pit.cut_rect()
		for i: int in range(48):                         # round the edge: earth over the ground within a hand's breadth on both sides of it
			var u: float = i / 48.0 * 4.0
			var on: Vector2 = [Vector2(u, 0.0), Vector2(1.0, u - 1.0), Vector2(3.0 - u, 1.0), Vector2(0.0, 4.0 - u)][floori(u)]
			var at: Vector2 = cut.position + cut.size * on
			var inner: float = INF
			var outer: float = -INF
			var out: Vector2 = Vector2(signf(at.x) if absf(at.x) > 0.53 else 0.0, signf(at.y) if absf(at.y) > 1.13 else 0.0).normalized()
			var high: float = -INF
			for p: Vector3 in rim:
				var d: Vector2 = Vector2(p.x, p.z) - at
				if absf(d.dot(out.orthogonal())) < 0.06 and absf(d.dot(out)) < 0.35:
					inner = minf(inner, d.dot(out))
					outer = maxf(outer, d.dot(out))
					if absf(d.dot(out)) < 0.06:
						high = maxf(high, p.y - lean.x * p.x - lean.y * p.z)
			assert_true(inner < -0.01 and outer > 0.04, "the rim at %s: from %.2f to %.2f m of the edge" % [at, inner, outer])
			assert_true(high > 0.0, "it lies over the edge at %s (%.3f)" % [at, high])
	pit.queue_free()
	await _tree.process_frame


## Both fists on the shaft (or its cross grip), over every frame, on every body; his feet stay where he stands.
func test_the_hands_are_on_the_spade() -> void:
	for id: String in BODIES:
		var m: Man = _man(id)
		m.spade = (load(DIR + "spade_held.tscn") as PackedScene).instantiate() as SpadeHeld
		m.spade.animator = m.animator
		m.spade.skeleton = m.skeleton
		m.root.add_child(m.spade)
	for clip: StringName in [&"Dig", &"Dig_R", &"Dig_In_Pit", &"Dig_In_Pit_R", &"Dig_Lean", &"Fill_In", &"Fill_In_R", &"Pit_Climb_Out", &"Pit_Step_Down", &"Pit_Step_Down_R"] as Array[StringName]:
		var stands_on: StringName = &"foot_r" if String(clip).ends_with("_R") else &"foot_l"
		var worst: Dictionary[String, float] = {}
		var feet: Dictionary[String, float] = {}
		for m: Man in _men:
			m.look = Callable()
			m.animator.play(clip)
		await _ticks(0.5)
		for m: Man in _men:
			worst[m.id] = 0.0
			feet[m.id] = 0.0
			var stands: Vector3 = m.world(stands_on)
			m.look = func() -> void:
				var shaft: Transform3D = m.spade.shaft()
				for side: int in range(2):
					var at: Vector3 = shaft.affine_inverse() * m.fist(side)
					if clip == &"Dig_Lean" and side == 0:
						at.y = minf(at.y, 0.0)          # it lies on the other hand
					var off: float = Vector3(at.x, at.y - clampf(at.y, -0.85, 0.0), at.z).length()
					off = minf(off, Vector3(at.x - clampf(at.x, -0.09, 0.09), at.y, at.z).length())
					worst[m.id] = maxf(worst[m.id], off * m.skeleton.global_transform.basis.get_scale().y)
				feet[m.id] = maxf(feet[m.id], m.world(stands_on).distance_to(stands))
		await _ticks(length_of(clip) * (1.3 if LOOPS.has(clip) else 1.0) - 0.55)       # and into the second round
		print("[BURIAL] %s: a fist off the shaft at most %s; the foot he stands on moves %.4f" % [clip, worst, feet[BODIES[0]]])
		for m: Man in _men:
			assert_true(worst[m.id] < OFF_M, "%s on %s: a hand %.3f m off the shaft" % [clip, m.id, worst[m.id]])
			assert_true(ONCE.has(clip) or feet[m.id] < 0.006, "%s on %s: the foot he stands on goes %.3f m" % [clip, m.id, feet[m.id]])


## Pit_Step_Down begins as Dig stands and ends as Dig_In_Pit begins, body and spade, and leaves him where GravePit wants him for it.
func test_the_step_down_joins_the_digging() -> void:
	var library: AnimationLibrary = load(LIBRARY) as AnimationLibrary
	var pit: GravePit = _add("grave_pit.tscn") as GravePit
	for other: String in ["", "_R"] as Array[String]:
		var step: StringName = StringName("Pit_Step_Down" + other)
		var a: Animation = library.get_animation(step)
		for end: int in range(2):
			var clip: StringName = StringName(("Dig" if end == 0 else "Dig_In_Pit") + other)
			var b: Animation = library.get_animation(clip)
			var t: float = a.length * end
			var most: Vector2 = Vector2.ZERO                 # degrees of any bone, metres of the hips
			for i: int in range(a.get_track_count()):
				var j: int = b.find_track(a.track_get_path(i), a.track_get_type(i))
				assert_true(j >= 0, "%s has no %s" % [clip, a.track_get_path(i)])
				if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
					most.x = maxf(most.x, rad_to_deg(a.rotation_track_interpolate(i, t).angle_to(b.rotation_track_interpolate(j, 0.0))))
				elif a.track_get_type(i) == Animation.TYPE_POSITION_3D:
					most.y = maxf(most.y, a.position_track_interpolate(i, t).distance_to(b.position_track_interpolate(j, 0.0)))
			var spade: float = BurialTracks.all().pose(step, "spade", t).origin.distance_to(BurialTracks.all().pose(clip, "spade", 0.0).origin)
			print("[BURIAL] %s at %.1f s against %s: a bone %.2f degrees, the hips %.4f m, the spade %.4f m" % [step, t, clip, most.x, most.y, spade])
			assert_true(most.x < 0.5 and most.y < 0.003 and spade < 0.003, "%s at %.1f s is not %s: %s, spade %.3f" % [step, t, clip, most, spade])
		for share: float in [0.26, 0.363, 0.533] as Array[float]:
			pit.depth = share
			var there: Transform3D = pit.stand(step) * BurialTracks.moved(step, a.length, GravePit.metres(share))
			var wanted: Transform3D = pit.stand(StringName("Dig_In_Pit" + other))
			assert_true(there.origin.distance_to(wanted.origin) < 0.002 and there.basis.is_equal_approx(wanted.basis), "%s, %.2f m deep: he ends at %s, not %s" % [step, GravePit.metres(share), there.origin, wanted.origin])
	pit.queue_free()
	await _tree.process_frame


## Into pits of any depth, on every body: what stands does not slide, on the edge or on the floor, and nothing goes through either.
func test_he_steps_down_without_a_slide() -> void:
	var floors: Dictionary[StringName, Vector2] = {&"Pit_Step_Down": Vector2(1.0, 0.0), &"Pit_Step_Down_R": Vector2(-1.0, 0.0)}
	for id: String in BODIES:
		var m: Man = _man(id)
		m.spade = (load(DIR + "spade_held.tscn") as PackedScene).instantiate() as SpadeHeld
		m.spade.animator = m.animator
		m.spade.skeleton = m.skeleton
		m.root.add_child(m.spade)
	for clip: StringName in floors:
		var first: String = "l" if clip == &"Pit_Step_Down" else "r"        # the foot on the edge, and the one that goes down before it
		var then: String = "r" if first == "l" else "l"
		var marks: Animation = (load(LIBRARY) as AnimationLibrary).get_animation(clip)
		var lands: float = marks.get_marker_time(&"foot_down")
		var stands: float = marks.get_marker_time(&"in")
		# foot, from, till, whether it is on the pit's floor (else on the ground, or on the edge)
		var plants: Array[Array] = [[first, 0.52, 1.40, false], [then, 0.20, 0.60, false], [then, lands + 0.02, 2.60, true], [first, stands + 0.02, marks.length, true], [then, 3.08, marks.length, true]]
		for deep: float in DEPTHS:
			var worst: Array[float] = [0.0, 0.0, 0.0]     # a slide, a planted foot off the floor, a foot under the floor
			for m: Man in _men:
				m.look = Callable()
				m.root.transform = Transform3D.IDENTITY
				m.spade.pit_m = deep
				m.animator.play(&"Dig" if clip == &"Pit_Step_Down" else &"Dig_R", 1.0, true)
			await _ticks(0.5)
			for m: Man in _men:
				m.animator.play(clip, 1.0, true)
				var was: Array[Vector3] = []
				was.resize(plants.size())
				was.fill(Vector3.INF)
				m.look = func() -> void:                 # he is moved by the pose that is shown, as whoever plays it has to
					var t: float = BurialTracks.time_of(m.animator)
					m.root.transform = BurialTracks.moved(clip, t, deep)
					for i: int in range(plants.size()):
						var from: float = plants[i][1]
						var till: float = plants[i][2]
						if t < from or t > till:
							continue
						var foot: String = plants[i][0]
						var bone: StringName = StringName("ball_" + foot)
						var at: Vector3 = m.world(bone)
						if not was[i].is_finite():
							was[i] = at
						worst[0] = maxf(worst[0], at.distance_to(was[i]))
						if plants[i][3]:
							worst[1] = maxf(worst[1], absf(at.y + deep - m.stands(bone)))
					if t > lands:                        # both are over the pit or on their way into it
						for side: String in ["l", "r"] as Array[String]:
							var bone: StringName = StringName("ball_" + side)
							worst[2] = maxf(worst[2], m.stands(bone) - deep - m.world(bone).y)
			await _ticks(marks.length + 0.05)
			print("[BURIAL] %s, %.2f m deep: a standing foot goes %.4f m, is %.4f m off the floor; none is more than %.4f m under it" % [clip, deep, worst[0], worst[1], worst[2]])
			assert_true(worst[0] < 0.003, "%s, %.2f m deep: a standing foot goes %.4f m" % [clip, deep, worst[0]])
			assert_true(worst[1] < 0.003, "%s, %.2f m deep: a foot stands %.4f m off the floor" % [clip, deep, worst[1]])
			assert_true(worst[2] < 0.003, "%s, %.2f m deep: a foot goes %.4f m under the floor" % [clip, deep, worst[2]])


## What they throw comes down on the heap, or in the pit, from where GravePit wants them to stand.
func test_the_earth_falls_where_it_should() -> void:
	var pit: GravePit = _add("grave_pit.tscn") as GravePit
	pit.depth = 1.0
	for clip: StringName in LOOPS:
		if not BurialTracks.all().has(clip, "lands"):
			continue
		var at: Vector3 = pit.stand(clip) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * BurialTracks.all().spot(clip, "lands", 0.0)
		if String(clip).begins_with("Fill"):
			assert_true(pit.cut_rect().grow(-0.15).has_point(Vector2(at.x, at.z)) and at.y < 0.0, "%s: into the pit, %s" % [clip, at])
		else:
			assert_true(at.x > 1.1 and at.x < 1.8 and absf(at.z) < 0.7 and at.y > 0.1 and at.y < 0.9, "%s: on the heap, %s" % [clip, at])
	pit.queue_free()


func length_of(clip: StringName) -> float:
	return (load(LIBRARY) as AnimationLibrary).get_animation(clip).length


## Where they lie there is less light, and still linen is paler than the earth under it, which must not mirror the sky up to the player: the earth
## they throw in soils them, more and more.
func test_the_dead_are_seen_where_they_lie() -> void:
	var common: CommonGrave = _add("common_grave.tscn") as CommonGrave
	common.depth = 1.0
	common.dead = 4
	var down: ShaderMaterial = common.bed.get_active_material(0) as ShaderMaterial
	var mirrors: float = down.get_shader_parameter(&"specular")
	var floor_gain: float = down.get_shader_parameter(&"value_gain")
	assert_true(mirrors < 0.15, "the floor mirrors %.2f of the sky" % mirrors)
	var gains: Array[float] = []
	for earth: float in [0.0, 0.8] as Array[float]:
		common.earth = earth
		var least: float = INF
		var lying: int = 0
		for node: Node in common.find_children("*", "", true, false):
			var one: WrappedDead = node as WrappedDead
			if one == null or not one.visible:
				continue
			lying += 1
			var linen: ShaderMaterial = one.near.get_active_material(0) as ShaderMaterial
			var gain: float = linen.get_shader_parameter(&"value_gain")
			var ground: float = one.near.get_instance_shader_parameter(&"ground_y")
			least = minf(least, gain)
			assert_true(gain >= floor_gain * 0.9, "linen %.2f against earth %.2f" % [gain, floor_gain])
			assert_almost(ground, one.global_position.y - WrappedDead.RESTS_M, 0.001, "the earth goes up its sides from where it lies")
			assert_true(absf(one.soiled - lerpf(WrappedDead.SOILED_THROWN, 1.0, earth)) < 0.001, "soiled %.2f with %.1f earth" % [one.soiled, earth])
		assert_eq(lying, 4, "all four are there with %.1f earth" % earth)
		gains.append(least)
	assert_true(gains[1] < gains[0], "darker with the earth on it: %s" % [gains])
	var level: float = -CommonGrave.DEEP_M
	for i: int in range(4):
		var over: float = common.landing(i).origin.y - level
		assert_true(over > 0.08 and over < 0.45, "dead %d lies %.2f m over the floor" % [i, over])
	common.queue_free()
	await _tree.process_frame


## Two of any size, and the dead between them: their hands are where they hold it, it moves without a jerk, their feet do not slide.
func test_the_two_hold_the_dead() -> void:
	for names: Array in PAIRS:
		var ids: Array[String] = []
		ids.assign(names)
		var two: Array[Man] = [_man(ids[0]), _man(ids[1])]
		var dead: WrappedDead = _add("wrapped_dead.tscn") as WrappedDead
		dead.position.y = WrappedDead.RESTS_M
		var pair: BurialPair = _add("burial_pair.tscn") as BurialPair
		for act: StringName in BurialPair.ACTS:
			var clips: Array[StringName] = [BurialPair.clip_of(act, BurialPair.End.HEAD), BurialPair.clip_of(act, BurialPair.End.FEET)]
			if act == &"Lift":
				dead.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, WrappedDead.RESTS_M, 0.0))
			for end: int in range(2):
				two[end].look = Callable()
				two[end].root.global_transform = BurialPair.place(act, end as BurialPair.End, Transform3D.IDENTITY)
				two[end].animator.play(clips[end])
			pair.take_bodies(two[0].root, two[0].animator, two[0].skeleton, two[1].root, two[1].animator, two[1].skeleton, dead)
			var marks: Animation = (load(LIBRARY) as AnimationLibrary).get_animation(clips[0])
			var until: float = marks.length - 0.05
			for marker: StringName in [&"release", &"down"] as Array[StringName]:
				if marks.has_marker(marker):
					until = marks.get_marker_time(marker) - 0.02
			await _ticks(0.36)
			var said: Array[float] = [0.0, 0.0, 0.0, 0.0]     # a hand off, a standing ankle's way, the dead's step, a standing ball's slip
			var was: Array[Vector3] = [dead.global_position]
			for i: int in range(8):
				was.append(Vector3.INF)
			var scales: Array[float] = [two[0].skeleton.global_transform.basis.get_scale().y, two[1].skeleton.global_transform.basis.get_scale().y]
			var went: Array[float] = [0.0]
			for end: int in range(2):
				var m: Man = two[end]
				m.look = func() -> void:
					var t: float = BurialTracks.time_of(m.animator)
					for side: int in range(2):
						if BurialTracks.all().value(clips[end], "hand_l" if side == 0 else "hand_r", t, 7) > 0.999:
							var goal: Transform3D = dead.global_transform * BurialTracks.all().pose(clips[end], "hand_l" if side == 0 else "hand_r", t)
							said[0] = maxf(said[0], (m.skeleton.global_transform * m.hand(side).origin).distance_to(goal.origin))
						for part: int in range(2):
							var bone: StringName = StringName(("foot_" if part == 0 else "ball_") + ("l" if side == 0 else "r"))
							var foot: Vector3 = m.world(bone)
							var k: int = 1 + end * 4 + side * 2 + part
							if act == &"Carry":              # as if they went on over the ground
								foot.z += BurialPair.CARRY_MPS * scales[end] * went[0]
							if foot.y < m.stands(bone) + FLAT_M * scales[end]:
								if not was[k].is_finite():
									was[k] = foot
								var into: int = 1 if part == 0 else 3
								said[into] = maxf(said[into], Vector2(foot.x - was[k].x, foot.z - was[k].z).length())
							else:
								was[k] = Vector3.INF
			for i: int in range(floori((until - 0.40) / DT)):
				await _ticks(DT)
				went[0] += DT
				said[2] = maxf(said[2], dead.global_position.distance_to(was[0]))
				was[0] = dead.global_position
			print("[BURIAL] %s, %s and %s: a hand %.3f m off, a standing foot's ankle goes %.4f m, its ball %.4f m, the dead goes %.3f m in a frame" % [act, ids[0], ids[1], said[0], said[1], said[3], said[2]])
			assert_true(said[0] < OFF_M, "%s: %s, %s: a hand %.3f m from the linen it holds" % [act, ids[0], ids[1], said[0]])
			assert_true(said[1] < SLIP_M, "%s: %s, %s: the ankle of a foot that stands goes %.4f m" % [act, ids[0], ids[1], said[1]])
			assert_true(said[3] < SLIP_M, "%s: %s, %s: the ball of a foot that stands goes %.4f m" % [act, ids[0], ids[1], said[3]])
			assert_true(said[2] < 0.10, "%s: the dead jumps %.3f m" % [act, said[2]])
			assert_true(two[0].world(&"pelvis").distance_to(two[1].world(&"pelvis")) > 1.6, "%s: not into one another" % act)
		pair.let_go()
		pair.queue_free()
		dead.queue_free()
		await after_each()


## Where the hands take hold there is linen, on all three, hanging through as when carried.
func test_there_is_linen_where_they_hold() -> void:
	var dead: WrappedDead = _add("wrapped_dead.tscn") as WrappedDead
	for v: int in range(WrappedDead.VARIANTS):
		dead.variant = v
		dead.sag = 1.0
		var part: Part = Part.new(dead.near, 1)
		var linen: PackedVector3Array = part.now()
		for spot: Vector3 in [WrappedDead.HOLD_HEAD[v], WrappedDead.HOLD_FEET[v]] as Array[Vector3]:
			for m: float in [1.0, -1.0] as Array[float]:
				var nearest: float = INF
				for p: Vector3 in linen:
					nearest = minf(nearest, p.distance_to(Vector3(spot.x * m, spot.y, spot.z)))
				assert_true(nearest < 0.045, "dead %d: %.3f m from the linen at %s" % [v, nearest, spot])
		if v > 0:
			continue
		var tracks: BurialTracks = BurialTracks.all()        # and wherever else a clip has a hand that holds: when he turns about, in the swing
		for act: StringName in BurialPair.ACTS:
			for end: int in range(2):
				var clip: StringName = BurialPair.clip_of(act, end as BurialPair.End)
				for name_of: String in ["hand_l", "hand_r"] as Array[String]:
					var worst: float = 0.0
					for i: int in range(floori(length_of(clip) * 5.0)):
						if tracks.value(clip, name_of, i * 0.2, 7) < 0.999 or tracks.value(clip, "dead", i * 0.2, 7) < 0.6:
							continue
						var fist: Vector3 = tracks.pose(clip, name_of, i * 0.2) * Vector3(BurialPair.FIST.x * (1.0 if name_of == "hand_l" else -1.0), BurialPair.FIST.y, 0.0)
						var off: float = INF
						for p: Vector3 in linen:
							off = minf(off, p.distance_to(fist))
						worst = maxf(worst, off)
					assert_true(worst < 0.05, "%s: %s is %.3f m from the linen" % [clip, name_of, worst])
	dead.queue_free()
	await _tree.process_frame


func test_the_weight_of_the_things() -> void:
	var most: Dictionary[String, int] = {"grave_pit": 21000, "common_grave": 33000, "wrapped_dead_a": 9000, "wrapped_dead_b": 9000, "wrapped_dead_c": 9000, "wrapped_dead_a_light": 1300, "wrapped_dead_b_light": 1300,
			"wrapped_dead_c_light": 1300, "grave_spade": 1800, "hand_bier": 1800}
	for id: String in most:
		var model: Node = (load("res://assets/forged/props/burial/%s.glb" % id) as PackedScene).instantiate()
		var n: int = 0
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for s: int in range(mesh.get_surface_count()):
				var index: PackedInt32Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
				@warning_ignore("integer_division")
				n += index.size() / 3
		model.free()
		assert_true(n > 300 and n <= most[id], "%s: %d triangles" % [id, n])
