extends TestCase
## An infant in the arms of a village woman (tools/forge/hold_infant_clips.py, scenes/props/village/infant_in_arms.tscn) and in the cradle: on all
## six bodies, through the whole of the three clips and over other clips too, the bundle rests on her forearm and hand, stays out of her chest and
## arms and never jumps; the cradle holds it with the blanket up to its chest.

const ARMS: String = "res://scenes/props/village/infant_in_arms.tscn"
const CRADLE: String = "res://scenes/props/village/cradle.tscn"
const INFANT_MESH: String = "res://assets/forged/characters/en_infant/en_infant.glb"
const LIBRARY: String = "res://assets/forged/characters/clips/villager_clips.res"
const HELD: String = "res://assets/forged/characters/clips/villager_held.json"
const BODIES: Array[String] = ["en_folk_f", "en_folk_f_b", "en_folk_f_c", "en_folk_maid", "en_folk_maid_b", "en_folk_maid_c"]
const STAND: StringName = &"Hold_Infant"
const WALK: StringName = &"Hold_Infant_Walk"
const LOOK: StringName = &"Hold_Infant_Look"
const RECORDED: StringName = &"Villager_Walk_Rec"
const FOLDED: StringName = &"Idle_FoldArms"

const DT: float = 1.0 / 60.0
const LOOK_EVERY: int = 5                  # ticks between two measurements
const TORSO_IN_M: float = 0.016            # the loose gown gives this much under the bundle, no more
const HAND_IN_M: float = 0.009             # a finger presses the swaddling this much at the most...
const HAND_OFF_M: float = 0.008            # ...and a hand that carries is never farther from it
const ARM_IN_M: float = 0.006
const MAX_STEP_M: float = 0.010            # the bundle against her chest, from one tick to the next
const MAX_ACCEL: float = 9.0               # of the bundle in her own space, m/s2: under what one feels as a jolt
const CRADLE_TRIANGLES: int = 9000


class Woman:
	var id: String
	var root: Node3D
	var skeleton: Skeleton3D
	var animator: ActorAnimator
	var arms: InfantInArms
	var points: Dictionary[StringName, Array] = {}      # torso, arm_l, hand_l, hand_r, arm_r -> [bones, weights, places in the mesh] per point
	var binds: Array[Transform3D] = []
	var worst: Dictionary[StringName, Vector2] = {}     # part -> nearest and farthest of the nearest points, over all looks
	var on_chest: PackedVector3Array = PackedVector3Array()
	var in_space: PackedVector3Array = PackedVector3Array()
	var chest: PackedVector3Array = PackedVector3Array()
	var measure: bool = false
	var skin_bones: PackedInt32Array = PackedInt32Array()


var _tree: SceneTree
var _women: Array[Woman] = []
var _slices: PackedVector3Array = PackedVector3Array()   # of the bundle, every SLICE_M along it: middle x, y...
var _halves: PackedVector2Array = PackedVector2Array()   # ...and half its width and height
var _z0: float = 0.0

const SLICE_M: float = 0.01


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_slice_infant()


func after_each() -> void:
	for w: Woman in _women:
		w.root.queue_free()
	_women.clear()
	await _tree.process_frame


func _slice_infant() -> void:
	if not _slices.is_empty():
		return
	var model: Node = (load(INFANT_MESH) as PackedScene).instantiate()
	var points: PackedVector3Array = (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_faces()
	model.free()
	var lo: float = INF
	var hi: float = -INF
	for p: Vector3 in points:
		lo = minf(lo, p.z)
		hi = maxf(hi, p.z)
	_z0 = lo
	var n: int = ceili((hi - lo) / SLICE_M) + 1
	var low: PackedVector3Array = PackedVector3Array()
	var high: PackedVector3Array = PackedVector3Array()
	low.resize(n)
	high.resize(n)
	low.fill(Vector3.INF)
	high.fill(-Vector3.INF)
	for p: Vector3 in points:
		var k: int = roundi((p.z - lo) / SLICE_M)
		low[k] = low[k].min(p)
		high[k] = high[k].max(p)
	for k: int in range(n):
		_slices.append((low[k] + high[k]) * 0.5)
		_halves.append(Vector2(high[k].x - low[k].x, high[k].y - low[k].y) * 0.5)


## About how far a point (in the infant's own axes) is from the bundle; under 0 inside it.
func _off_bundle(p: Vector3) -> float:
	var at: float = (p.z - _z0) / SLICE_M
	if at <= 0.0 or at >= float(_slices.size() - 1):
		return maxf(-at, at - float(_slices.size() - 1)) * SLICE_M + 0.001
	var k: int = floori(at)
	var mid: Vector3 = _slices[k].lerp(_slices[k + 1], at - float(k))
	var half: Vector2 = _halves[k].lerp(_halves[k + 1], at - float(k)).max(Vector2(0.004, 0.004))
	var d: Vector2 = Vector2(p.x - mid.x, p.y - mid.y)
	var share: float = Vector2(d.x / half.x, d.y / half.y).length()
	return d.length() * (1.0 - 1.0 / maxf(share, 0.001)) if share > 0.2 else -half.x


static func _part_of(bone: String) -> StringName:
	for hand: String in ["hand", "thumb", "index", "middle", "ring", "pinky"]:
		if bone.begins_with(hand):
			return &"hand_l" if bone.ends_with("_l") else &"hand_r"
	if bone.begins_with("lowerarm") or bone.begins_with("upperarm"):
		return &"arm_l" if bone.ends_with("_l") else &"arm_r"
	if bone.begins_with("spine") or bone.begins_with("clavicle") or bone == "pelvis":
		return &"torso"
	return &""


func _woman(id: String) -> Woman:
	var w: Woman = Woman.new()
	w.id = id
	w.root = Node3D.new()
	var model: Node3D = (load("res://assets/forged/characters/%s/%s.glb" % [id, id]) as PackedScene).instantiate() as Node3D
	w.root.add_child(model)
	_tree.root.add_child(w.root)
	w.skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	w.animator = ActorAnimator.new(w.root, model, null, [STAND, WALK, LOOK, RECORDED, FOLDED] as Array[StringName], LIBRARY)
	w.arms = (load(ARMS) as PackedScene).instantiate() as InfantInArms
	w.arms.animator = w.animator
	w.arms.skeleton = w.skeleton
	w.arms.look_every_s = Vector2.ZERO
	w.root.add_child(w.arms)
	_take_points(w)
	w.skeleton.skeleton_updated.connect(_measure.bind(w))
	_women.append(w)
	return w


## The points of her skin and clothes that can come near the bundle, with the bones that carry them.
func _take_points(w: Woman) -> void:
	var body: MeshInstance3D = _body_mesh(w.skeleton)
	var skin: Skin = body.skin
	for i: int in range(skin.get_bind_count()):
		w.binds.append(skin.get_bind_pose(i))
		var bone: int = w.skeleton.find_bone(skin.get_bind_name(i))
		w.skin_bones.append(bone if bone >= 0 else skin.get_bind_bone(i))
	for part: StringName in [&"torso", &"arm_l", &"arm_r", &"hand_l", &"hand_r"]:
		w.points[part] = []
	var surface: Array = ExactBody.light_mesh(body).surface_get_arrays(0)
	var places: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = surface[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = surface[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per: int = bones.size() / places.size()
	for v: int in range(places.size()):
		var most: int = 0
		for k: int in range(per):
			if weights[v * per + k] > weights[v * per + most]:
				most = k
		var part: StringName = _part_of(w.skeleton.get_bone_name(w.skin_bones[bones[v * per + most]]))
		if part != &"" and (not String(part).begins_with("hand") or v % 2 == 0):
			w.points[part].append([places[v], bones.slice(v * per, v * per + per), weights.slice(v * per, v * per + per)])


## Inside the skeleton's update, where the pose is the one that is drawn.
func _measure(w: Woman) -> void:
	if not w.measure:
		return
	var sk: Skeleton3D = w.skeleton
	var unit: float = sk.global_transform.basis.get_scale().y
	var bundle: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"lowerarm_l")) * w.arms.infant.transform
	assert_true(bundle.origin.distance_to(w.arms.infant.global_position) < 0.001, "%s: the bundle hangs where the arm is drawn" % w.id)
	var spine: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"spine_03"))
	w.on_chest.append(spine.affine_inverse() * bundle.origin * unit)
	w.chest.append(w.root.global_transform.affine_inverse() * spine.origin)
	w.in_space.append(w.root.global_transform.affine_inverse() * bundle.origin)
	if w.on_chest.size() % LOOK_EVERY != 1:
		return
	var to: Transform3D = bundle.affine_inverse() * sk.global_transform
	var carried: Array[Transform3D] = []
	for i: int in range(w.binds.size()):
		carried.append(to * sk.get_bone_global_pose(w.skin_bones[i]) * w.binds[i])
	for part: StringName in w.points:
		var nearest: float = 0.2
		for point: Array in w.points[part]:
			var at: Vector3 = Vector3.ZERO
			var from: Vector3 = point[0]
			var bones: PackedInt32Array = point[1]
			var weights: PackedFloat32Array = point[2]
			for k: int in range(bones.size()):
				if weights[k] > 0.0:
					at += carried[bones[k]] * from * weights[k]
			if absf(at.x) < 0.14 and at.y > -0.05 and at.y < 0.2:
				nearest = minf(nearest, _off_bundle(at))
		var was: Vector2 = w.worst.get(part, Vector2(INF, -INF))
		w.worst[part] = Vector2(minf(was.x, nearest), maxf(was.y, nearest))


## Plays `clip` on every woman for `seconds` and measures.
func _run(clip: StringName, seconds: float, settle_s: float = 0.6) -> void:
	for w: Woman in _women:
		w.animator.play(clip)
	await _ticks(settle_s)
	for w: Woman in _women:
		w.worst.clear()
		w.on_chest.clear()
		w.in_space.clear()
		w.chest.clear()
		w.measure = true
	await _ticks(seconds)
	for w: Woman in _women:
		w.measure = false


func _ticks(seconds: float) -> void:
	for i: int in range(roundi(seconds / DT)):
		await _tree.process_frame
		for w: Woman in _women:
			w.animator.tick(DT)


func _check_held(w: Woman, during: String, right_hand_carries: bool = true) -> void:
	var said: PackedStringArray = PackedStringArray()
	for part: StringName in w.worst:
		said.append("%s %.4f..%.4f" % [part, w.worst[part].x, w.worst[part].y])
	print("[INFANT] %s %s: %s" % [w.id, during, ", ".join(said)])
	assert_true(w.worst[&"torso"].x > -TORSO_IN_M, "%s %s: %.4f in her chest" % [w.id, during, w.worst[&"torso"].x])
	for part: StringName in [&"arm_l", &"arm_r"]:
		assert_true(w.worst[part].x > -ARM_IN_M, "%s %s: %s %.4f in the bundle" % [w.id, during, part, w.worst[part].x])
	assert_true(w.worst[&"arm_l"].y < HAND_OFF_M, "%s %s: it lies on her forearm (%.4f)" % [w.id, during, w.worst[&"arm_l"].y])
	for part: StringName in [&"hand_l", &"hand_r"]:
		assert_true(w.worst[part].x > -HAND_IN_M, "%s %s: %s %.4f in the bundle" % [w.id, during, part, w.worst[part].x])
	assert_true(w.worst[&"hand_l"].y < HAND_OFF_M, "%s %s: her left hand carries (%.4f)" % [w.id, during, w.worst[&"hand_l"].y])
	if right_hand_carries:
		assert_true(w.worst[&"hand_r"].y < HAND_OFF_M, "%s %s: her right hand carries (%.4f)" % [w.id, during, w.worst[&"hand_r"].y])


## The hardest jolt of a way, m/s2; over two ticks: the keys of the walk are not on the ticks.
func _jolt(way: PackedVector3Array) -> float:
	var most: float = 0.0
	for i: int in range(2, way.size() - 2, 2):
		most = maxf(most, (way[i + 2] - 2.0 * way[i] + way[i - 2]).length() / (4.0 * DT * DT))
	return most


## `bound`: what a jolt may be at the most.
func _check_smooth(w: Woman, during: String, bound: float = MAX_ACCEL) -> void:
	var most: float = 0.0
	for i: int in range(1, w.on_chest.size()):
		most = maxf(most, w.on_chest[i].distance_to(w.on_chest[i - 1]))
	var jolt: float = _jolt(w.in_space)
	print("[INFANT] %s %s: against the chest %.4f m a tick, %.1f m/s2 (the chest itself %.1f)" % [w.id, during, most, jolt, _jolt(w.chest)])
	assert_true(most < MAX_STEP_M, "%s %s: the bundle jumps %.4f m" % [w.id, during, most])
	assert_true(jolt < bound, "%s %s: a jolt of %.1f m/s2" % [w.id, during, jolt])


# --- the clips -----------------------------------------------------------------------------------------------------------

func test_the_clips_are_there_and_loop() -> void:
	var library: AnimationLibrary = load(LIBRARY) as AnimationLibrary
	var lengths: Dictionary[StringName, float] = {STAND: 12.0, WALK: library.get_animation(RECORDED).length, LOOK: 6.0}
	for clip: StringName in lengths:
		assert_true(library.has_animation(clip), String(clip))
		var a: Animation = library.get_animation(clip)
		assert_almost(a.length, lengths[clip], 0.001, String(clip))
		assert_eq(a.loop_mode, Animation.LOOP_NONE if clip == LOOK else Animation.LOOP_LINEAR, "%s loops" % clip)
		var first: Animation = library.get_animation(STAND)
		for i: int in range(a.get_track_count()):
			if a.track_get_type(i) != Animation.TYPE_ROTATION_3D:
				continue
			var at_end: Quaternion = a.rotation_track_interpolate(i, a.length)
			assert_true(rad_to_deg(a.rotation_track_interpolate(i, 0.0).angle_to(at_end)) < 0.5, "%s ends as it begins: %s" % [clip, a.track_get_path(i)])
			if clip == LOOK:
				var j: int = first.find_track(a.track_get_path(i), Animation.TYPE_ROTATION_3D)
				assert_true(rad_to_deg(first.rotation_track_interpolate(j, 0.0).angle_to(at_end)) < 0.5, "Look ends as Hold_Infant begins: %s" % a.track_get_path(i))
	var walk: Animation = library.get_animation(WALK)
	var recorded: Animation = library.get_animation(RECORDED)
	for foot: StringName in [&"footstep_l", &"footstep_r"]:
		assert_almost(walk.get_marker_time(foot), recorded.get_marker_time(foot), 0.001, "%s in step with the recorded walk" % foot)


func test_the_scene_has_the_place_the_clips_were_made_for() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HELD))
	var place: Dictionary = data["infant_on_lowerarm_l"]
	var at: Array[float] = []
	var written: Array = place["at"]
	at.assign(written)
	var turn: Array[float] = []
	written = place["turn"]
	turn.assign(written)
	var arms: InfantInArms = (load(ARMS) as PackedScene).instantiate() as InfantInArms
	var made_at: Vector3 = Vector3(at[0], at[1], at[2])
	var made_turn: Quaternion = Quaternion(turn[1], turn[2], turn[3], turn[0])
	assert_true(arms.at.distance_to(made_at) < 0.001, "at: %s" % made_at)
	assert_true(rad_to_deg(arms.turn.angle_to(made_turn)) < 0.2, "turn: %s" % made_turn)
	for id: String in BODIES:
		assert_true(arms.fit.has(StringName(id)), "%s has a fit" % id)
	arms.free()


# --- in her arms --------------------------------------------------------------------------------------------------------

func test_standing_she_holds_it_on_every_body() -> void:
	for id: String in BODIES:
		_woman(id)
	await _run(STAND, 12.0)
	for w: Woman in _women:
		_check_held(w, "standing")
		_check_smooth(w, "standing")


func test_walking_she_holds_it_on_every_body() -> void:
	for id: String in BODIES:
		_woman(id)
	await _run(WALK, 2.4)
	for w: Woman in _women:
		_check_held(w, "walking")
		_check_smooth(w, "walking")


func test_looking_down_she_keeps_it_on_her_arm_on_every_body() -> void:
	for id: String in BODIES:
		_woman(id)
	await _run(STAND, 0.1)
	await _run(LOOK, 6.4, 0.0)
	for w: Woman in _women:
		_check_held(w, "looking down", false)
		_check_smooth(w, "looking down")


## The village's own clips under the arms: folded arms, and the recorded walk, in step with it.
func test_the_arms_go_over_other_clips() -> void:
	for id: String in ["en_folk_f", "en_folk_maid"] as Array[String]:
		_woman(id)
	await _run(FOLDED, 3.0)
	for w: Woman in _women:
		assert_eq(w.arms.pose.clip, STAND)
		_check_held(w, "over folded arms")
	await _run(RECORDED, 2.4)
	for w: Woman in _women:
		assert_eq(w.arms.pose.clip, WALK)
		var half: float = w.animator.length_of(WALK) * 0.5
		assert_almost(wrapf(w.arms.pose.at_s - w.animator.playhead(), -half, half), 0.0, 0.05, "in step")
		_check_held(w, "over the recorded walk")


## From standing to walking, back, and to the look: the bundle never jumps, and the look runs out by itself.
func test_nothing_jumps_when_she_sets_off_or_looks_down() -> void:
	var w: Woman = _woman("en_folk_f")
	await _run(FOLDED, 0.5)
	w.measure = true
	w.animator.play(RECORDED)
	await _ticks(1.7)
	w.animator.play(FOLDED)
	await _ticks(0.9)
	w.arms.look_down()
	await _ticks(1.0)
	assert_true(w.arms.pose.is_looking())
	await _ticks(6.0)
	assert_eq(w.arms.pose.clip, STAND, "after the look she stands as before")
	w.animator.play(STAND)
	await _ticks(1.0)
	w.measure = false
	_check_held(w, "from one to the other", false)
	_check_smooth(w, "from one to the other", _jolt(w.chest) + MAX_ACCEL)       # the animator's own change of clip shakes the whole body


func test_it_goes_onto_an_actor_and_off_again() -> void:
	var actor: CombatActor = (load("res://scenes/actors/en_folk_maid.tscn") as PackedScene).instantiate() as CombatActor
	actor.civil = true
	_tree.root.add_child(actor)
	actor.set_physics_process(false)
	var before: int = actor.skeleton.get_child_count()
	var arms: InfantInArms = (load(ARMS) as PackedScene).instantiate() as InfantInArms
	actor.add_child(arms)
	await _tree.process_frame
	assert_not_null(arms.pose, "the arms are hers")
	assert_eq(arms.get_parent(), actor)
	assert_eq(arms.mount.get_parent(), actor.skeleton)
	assert_true(arms.find_children("*", "CollisionObject3D", true, false).is_empty(), "nothing of it can be hit")
	actor.remove_child(arms)
	arms.queue_free()
	await _tree.process_frame
	await _tree.process_frame
	assert_eq(actor.skeleton.get_child_count(), before, "nothing is left on her skeleton")
	actor.add_child((load(ARMS) as PackedScene).instantiate())
	await _tree.process_frame
	actor.queue_free()                                       # and with her it goes too
	await _tree.process_frame


## The gown of en_folk_f* folds in on itself at the upper arms: two pieces of cloth lie there, moved by her bones and in her own material.
func test_the_sleeves_are_whole_where_the_gown_needs_it() -> void:
	for id: String in BODIES:
		var w: Woman = _woman(id)
		await _tree.process_frame
		var sleeves: MeshInstance3D = w.skeleton.get_node_or_null("Sleeves") as MeshInstance3D
		assert_eq(sleeves != null, w.arms.sleeved.has(StringName(id)), id)
		assert_false(w.arms.has_node("Sleeves"), id + ": it hangs on her skeleton or is gone")
		if sleeves == null:
			continue
		var body: MeshInstance3D = _body_mesh(w.skeleton)
		assert_eq(sleeves.skin, body.skin, id)
		assert_eq(sleeves.get_node(sleeves.skeleton), w.skeleton, id)
		assert_eq(sleeves.material_override, body.get_active_material(0), id)
		assert_true(body.mesh.get_aabb().grow(0.02).encloses(sleeves.mesh.get_aabb()), "%s: it was made for another body" % id)


func _body_mesh(skeleton: Skeleton3D) -> MeshInstance3D:
	for node: Node in skeleton.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).skin != null and node.name != &"Sleeves":
			return node as MeshInstance3D
	return null


func test_the_light_infant_is_shown_from_afar() -> void:
	var w: Woman = _woman("en_folk_f")
	var body: InfantBody = w.arms.infant
	for step: Array in [[2.0, true], [6.5, true], [8.0, false], [6.5, false], [5.0, true]] as Array[Array]:
		var far_m: float = step[0]
		body.look_from(far_m)
		assert_eq(body.near.visible, step[1], "%.1f m" % far_m)
		assert_eq(body.light.visible, not body.near.visible, "%.1f m" % far_m)


# --- the cradle ----------------------------------------------------------------------------------------------------------

func _bounds(root: Node3D) -> AABB:
	var out: AABB = AABB()
	var any: bool = false
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		var box: AABB = mi.global_transform * mi.get_aabb()
		out = out.merge(box) if any else box
		any = true
	return out


func _triangles(root: Node) -> int:
	var n: int = 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for s: int in range(mesh.get_surface_count()):
			var index: PackedInt32Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			@warning_ignore("integer_division")
			n += index.size() / 3
	return n


func test_the_cradle() -> void:
	var cradle: Cradle = (load(CRADLE) as PackedScene).instantiate() as Cradle
	_tree.root.add_child(cradle)
	var marker: Marker3D = cradle.get_node("Infant") as Marker3D
	assert_not_null(marker, "a marker where the infant lies")
	var wood: AABB = _bounds(cradle.get_node("Mesh") as Node3D)
	assert_true(wood.size.z > 0.74 and wood.size.z < 0.86, "about 80 cm long: %.2f" % wood.size.z)
	assert_true(absf(wood.position.y) < 0.01, "it stands on the ground")
	var child: AABB = _bounds(marker.get_node("Bundle") as Node3D)
	assert_true(wood.encloses(child), "the infant lies inside: %s in %s" % [child, wood])
	var blanket: AABB = _bounds(marker.get_node("Blanket") as Node3D)
	var crown: float = child.position.z
	assert_true(blanket.position.z > crown + 0.17 and blanket.position.z < crown + 0.3, "the blanket ends at its chest: %.3f from the crown" % (blanket.position.z - crown))
	assert_true(blanket.end.y > child.end.y - 0.03, "and lies over it")
	assert_true(_triangles(cradle.get_node("Mesh")) + _triangles(marker.get_node("Blanket")) <= CRADLE_TRIANGLES, "budget")
	assert_true(_triangles(cradle.get_node("Mesh")) + _triangles(cradle.get_node("BlanketEmpty")) <= CRADLE_TRIANGLES, "budget")
	for node: Node in cradle.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count()):
			var made: Dictionary = RenderingServer.mesh_get_surface(mi.mesh.get_rid(), s)
			assert_true(mi.get_active_material(s) is ShaderMaterial, "%s wears the project's materials" % mi.name)
			var lods: Array = made.get("lods", [])
			assert_true(DisplayServer.get_name() == "headless" or not lods.is_empty(), "%s surface %d has levels of detail" % [mi.name, s])
	assert_eq(cradle.collision_layer, 1)
	var shapes: Array[Node] = cradle.find_children("*", "CollisionShape3D", false, false)
	assert_eq(shapes.size(), 2)
	assert_true(marker.visible and not cradle.thrown_back.visible)
	marker.visible = false
	assert_true(cradle.thrown_back.visible, "without the infant the blanket lies thrown back")
	marker.visible = true
	assert_false(cradle.thrown_back.visible)
	cradle.queue_free()
	await _tree.process_frame
