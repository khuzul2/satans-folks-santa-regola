extends TestCase
## FLOCK: goat and sheep. Three levels of detail that hand over to each other, coats that differ only in material, horns that can be left
## off, and clips whose feet stand still on the ground at the speed the clips document gives.

const GOATS: Array[String] = ["en_goat", "en_goat_grey", "en_goat_black", "en_goat_polled", "en_goat_grey_polled", "en_goat_black_polled"]
const SHEEP: Array[String] = ["en_sheep", "en_sheep_brown", "en_sheep_polled", "en_sheep_brown_polled"]
const SHADER_PATH: String = "res://shaders/master_skin.gdshader"
const HORN_SEGMENT: int = 13
const HOOVES: Array[String] = ["BackHoof.L", "FrontHoof.L", "BackHoof.R", "FrontHoof.R"]
const FPS: float = 30.0
## A sole this close to the ground carries weight; a foot that is still swinging in passes 2 to 4 mm in its last frame.
const DOWN_M: float = 0.0015

var _holder: Node3D


func before_each() -> void:
	_holder = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_holder)


func after_each() -> void:
	_holder.queue_free()


func _animal(id: String) -> Node3D:
	var node: Node3D = (load("res://scenes/props/creatures/%s.tscn" % id) as PackedScene).instantiate() as Node3D
	_holder.add_child(node)
	return node


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Dictionary = parsed
	return out


func _model(id: String) -> String:
	return "en_goat" if id.begins_with("en_goat") else "en_sheep"


func _report(id: String) -> Dictionary:
	return _json("res://assets/forged/creatures/%s.json" % _model(id))


func _levels(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in root.find_children("*_lod?", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out


func _player(root: Node) -> AnimationPlayer:
	return root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer


func _skeleton(root: Node) -> Skeleton3D:
	return root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _pose(player: AnimationPlayer, clip: String, at: float) -> void:
	player.play(clip)
	player.seek(at, true)
	player.pause()


## The middle of each sole in the animal's own space: the point below the hoof bone that touches the ground at rest.
func _soles(skeleton: Skeleton3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for hoof: String in HOOVES:
		var bone: int = skeleton.find_bone(hoof)
		var rest: Transform3D = skeleton.get_bone_global_rest(bone)
		var under: Vector3 = Vector3(rest.origin.x, 0.0, rest.origin.z)
		out.append(skeleton.get_bone_global_pose(bone) * (rest.affine_inverse() * under))
	return out


func _track(id: String, clip: String) -> Array[Array]:
	var node: Node3D = _animal(id)
	var player: AnimationPlayer = _player(node)
	var skeleton: Skeleton3D = _skeleton(node)
	var out: Array[Array] = []
	for i: int in range(roundi(player.get_animation(clip).length * FPS)):
		_pose(player, clip, float(i) / FPS)
		out.append(_soles(skeleton))
	return out


## The share of the cycle at which each foot comes down, in the order of HOOVES, counted from the left hind.
func _beats(track: Array[Array]) -> Array[float]:
	var out: Array[float] = []
	for foot: int in range(HOOVES.size()):
		var beat: float = -1.0
		for i: int in range(track.size()):
			var now: Vector3 = track[i][foot]
			var before: Vector3 = track[posmod(i - 1, track.size())][foot]
			if now.y < DOWN_M * 5.0 and before.y >= DOWN_M * 5.0:
				beat = float(i) / float(track.size())
		out.append(beat)
	var first: float = out[0]
	for foot: int in range(out.size()):
		assert_true(out[foot] >= 0.0, HOOVES[foot] + " is lifted and set down")
		out[foot] = fposmod(out[foot] - first, 1.0)
	return out


func test_every_coat_has_three_levels_that_hand_over() -> void:
	for id: String in GOATS + SHEEP:
		var levels: Array[MeshInstance3D] = _levels(_animal(id))
		assert_eq(levels.size(), 3, id + ": three levels of detail")
		var wanted: Array = _report(id)["levels"]
		var last: float = 0.0
		for k: int in range(levels.size()):
			var mi: MeshInstance3D = levels[k]
			assert_true(String(mi.name).ends_with("_lod%d" % k), "%s: %s in its place" % [id, mi.name])
			assert_almost(mi.visibility_range_begin, last, 0.001, "%s level %d begins where the one before ends" % [id, k])
			last = mi.visibility_range_end
			assert_eq(last > 0.0, k < 2, "%s level %d: only the last has no end" % [id, k])
			var triangles: int = 0
			for s: int in range(mi.mesh.get_surface_count()):
				var arrays: Array = mi.mesh.surface_get_arrays(s)
				var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				triangles += index.size() / 3
			var level: Dictionary = wanted[k]
			var total: int = level["total"]
			var budget: int = level["budget"]
			assert_true(absi(triangles - total) <= 4, "%s level %d: %d triangles, report %d" % [id, k, triangles, total])
			assert_true(triangles <= budget, "%s level %d within %d triangles" % [id, k, budget])


func test_coats_wear_master_skin_and_horns_are_a_segment() -> void:
	var seen: Dictionary[String, bool] = {}
	for id: String in GOATS + SHEEP:
		var polled: bool = id.ends_with("_polled")
		for mi: MeshInstance3D in _levels(_animal(id)):
			var mask: Variant = mi.get_instance_shader_parameter(&"severed_mask")
			var bits: int = mask if mask != null else 0
			assert_eq(bits, (1 << HORN_SEGMENT) if polled else 0, "%s %s: horns" % [id, mi.name])
			var horn: int = 0
			for s: int in range(mi.mesh.get_surface_count()):
				var mat: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
				assert_not_null(mat, "%s surface %d: ShaderMaterial" % [id, s])
				if mat == null:
					continue
				assert_eq(mat.shader.resource_path, SHADER_PATH, id + ": master_skin")
				assert_true(mat.resource_path.get_file().begins_with("cr_"), id + ": material " + mat.resource_path)
				assert_not_null(mat.get_shader_parameter(&"albedo_tex"), id + ": painted coat")
				assert_not_null(mat.get_shader_parameter(&"normal_tex"), id + ": normal map")
				seen[mat.resource_path] = true
				var arrays: Array = mi.mesh.surface_get_arrays(s)
				var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				assert_eq(uv2.size(), verts.size(), id + ": UV2 on every vertex")
				var wrong: int = 0
				for uv: Vector2 in uv2:
					var segment: int = floori(uv.x * 16.0)
					horn += 1 if segment == HORN_SEGMENT else 0
					if (segment != 0 and segment != HORN_SEGMENT) or uv.y < 0.0 or uv.y > 0.9001 or SkinTestBody.is_hidden(uv, 0, 0):
						wrong += 1
				assert_eq(wrong, 0, id + ": only body and horn segments, wear in range, nothing collapses")
			assert_true(horn > 0, "%s %s: has horns to leave off" % [id, mi.name])
	assert_eq(seen.size(), 10, "three goat coats and two sheep coats, hide and hair each")


func test_bones_the_quadruped_code_looks_for() -> void:
	for id: String in ["en_goat", "en_sheep"]:
		var skeleton: Skeleton3D = _skeleton(_animal(id))
		for bone: String in ["Body", "Torso", "Neck1", "Head", "Jaw", "FrontUpperLeg.L", "FrontLowerLeg.R", "BackLeg.L", "BackLowerLeg.R", "Tail1"]:
			assert_true(skeleton.find_bone(bone) >= 0, "%s has %s" % [id, bone])


func test_no_foot_slides_at_the_documented_speed() -> void:
	for id: String in ["en_goat", "en_sheep"]:
		var clips: Dictionary = _json("res://scenes/props/creatures/%s.clips.json" % id)["clips"]
		for clip: String in ["Eat_Walk", "Walk", "Trot"]:
			var entry: Dictionary = clips[clip]
			var speed: float = entry["speed_mps"]
			var track: Array[Array] = _track(id, clip)
			var planted: int = 0
			var worst: float = 0.0
			for foot: int in range(HOOVES.size()):
				var spot: Vector3 = Vector3.INF
				# twice round the cycle, so that a step over the seam of the loop is seen whole
				for i: int in range(track.size() * 2):
					var at: Vector3 = track[i % track.size()][foot]
					if at.y >= DOWN_M:
						spot = Vector3.INF
						continue
					# forward is -z: where the sole stands on the ground while the animal moves on at the documented speed
					var ground: Vector3 = Vector3(at.x, 0.0, at.z - speed * float(i) / FPS)
					if spot == Vector3.INF:
						spot = ground
					worst = maxf(worst, spot.distance_to(ground))
					planted += 1
			assert_true(planted > track.size(), "%s %s: feet stand on the ground (%d)" % [id, clip, planted])
			assert_true(worst < 0.006, "%s %s: a hoof slides %.1f mm during a step at %.2f m/s" % [id, clip, worst * 1000.0, speed])


func test_walk_has_four_beats_and_trot_two() -> void:
	for id: String in ["en_goat", "en_sheep"]:
		var walk: Array[float] = _beats(_track(id, "Walk"))
		for foot: int in range(4):
			assert_almost(walk[foot], 0.25 * float(foot), 0.08, "%s walk: %s in lateral sequence" % [id, HOOVES[foot]])
		var trot: Array[float] = _beats(_track(id, "Trot"))
		assert_almost(minf(trot[3], 1.0 - trot[3]), 0.0, 0.09, id + " trot: right fore with left hind")
		assert_almost(trot[1], trot[2], 0.09, id + " trot: left fore with right hind")
		assert_almost(trot[2], 0.5, 0.09, id + " trot: the diagonals alternate")


func test_no_clip_sinks_the_feet() -> void:
	for id: String in ["en_goat", "en_sheep"]:
		var player: AnimationPlayer = _player(_animal(id))
		for clip: String in player.get_animation_list():
			var deepest: float = 0.0
			for soles: Array in _track(id, clip):
				for sole: Vector3 in soles:
					deepest = minf(deepest, sole.y)
			assert_true(deepest > -0.03, "%s %s: a hoof is %.3f m under the ground" % [id, clip, deepest])


## The lowest point of the head's skin in a pose.
func _muzzle(node: Node3D) -> float:
	var skeleton: Skeleton3D = _skeleton(node)
	var mi: MeshInstance3D = _levels(node)[1]
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var each: int = bones.size() / verts.size()
	var pose: Array[Transform3D] = []
	var is_head: Array[bool] = []
	for bind: int in range(mi.skin.get_bind_count()):
		var bone: int = skeleton.find_bone(mi.skin.get_bind_name(bind)) if mi.skin.get_bind_bone(bind) < 0 else mi.skin.get_bind_bone(bind)
		pose.append(skeleton.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind))
		is_head.append(skeleton.get_bone_name(bone) in ["Head", "Jaw"])
	var low: float = INF
	for v: int in range(verts.size()):
		var at: Vector3 = Vector3.ZERO
		var head: float = 0.0
		for k: int in range(v * each, (v + 1) * each):
			at += pose[bones[k]] * verts[v] * weights[k]
			head += weights[k] if is_head[bones[k]] else 0.0
		if head > 0.9:
			low = minf(low, at.y)
	return low


func test_the_grazing_mouth_reaches_the_ground() -> void:
	for id: String in ["en_goat", "en_sheep"]:
		var node: Node3D = _animal(id)
		var player: AnimationPlayer = _player(node)
		for clip: String in ["Eat", "Eat_Walk"]:
			var low: float = INF
			for i: int in range(0, roundi(player.get_animation(clip).length * FPS), 6):
				_pose(player, clip, float(i) / FPS)
				low = minf(low, _muzzle(node))
			assert_true(low < 0.02 and low > -0.03, "%s %s: the mouth comes to %.3f m" % [id, clip, low])
		_pose(player, "Idle", 0.0)
		assert_true(_muzzle(node) > 0.3, id + ": the head is up when it stands")


func test_the_animals_are_small_breeds() -> void:
	for id: String in ["en_goat", "en_sheep"]:
		var withers: float = _report(id)["withers_m"]
		assert_true(withers > 0.58 and withers < 0.8, "%s: %.2f m at the withers" % [id, withers])


func test_blood_reaches_every_level() -> void:
	for id: String in ["en_goat", "en_sheep_brown_polled"]:
		var node: Node3D = _animal(id)
		BloodFx.stain(node, 0.5)
		for mi: MeshInstance3D in _levels(node):
			var amount: float = mi.get_instance_shader_parameter(&"blood_amount")
			assert_almost(amount, 0.5, 0.001, "%s %s: blood_amount" % [id, mi.name])
		BloodFx.wash(node, 1.0)
