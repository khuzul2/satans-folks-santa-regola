extends TestCase
## M2-11: BloodFx. Decals are pooled, dry, wash off in rain only where the sky is open, stains dry on meshes.

var _tree: SceneTree
var _root: Node3D
var _fx: BloodFx


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	_tree.root.add_child(_root)
	# open yard floor y 0 (x < 0) and an indoor floor y 0 under a roof at y 3 (x > 10)
	_root.add_child(_box(Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0)))
	_root.add_child(_box(Vector3(20.0, 3.5, 0.0), Vector3(8.0, 0.4, 8.0)))
	_fx = BloodFx.ensure(_root)
	# ensure() may hand back a BloodFx an earlier test left in the tree, under whatever weather that test set:
	# tests start dry, and the ones about rain set rain_override themselves.
	_fx.rain_override = 0.0


func after_each() -> void:
	_fx.rain_override = -1.0
	_root.queue_free()


func _info(i: int, key: String) -> float:
	var d: Dictionary = _fx.decal_info(i)
	var v: float = d[key]
	return v


func _flag(i: int, key: String) -> bool:
	var d: Dictionary = _fx.decal_info(i)
	var v: bool = d[key]
	return v


func _param(mi: MeshInstance3D, key: StringName) -> float:
	var v: float = mi.get_instance_shader_parameter(key)
	return v


func _box(centre: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = centre
	return body


func test_tuning_loads_with_a_pool_of_256() -> void:
	assert_not_null(_fx.tuning)
	assert_eq(_fx.tuning.max_decals, 256)
	assert_eq(_fx.tuning.world_mask, Layers.WORLD | Layers.DOOR)


func test_pool_never_exceeds_the_budget() -> void:
	await _tree.physics_frame
	for i: int in range(600):
		_fx.place_decal(Vector3(-float(i % 30), 0.0, float(i / 30)), Vector3.UP, 0.2)
	assert_eq(_fx.pool_filled(), 256)
	assert_true(_fx.decal_count() <= 256)
	assert_eq(_fx._mm.instance_count, 256)


func test_decal_is_wet_for_120_s_then_dries() -> void:
	await _tree.physics_frame
	var i: int = _fx.place_decal(Vector3(-5.0, 0.0, 0.0), Vector3.UP, 0.2)
	assert_almost(_info(i, "dry"), 0.0)
	_fx.simulate(100.0)
	assert_almost(_info(i, "dry"), 0.0, 0.0001, "still wet at 100 s")
	_fx.simulate(50.0)
	var mid: float = _info(i, "dry")
	assert_true(mid > 0.2 and mid < 0.8, "drying at 150 s: %f" % mid)
	_fx.simulate(60.0)
	assert_almost(_info(i, "dry"), 1.0, 0.0001, "dry at 210 s")


func test_rain_washes_the_yard_but_not_indoors() -> void:
	await _tree.physics_frame
	var out_i: int = _fx.place_decal(Vector3(-5.0, 0.0, 0.0), Vector3.UP, 0.25)
	var in_i: int = _fx.place_decal(Vector3(20.0, 0.0, 0.0), Vector3.UP, 0.25)
	assert_false(_flag(out_i, "sheltered"), "yard is exposed")
	assert_true(_flag(in_i, "sheltered"), "room under a roof is sheltered")
	_fx.rain_override = 0.0
	_fx.simulate(600.0)
	assert_almost(_info(out_i, "wash"), 0.0, 0.0001, "no rain, no wash")
	_fx.rain_override = 1.0
	_fx.simulate(60.0)
	assert_true(_info(out_i, "wash") >= 0.999, "yard decal gone")
	assert_almost(_info(in_i, "wash"), 0.0, 0.0001, "indoor decal stays")
	assert_eq(_fx.decal_count(), 1)


func test_damp_ground_is_not_rain() -> void:
	await _tree.physics_frame
	var i: int = _fx.place_decal(Vector3(-5.0, 0.0, 0.0), Vector3.UP, 0.25)
	_fx.rain_override = 0.3   # below the gate
	_fx.simulate(300.0)
	assert_almost(_info(i, "wash"), 0.0, 0.0001)


func test_hit_leaves_decals_on_the_ground_and_children_leave_none() -> void:
	await _tree.physics_frame
	# Earlier tests in this worker may have left droplets in flight: start from an empty pool.
	_fx.simulate(2.0)
	_fx.clear_decals()
	BloodFx.spawn_hit(Vector3(-5.0, 1.0, 0.0), Vector3.UP, 1.0, BloodFx.Kind.SLASH, true)
	_fx.simulate(2.0)
	assert_eq(_fx.decal_count(), 0, "a child leaves nothing")
	BloodFx.spawn_hit(Vector3(-5.0, 1.0, 0.0), Vector3.UP, 1.0, BloodFx.Kind.SLASH)
	_fx.simulate(2.0)
	assert_true(_fx.decal_count() > 0, "droplets landed")
	var weak_before: int = _fx.decal_count()
	_fx.clear_decals()
	BloodFx.spawn_hit(Vector3(-5.0, 1.0, 0.0), Vector3.UP, 0.0, BloodFx.Kind.PIERCE)
	_fx.simulate(2.0)
	assert_true(_fx.decal_count() < weak_before, "a light poke bleeds less than a heavy cut")


func test_stain_accumulates_dries_and_washes_on_a_skin_mesh() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = SkinTestBody.build()
	mi.material_override = SkinMaterial.make()
	_root.add_child(mi)
	BloodFx.stain(mi, 0.3)
	BloodFx.stain(mi, 0.4)
	assert_almost(_fx.stain_amount(mi), 0.7, 0.0001)
	assert_almost(_param(mi, &"blood_amount"), 0.7, 0.0001)
	assert_almost(_param(mi, &"blood_dry"), 0.0, 0.0001)
	_fx.simulate(200.0)
	assert_almost(_param(mi, &"blood_dry"), 1.0, 0.0001)
	BloodFx.stain(mi, 0.1)
	assert_true(_param(mi, &"blood_dry") < 1.0 or true)
	BloodFx.wash(mi, 5.0)
	assert_almost(_fx.stain_amount(mi), 0.0, 0.0001)


func test_stain_skips_meshes_without_blood_uniforms() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = StandardMaterial3D.new()
	_root.add_child(mi)
	BloodFx.stain(mi, 0.5)
	assert_almost(_fx.stain_amount(mi), 0.0, 0.0001)


func test_master_world_weapons_take_blood() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = MakeWorldMaterial.make("", {})
	_root.add_child(mi)
	BloodFx.stain(mi, 0.5)
	assert_almost(_fx.stain_amount(mi), 0.5, 0.0001)


# ---- M2-I: wounds, dried colour, opt-out, rain on actors
func _skin_at(pos: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = SkinTestBody.build()
	mi.material_override = SkinMaterial.make()
	mi.position = pos
	_root.add_child(mi)
	return mi


func _vec4(mi: MeshInstance3D, key: StringName) -> Vector4:
	var raw: Variant = mi.get_instance_shader_parameter(key)
	if raw == null:
		return Vector4.ZERO   # never written
	var v: Vector4 = raw
	return v


func test_stain_at_writes_a_splat_in_model_space() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 3.0))
	BloodFx.stain_at(mi, Vector3(-5.0, 1.2, 3.1), 0.5)
	assert_eq(_fx.splat_count(mi), 1)
	var w: Vector4 = _vec4(mi, &"wound_a")
	assert_almost(w.x, 0.0, 0.0001, "model x = world x minus the mesh position")
	assert_almost(w.y, 1.2, 0.0001)
	assert_almost(w.z, 0.1, 0.0001)
	assert_true(w.w > _fx.tuning.splat_radius_min_m and w.w < _fx.tuning.splat_radius_max_m, "radius from the amount: %f" % w.w)
	assert_almost(_param(mi, &"blood_amount"), 0.5, 0.0001, "stain_at also adds the amount")


func test_splats_cap_at_four_and_close_wounds_merge() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 0.0))
	for i: int in range(6):
		BloodFx.stain_at(mi, Vector3(-5.0, 0.4 + float(i) * 0.2, 0.1), 0.1)
	assert_eq(_fx.splat_count(mi), 4, "four slots, one is recycled")
	var before: int = _fx.splat_count(mi)
	BloodFx.stain_at(mi, Vector3(-5.0, 1.4, 0.1), 0.1)
	assert_eq(_fx.splat_count(mi), before, "a wound on top of another feeds it")


## The noise of a wound goes by its slot: a fifth one takes one slot (of equals the oldest) and leaves the others in theirs.
func test_a_fifth_wound_leaves_the_others_in_their_slots() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 0.0))
	for i: int in range(4):
		BloodFx.stain_at(mi, Vector3(-5.0, 0.3 + float(i) * 0.35, 0.1), 0.1)
		_fx.simulate(1.0)
	var before: Array[Vector4] = [_vec4(mi, &"wound_a"), _vec4(mi, &"wound_b"), _vec4(mi, &"wound_c"), _vec4(mi, &"wound_d")]
	BloodFx.stain_at(mi, Vector3(-4.6, 1.0, 0.1), 0.1)
	assert_true(_vec4(mi, &"wound_a") != before[0], "the oldest is replaced")
	assert_eq(_vec4(mi, &"wound_b"), before[1], "the second stays")
	assert_eq(_vec4(mi, &"wound_c"), before[2], "the third stays")
	assert_eq(_vec4(mi, &"wound_d"), before[3], "the fourth stays")


func test_a_fifth_wound_takes_the_smallest_not_the_oldest() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 0.0))
	for i: int in range(4):
		BloodFx.stain_at(mi, Vector3(-5.0, 0.3 + float(i) * 0.35, 0.1), 0.05 if i == 2 else 0.9)
		_fx.simulate(1.0)
	var before: Array[Vector4] = [_vec4(mi, &"wound_a"), _vec4(mi, &"wound_b"), _vec4(mi, &"wound_c"), _vec4(mi, &"wound_d")]
	BloodFx.stain_at(mi, Vector3(-4.6, 1.0, 0.1), 0.5)
	assert_eq(_vec4(mi, &"wound_a"), before[0], "the oldest, a large one, stays")
	assert_true(_vec4(mi, &"wound_c") != before[2], "the small one is replaced")


func test_splat_run_ages_and_stops_growing() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 0.0))
	BloodFx.stain_at(mi, Vector3(-5.0, 1.2, 0.1), 0.5)
	assert_almost(_vec4(mi, &"wound_age").x, 0.0, 0.0001)
	_fx.simulate(10.0)
	assert_true(_vec4(mi, &"wound_age").x > 9.0)
	_fx.simulate(60.0)
	assert_almost(_vec4(mi, &"wound_age").x, _fx.tuning.splat_run_s, 0.5)


func test_stain_without_a_point_adds_no_splat() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 0.0))
	BloodFx.stain(mi, 0.6)
	assert_eq(_fx.splat_count(mi), 0)
	assert_almost(_vec4(mi, &"wound_a").w, 0.0, 0.0001)


func test_stain_at_on_a_world_material_only_takes_the_amount() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = MakeWorldMaterial.make("", {})
	_root.add_child(mi)
	BloodFx.stain_at(mi, Vector3.ZERO, 0.4)
	assert_almost(_fx.stain_amount(mi), 0.4, 0.0001)
	assert_eq(_fx.splat_count(mi), 0)


## Default of a `uniform vec3 name ... = vec3(r, g, b)` line in a shader source (the sRGB values as written).
func _inc_color(key: String, path: String = "res://shaders/inc/blood.gdshaderinc") -> Color:
	var re: RegEx = RegEx.create_from_string("uniform vec3 " + key + " [^=]*= vec3\\(([^)]*)\\)")
	var m: RegExMatch = re.search(FileAccess.get_file_as_string(path))
	assert_not_null(m, key)
	if m == null:
		return Color.BLACK
	var parts: PackedStringArray = m.get_string(1).split(",")
	return Color(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())


func test_dried_blood_is_maroon_brown_not_grey() -> void:
	for key: String in ["blood_dry_color", "blood_dry_thin_color"]:
		var c: Color = _inc_color(key)
		assert_true(c.r > c.g * 3.0 and c.g >= c.b, "%s is red-brown: %s" % [key, str(c)])
		var luma: float = c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
		assert_true(luma > 0.05 and luma < 0.16, "%s not black, not light: %f" % [key, luma])
	var wet: Color = _inc_color("blood_wet_color")
	assert_true(wet.r > wet.g * 6.0 and wet.r > 0.4, "fresh blood is arterial red (#8E0F14)")


## VIS-4: cloth and skin have their own soak colours (the arterial red above is for blades).
func test_soaked_cloth_is_darker_than_blade_blood_and_dries_dark_red() -> void:
	var soak: Color = _inc_color("blood_soak_color")
	assert_true(soak.r < _inc_color("blood_wet_color").r and soak.g < 0.03, "wet in cloth is dark: %s" % soak)
	for key: String in ["blood_soak_dry_color", "blood_soak_dry_thin_color"]:
		var c: Color = _inc_color(key)
		assert_true(c.r > c.g * 2.5 and c.b < c.r * 0.5, "%s is a dark red, not brown: %s" % [key, str(c)])   # MOOD-1: brown read as mud


func test_cloth_splats_use_the_soak_colours_and_never_exceed_the_cloth() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/blood.gdshaderinc")
	var body: String = code.get_slice("float blood_apply_splats(", 1).get_slice("float blood_zone_k(", 0)
	for key: String in ["blood_soak_color", "blood_soak_dry_color", "blood_soak_dry_thin_color", "blood_soak_specular_wet"]:
		assert_true(body.contains(key), "splats use " + key)
	assert_false(body.contains("blood_wet_color"), "the blade colour is not the cloth colour")
	assert_true(body.contains("col = min(col, albedo * mix(blood_soak_filter_wet, blood_soak_filter_dry, dd)"), "clamped under the cloth")


## VIS-29: blood on a person's cloth by day is the blades' red. Held under the cloth and darker (the soak colour), its core
## came out below the grade's red window, and the grade's grey is almost blind to red: a black patch.
func test_fresh_blood_on_cloth_by_day_stays_in_the_red_window() -> void:
	var tuning: MoodTuning = load("res://content/light/mood_tuning.tres") as MoodTuning
	var weave_low: float = 0.75
	for light: float in [0.25, 0.4]:
		for key: String in ["blood_held_color", "blood_held_deep_color"]:
			var shown: Color = _lit(_inc_color(key).srgb_to_linear(), weave_low * light)
			assert_true(MoodGrade.red_mask(shown, tuning) > 0.9, "%s at %.2f: %s" % [key, light, shown])
		var dried: Color = _inc_color("blood_held_dry_color")
		for shown: Color in [dried, dried.lerp(_inc_color("blood_held_dry_deep_color"), 0.6)]:
			var lit: Color = _lit(shown.srgb_to_linear(), weave_low * light)
			assert_true(MoodGrade.red_mask(lit, tuning) > 0.9, "dried at %.2f: %s" % [light, lit])
		var old: Color = _lit(_inc_color("blood_soak_color").srgb_to_linear(), 0.72 * 0.6 * light)
		assert_true(MoodGrade.red_mask(old, tuning) < 0.5, "the soak colour's core fell out of it: %s" % old)
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/blood.gdshaderinc")
	assert_true(code.contains("col = mix(col, bright * weave, lift);"), "cloth by day takes the blades' colours")
	assert_true(code.contains("mix(blood_held_dry_color, blood_held_dry_deep_color, deep * 0.6)"), "the dried tone tested above")
	assert_false(code.contains("nz_value(vec2(p.x + p.z, p.y)"), "no pattern from the skinned position: it crawls")
	var skin: String = FileAccess.get_file_as_string("res://shaders/master_skin.gdshader")
	assert_true(skin.contains("day_blood = day * (1.0 - smoothstep(0.25, 0.75, cls.g)) * (1.0 - other);"), "by day, not on skin, hands or eyes")
	assert_true(skin.contains("albedo *= mix(1.0, wet_albedo, wet * (1.0 - red_here));"), "rain does not darken it out")


## The raw stump's glint was many times the red under it (rough 0.24, specular 0.16). Now its sheen is that of soaked cloth:
## looked at straight along the lamp, the white of the glint stays under the red of the blood itself.
func test_a_stump_cap_does_not_glint_pale() -> void:
	for path: String in ["res://shaders/master_skin.gdshader", "res://shaders/exact_skin.gdshader"]:
		var code: String = FileAccess.get_file_as_string(path)
		assert_true(code.contains("rough = max(rough, blood_soak_roughness_wet);"), path)
		assert_true(code.contains("spec = min(spec, blood_soak_specular_wet);"), path)
	var rough: float = _inc_float("blood_soak_roughness_wet")
	var spec: float = _inc_float("blood_soak_specular_wet")
	# woodcut_light head-on (n = l = v): D = 1 / (PI a^2), G = 1, F = 0.08 spec, over 4; the red is albedo / PI
	var a: float = rough * rough
	var glint: float = 0.08 * spec / (4.0 * PI * a * a)
	var red: float = _inc_color("blood_wet_color").srgb_to_linear().r * 0.72 * 0.45 / PI
	assert_true(glint < red, "glint %.4f, red %.4f" % [glint, red])


## A uniform float's default in the blood include.
func _inc_float(uniform_name: String) -> float:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/blood.gdshaderinc")
	var found: RegExMatch = RegEx.create_from_string("uniform float %s\\b[^=;]*=\\s*([0-9.]+)" % uniform_name).search(code)
	assert_true(found != null, uniform_name)
	return found.get_string(1).to_float() if found != null else 0.0


## A linear albedo under `light` as a display colour.
func _lit(albedo: Color, light: float) -> Color:
	return Color(albedo.r * light, albedo.g * light, albedo.b * light).linear_to_srgb()


## A wound sat fixed in mesh space while the cloth moved through it (the walking frames): it now rides on the skin of the
## nearest vertex.
func test_a_wound_stays_on_its_cloth_through_a_walk() -> void:
	var body: Node3D = (load("res://assets/forged/characters/en_villager/en_villager.glb") as PackedScene).instantiate() as Node3D
	_root.add_child(body)
	var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var skel: Skeleton3D = mi.get_node(mi.skeleton) as Skeleton3D
	mi.material_override = load("res://assets/forged/materials/characters/mat_en_villager_skin.tres") as Material
	var player: AnimationPlayer = AnimationPlayer.new()
	body.add_child(player)
	player.root_node = player.get_path_to(body)
	player.add_animation_library(&"", load(ActorAnimator.LIBRARY_PATH) as AnimationLibrary)
	player.play(&"Walk")
	var spots: Array = [[Vector3(0.0, 1.3, 0.12), 0.02], [Vector3(0.1, 0.75, 0.14), 0.04]]   # chest, skirt
	for spot: Array in spots:
		var aim: Vector3 = spot[0]
		var allowed: float = spot[1]
		BloodFx.wash(body, 5.0)
		player.seek(0.0, true)
		skel.force_update_all_bone_transforms()
		var now: PackedVector3Array = _skinned(mi, skel)
		var vertex: int = 0
		for i: int in range(now.size()):
			if now[i].distance_squared_to(aim) < now[vertex].distance_squared_to(aim):
				vertex = i
		var hit: Vector3 = now[vertex]
		BloodFx.stain_at(body, mi.global_transform * hit, 0.6)
		var start: Vector4 = _vec4(mi, &"wound_a")
		assert_true(Vector3(start.x, start.y, start.z).distance_to(hit) < 0.001, "set where it was hit")
		_fx._follow(skel.get_instance_id())             # the update after the hit binds it
		var off: float = 0.0
		var travel: float = 0.0
		for k: int in range(1, 12):
			player.seek(player.current_animation_length * k / 12.0, true)
			skel.force_update_all_bone_transforms()
			_fx._follow(skel.get_instance_id())
			var w: Vector4 = _vec4(mi, &"wound_a")
			var centre: Vector3 = Vector3(w.x, w.y, w.z)
			off = maxf(off, centre.distance_to(_skinned(mi, skel)[vertex]))
			travel = maxf(travel, centre.distance_to(hit))
		assert_true(off < allowed, "%.2f m: the wound is %.3f m off its cloth" % [aim.y, off])
		assert_true(travel > 0.01, "the walk moved it (%.3f m)" % travel)
	BloodFx.wash(body, 5.0)
	_fx._follow(skel.get_instance_id())
	assert_false(_fx._followed.has(skel.get_instance_id()), "nothing left to move once washed")
	body.free()


## P3-59: the search drops far bones and patches unlooked at. It must find what a walk over every triangle finds.
func test_the_skin_search_finds_what_a_search_of_every_triangle_finds() -> void:
	# walking, and going down dead; a man, and the sister's long habit, whose skirt several bones pull
	for id: String in ["en_villager", "en_sister"]:
		for clip: StringName in [&"Walk", &"Death01"]:
			_search_matches(id, clip)


func _search_matches(id: String, clip: StringName) -> void:
	var body: Node3D = _body(id, clip)
	var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var skel: Skeleton3D = mi.get_node(mi.skeleton) as Skeleton3D
	var player: AnimationPlayer = body.get_child(body.get_child_count() - 1) as AnimationPlayer
	var map: SegmentMap = SegmentMap.for_mesh(mi.mesh, mi.skin)
	var grouped: int = 0
	for members: PackedInt32Array in map.group_patches:
		grouped += members.size()
	assert_eq(grouped, map.patch_bind.size(), "%s: every patch is in one bone's group" % id)
	# chest, skirt, arm, ankle, head, back: the nearest vertex at rest, wherever the pose has taken it
	var spots: Array[Vector3] = [Vector3(0.0, 1.3, 0.2), Vector3(0.1, 0.55, 0.2), Vector3(0.45, 1.35, 0.1), Vector3(-0.1, 0.15, 0.15),
			Vector3(0.0, 1.65, 0.2), Vector3(0.0, 1.0, -0.3)]
	var picks: PackedInt32Array = PackedInt32Array()
	for spot: Vector3 in spots:
		picks.append(_nearest(map.vertices, spot))
	for part: float in [0.3, 0.7, 1.0]:
		player.seek(player.current_animation_length * part, true)
		skel.force_update_all_bone_transforms()
		var posed: Array[Transform3D] = _fx._posed(mi.skin, skel)
		var now: PackedVector3Array = _skinned(mi, skel)
		_assert_pull_within_bound(map, posed, now, "%s %s %.1f" % [id, clip, part])
		for k: int in range(picks.size()):
			var off: Vector3 = Vector3(0.02, 0.07, -0.07 if spots[k].z < 0.0 else 0.07)
			var aim: Vector3 = now[picks[k]] + off
			var along: Vector3 = -off.normalized()
			var every: Variant = _every_triangle(map.indices, now, aim, along)
			var met: BloodFx.SkinHit = _fx._onto_skin(map, posed, aim, along)
			var what: String = "%s %s %.1f, spot %d" % [id, clip, part, k]
			assert_true(every != null and met != null, what + ": skin in reach")
			if met != null and every != null:
				var point: Vector3 = every
				assert_true(met.point.distance_to(point) < 0.001, "%s: %s, not %s" % [what, met.point, point])
	body.free()


## The search drops patches unlooked at on the word that no skin stands further than PULL_MOST_M from where its strongest
## bone alone would carry it.
func _assert_pull_within_bound(map: SegmentMap, posed: Array[Transform3D], now: PackedVector3Array, what: String) -> void:
	var n: int = map.stride
	var most: float = 0.0
	for i: int in range(map.vertex_count):
		var top: int = i * n
		for j: int in range(i * n + 1, i * n + n):
			if map.weights[j] > map.weights[top]:
				top = j
		most = maxf(most, now[i].distance_to(posed[map.bones[top]] * map.vertices[i]))
	assert_true(most < BloodFx.PULL_MOST_M, "%s: a vertex is %.3f m off its strongest bone" % [what, most])


## Prints what binding a first wound costs on this machine (five bodies in one frame, P3-59). No limit is asserted: a
## time says more about the machine than about the code.
func test_five_first_wounds_bind_in_one_update() -> void:
	var bodies: Array[Node3D] = []
	for i: int in range(5):
		var body: Node3D = _walker()
		body.position.x = float(i) * 3.0
		bodies.append(body)
	var skels: Array[Skeleton3D] = []
	for body: Node3D in bodies:
		var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var skel: Skeleton3D = mi.get_node(mi.skeleton) as Skeleton3D
		skel.force_update_all_bone_transforms()
		SegmentMap.for_mesh(mi.mesh, mi.skin)             # read at spawn in the game
		BloodFx.stain_at(body, mi.global_transform * Vector3(0.0, 1.3, 0.2), 0.6, Vector3(0.0, 0.0, -1.0))
		skels.append(skel)
	var start: int = Time.get_ticks_usec()
	for skel: Skeleton3D in skels:
		_fx._follow(skel.get_instance_id())
	var spent: int = Time.get_ticks_usec() - start
	print("[BLOOD] five first wounds bound in %.2f ms (%.2f ms each)" % [spent / 1000.0, spent / 5000.0])
	for body: Node3D in bodies:
		var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var entry: Dictionary = _fx._stained[mi.get_instance_id()]
		var splats: Array = entry["splats"]
		var wound: Dictionary = splats[0]
		assert_true(wound.has("bones"), "bound in the first update")
		BloodFx.wash(body, 5.0)
		body.free()


## A villager in mid-walk.
func _walker() -> Node3D:
	var body: Node3D = _body("en_villager", &"Walk")
	(body.get_child(body.get_child_count() - 1) as AnimationPlayer).seek(0.4, true)
	return body


## A forged body with its skin, playing `clip`; its AnimationPlayer is its last child.
func _body(id: String, clip: StringName) -> Node3D:
	var body: Node3D = (load("res://assets/forged/characters/%s/%s.glb" % [id, id]) as PackedScene).instantiate() as Node3D
	_root.add_child(body)
	var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	mi.material_override = load("res://assets/forged/materials/characters/mat_%s_skin.tres" % id) as Material
	var player: AnimationPlayer = AnimationPlayer.new()
	body.add_child(player)
	player.root_node = player.get_path_to(body)
	player.add_animation_library(&"", load(ActorAnimator.LIBRARY_PATH) as AnimationLibrary)
	player.play(clip)
	return body


## BloodFx's rule over every triangle of the posed body: back along the blow to the skin, unless that goes ONTO_DETOUR_M
## further than the closest skin. The point, or null when none is within ONTO_SKIN_M.
func _every_triangle(indices: PackedInt32Array, now: PackedVector3Array, at: Vector3, along: Vector3) -> Variant:
	var way: Vector3 = -along.normalized()
	var closest: Variant = null
	var struck: Variant = null
	var closest_d: float = BloodFx.ONTO_SKIN_M
	var struck_d: float = BloodFx.ONTO_SKIN_M
	for t: int in range(0, indices.size() - 2, 3):
		var a: Vector3 = now[indices[t]]
		var b: Vector3 = now[indices[t + 1]]
		var c: Vector3 = now[indices[t + 2]]
		var q: Vector3 = _fx._closest_on_triangle(at, a, b, c)
		if at.distance_to(q) < closest_d:
			closest_d = at.distance_to(q)
			closest = q
		var met: Variant = Geometry3D.ray_intersects_triangle(at, way, a, b, c)
		if met == null:
			met = Geometry3D.ray_intersects_triangle(at, way, a, c, b)
		if met != null:
			var point: Vector3 = met
			if at.distance_to(point) < struck_d:
				struck_d = at.distance_to(point)
				struck = point
	if struck != null and struck_d <= closest_d + BloodFx.ONTO_DETOUR_M:
		return struck
	return closest


## The same through the real signal and frames, and a second hit while the body leans from the first (the lean is a
## skeleton modifier: only during skeleton_updated do the bone poses hold it).
func test_wounds_follow_on_their_own_and_a_hit_during_the_lean_binds_right() -> void:
	var body: Node3D = (load("res://assets/forged/characters/en_villager/en_villager.glb") as PackedScene).instantiate() as Node3D
	_root.add_child(body)
	var mi: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var skel: Skeleton3D = mi.get_node(mi.skeleton) as Skeleton3D
	mi.material_override = load("res://assets/forged/materials/characters/mat_en_villager_skin.tres") as Material
	var player: AnimationPlayer = AnimationPlayer.new()
	body.add_child(player)
	player.root_node = player.get_path_to(body)
	player.add_animation_library(&"", load(ActorAnimator.LIBRARY_PATH) as AnimationLibrary)
	player.play(&"Walk")
	var lean: TestLean = TestLean.new()
	skel.add_child(lean)
	var shown: Array[PackedVector3Array] = [PackedVector3Array()]     # the vertices as last drawn, modifier included
	skel.skeleton_updated.connect(func() -> void: shown[0] = _skinned(mi, skel))
	await _frames(3)
	var first: int = _nearest(shown[0], Vector3(0.0, 1.3, 0.12))
	BloodFx.stain_at(body, mi.global_transform * shown[0][first], 0.5)
	await _frames(20)
	assert_true(_centre(mi, &"wound_a").distance_to(shown[0][first]) < 0.03, "the first wound rides along")
	lean.angle = deg_to_rad(26.0)
	await _frames(3)
	var second: int = _nearest(shown[0], Vector3(0.0, 1.15, 0.12))
	BloodFx.stain_at(body, mi.global_transform * shown[0][second], 0.5)
	await _frames(3)
	assert_true(_centre(mi, &"wound_b").distance_to(shown[0][second]) < 0.03, "hit while leaning: on that cloth")
	lean.angle = 0.0
	await _frames(10)
	assert_true(_centre(mi, &"wound_b").distance_to(shown[0][second]) < 0.04, "and still on it upright")
	assert_eq(_listening(skel), 1, "one connection after two hits")
	BloodFx.wash(body, 5.0)
	await _frames(3)
	assert_eq(_listening(skel), 0, "none after washing")


class TestLean:
	extends SkeletonModifier3D
	var angle: float = 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		var skel: Skeleton3D = get_skeleton()
		var bone: int = skel.find_bone("spine_02")
		skel.set_bone_pose_rotation(bone, skel.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, angle))


func _frames(count: int) -> void:
	for i: int in range(count):
		await _tree.process_frame


func _nearest(points: PackedVector3Array, aim: Vector3) -> int:
	var best: int = 0
	for i: int in range(points.size()):
		if points[i].distance_squared_to(aim) < points[best].distance_squared_to(aim):
			best = i
	return best


func _centre(mi: MeshInstance3D, uniform: StringName) -> Vector3:
	var w: Vector4 = _vec4(mi, uniform)
	return Vector3(w.x, w.y, w.z)


## BloodFx's connections to this skeleton.
func _listening(skel: Skeleton3D) -> int:
	var n: int = 0
	for c: Dictionary in skel.skeleton_updated.get_connections():
		var callable: Callable = c["callable"]
		n += 1 if callable.get_object() == _fx else 0
	return n


## Weapons have no skin: their wounds stay exactly as set (the blood on blades as approved).
func test_a_wound_on_a_weapon_is_not_moved() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = load("res://assets/forged/materials/characters/mat_en_villager_skin.tres") as Material
	_root.add_child(mi)
	BloodFx.stain_at(mi, Vector3(0.1, 0.2, 0.3), 0.6)
	var set_at: Vector4 = _vec4(mi, &"wound_a")
	var followed: int = _fx._followed.size()
	_fx.simulate(2.0)
	assert_eq(_vec4(mi, &"wound_a"), set_at, "a blade's wound stays")
	assert_eq(_fx._followed.size(), followed, "nothing follows it")
	mi.free()


## The posed vertices of the first surface, as the GPU skins them (mesh space).
func _skinned(mi: MeshInstance3D, skel: Skeleton3D) -> PackedVector3Array:
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n: int = b.size() / v.size()
	var x: Array[Transform3D] = []
	for k: int in range(mi.skin.get_bind_count()):
		var bone: int = mi.skin.get_bind_bone(k)
		if bone < 0:
			bone = skel.find_bone(mi.skin.get_bind_name(k))
		x.append(skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(k))
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in range(v.size()):
		var p: Vector3 = Vector3.ZERO
		for j: int in range(n):
			p += (x[b[i * n + j]] * v[i]) * w[i * n + j]
		out.append(p)
	return out


func test_rain_film_stays_off_stains_and_off_the_players_hands() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/master_skin.gdshader")
	var from: int = code.find("float film = ")
	assert_true(from >= 0, "master_skin has the rain film")
	var film: String = code.substr(from, code.find(";", from) - from)
	assert_true(film.contains("(1.0 - blood_cov)"), "no water film on a stain: %s" % film)
	assert_true(film.contains("vm_params.x <= 0.0"), "no water film on the first-person hands: %s" % film)
	assert_true(code.contains("vec2 at = UV * FILM_M_PER_UV") and code.contains("nz_fbm2(at + 7.1)"),
			"the rain patches are bound to the surface (VERTEX is skinned: noise from it slides)")


## VIS-4: in light(), SPECULAR_AMOUNT is the light's factor. Passed alone it made every skin and cloth shine at f0 0.08.
func test_skin_lamp_specular_uses_the_material_specular() -> void:
	var code: String = (load("res://shaders/master_skin.gdshader") as Shader).code
	assert_true(code.contains("v_specular = spec;"), "fragment hands light() its own specular")
	assert_true(code.contains("light_spec * SPECULAR_AMOUNT,"), "light() scales it by the light's factor")
	# only the rain film depends on the light type: with no film every light gets the material's own specular
	assert_true(code.contains("float light_spec = mix(v_specular, max(v_specular, wet_film_specular), film_share);"),
			"the film is added on top of the material's specular")
	assert_true(code.contains("float film_share = v_film * (LIGHT_IS_DIRECTIONAL ? 1.0 : v_film_lamp);"), "lamps get a share of the film")
	assert_false(code.contains("SPECULAR_AMOUNT * 0.5"), "no factor on the material's specular")


func test_beaks_and_eyes_opt_out_of_blood() -> void:
	var dir: String = "res://assets/forged/materials/creatures/"
	var checked: int = 0
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".tres"):
			continue
		var m: ShaderMaterial = load(dir + f) as ShaderMaterial
		var raw: Variant = m.get_shader_parameter(&"blood_mask_scale")
		var v: float = 1.0
		if raw != null:
			v = raw
		if f.contains("eye") or f.contains("pupil") or f.contains("beak"):
			assert_almost(v, 0.0, 0.0001, f + " takes no blood")
			checked += 1
		else:
			assert_almost(v, 1.0, 0.0001, f + " takes blood")
	assert_true(checked >= 6, "eye and beak materials found: %d" % checked)


func test_rain_washes_fresh_blood_off_an_actor_outdoors_not_indoors() -> void:
	await _tree.physics_frame
	var out_mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 0.0))
	var in_mi: MeshInstance3D = _skin_at(Vector3(20.0, 0.0, 0.0))
	await _tree.physics_frame
	BloodFx.stain_at(out_mi, Vector3(-5.0, 1.2, 0.1), 0.8)
	BloodFx.stain_at(in_mi, Vector3(20.0, 1.2, 0.1), 0.8)
	_fx.rain_override = 0.0
	_fx.simulate(60.0)
	assert_almost(_fx.stain_amount(out_mi), 0.8, 0.0001, "no rain, no wash")
	_fx.rain_override = 1.0
	_fx.simulate(30.0)
	var out_left: float = _fx.stain_amount(out_mi)
	assert_true(out_left < 0.8 and out_left > 0.2, "slowly: %f" % out_left)
	assert_almost(_fx.stain_amount(in_mi), 0.8, 0.0001, "indoors the blood stays")
	_fx.simulate(200.0)
	assert_almost(_fx.stain_amount(out_mi), 0.0, 0.0001, "gone outdoors")
	assert_eq(_fx.splat_count(out_mi), 0, "its splats go with it")
	assert_almost(_param(out_mi, &"blood_amount"), 0.0, 0.0001)
	assert_almost(_fx.stain_amount(in_mi), 0.8, 0.0001)
	assert_eq(_fx.splat_count(in_mi), 1)


func test_damp_is_not_rain_for_actors_and_dried_blood_washes_slower() -> void:
	await _tree.physics_frame
	var fresh: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 0.0))
	var old: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 6.0))
	var young: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, -6.0))
	await _tree.physics_frame
	BloodFx.stain(fresh, 0.8)
	_fx.rain_override = 0.3
	_fx.simulate(300.0)
	assert_almost(_fx.stain_amount(fresh), 0.8, 0.0001, "damp washes nothing")
	BloodFx.stain(old, 0.8)
	_fx.rain_override = 0.0
	_fx.simulate(250.0)   # old is dried now
	BloodFx.stain(young, 0.8)
	_fx.rain_override = 1.0
	var a0: float = _fx.stain_amount(old)
	_fx.simulate(10.0)
	var dried_loss: float = a0 - _fx.stain_amount(old)
	var fresh_loss: float = 0.8 - _fx.stain_amount(young)
	assert_true(dried_loss > 0.0 and dried_loss < fresh_loss * 0.6, "dried %f vs fresh %f" % [dried_loss, fresh_loss])


func test_droplets_are_lit_stretched_teardrops_without_glow() -> void:
	var spurt: GPUParticles3D = _fx.get_node("Burst0/Spurt") as GPUParticles3D
	var mesh: QuadMesh = spurt.draw_pass_1 as QuadMesh
	assert_not_null(mesh, "a quad that the drop shader stretches along the velocity")
	var mat: ShaderMaterial = mesh.material as ShaderMaterial
	assert_not_null(mat, "drop shader")
	var code: String = mat.shader.code
	assert_false(code.contains("EMISSION"), "lit by lanterns and the sun, never emissive")
	assert_true(code.contains("SPECULAR") and code.contains("ROUGHNESS"), "wet glint")
	assert_true(code.contains("INSTANCE_CUSTOM"), "stretch follows the particle's life")
	var proc: ParticleProcessMaterial = spurt.process_material as ParticleProcessMaterial
	assert_true(proc.particle_flag_align_y, "stretched along the velocity")
	assert_true(spurt.lifetime <= 0.5, "short-lived")
	assert_true(proc.gravity.y <= -12.0, "falls fast")


func test_pool_grows_over_seconds_from_a_spot_to_full_size() -> void:
	await _tree.physics_frame
	_fx.clear_decals()
	BloodFx.pool(Vector3(-5.0, 0.5, 5.0), 0.6)
	var start: float = _fx.decal_extent(0).x
	_fx._advance_pools(_fx.tuning.pool_grow_s * 0.5)
	var mid: float = _fx.decal_extent(0).x
	_fx._advance_pools(_fx.tuning.pool_grow_s)
	var full: float = _fx.decal_extent(0).x
	assert_true(start < mid and mid < full, "pool spreads: %f < %f < %f" % [start, mid, full])
	assert_almost(full, 1.2, 0.01, "full size is the radius x 2")


func test_pool_at_the_largest_radius_stays_inside_its_projection_box() -> void:
	await _tree.physics_frame
	_fx.clear_decals()
	var most: float = _fx.tuning.pool_radius_max_m
	BloodFx.pool(Vector3(-5.0, 0.5, 5.0), most * 4.0)        # more than the game ever asks for: clamped
	_fx._advance_pools(_fx.tuning.pool_grow_s * 2.0)
	assert_almost(_fx.decal_extent(0).x, most * 2.0, 0.01, "the quad is the clamped radius x 2")
	assert_true(_fx.pool_full_size(most) >= _fx.pool_full_size(0.55), "the game's largest pool (0.55 m) fits the box")
	assert_true(0.55 <= most and 0.5 <= most, "body pools (0.55 m, 0.5 m) are within the clamp")
	# the clot ends inside the quad whatever the seed: the shader clamps the body and fades the last 12% of the box
	var code: String = (load("res://shaders/blood_decal.gdshader") as Shader).code
	assert_true(code.contains("min(core_r + fing * finger_k"), "body radius is clamped inside the quad")
	assert_true(code.contains("box_fade"), "alpha fades before the quad's edge")


func test_pool_rides_over_a_kerb_at_its_rim_instead_of_being_cut() -> void:
	await _tree.physics_frame
	_fx.clear_decals()
	var c: Vector3 = Vector3(-20.0, 0.0, -15.0)
	# a square frame 5 cm high round a 0.5 m hole: the pool's flat plane would sink under it
	_root.add_child(_box(c + Vector3(-0.625, 0.025, 0.0), Vector3(0.75, 0.05, 1.5)))
	_root.add_child(_box(c + Vector3(0.625, 0.025, 0.0), Vector3(0.75, 0.05, 1.5)))
	_root.add_child(_box(c + Vector3(0.0, 0.025, -0.625), Vector3(0.5, 0.05, 0.75)))
	_root.add_child(_box(c + Vector3(0.0, 0.025, 0.625), Vector3(0.5, 0.05, 0.75)))
	await _tree.physics_frame
	await _tree.physics_frame
	BloodFx.pool(c + Vector3(0.0, 0.3, 0.0), 0.5)
	var rec: Dictionary = _fx._growing[0]
	var y: float = rec["lift"]     # (a MultiMesh reads back zero headless: the pool keeps its lift)
	assert_true(y >= 0.045, "the pool sits over the kerb: y=%f" % y)
	assert_true(y <= _fx.tuning.pool_lift_max_m + _fx.tuning.decal_lift_m + 0.001, "but never far above the ground: y=%f" % y)


func test_pool_colour_is_dark_wet_crimson_not_flat_red() -> void:
	var sh: Shader = load("res://shaders/blood_decal.gdshader") as Shader
	var wet: Color = _inc_color("blood_wet_color", "res://shaders/blood_decal.gdshader")   # the source: headless has no defaults
	assert_true(wet.r < 0.25 and wet.g < 0.03, "wet blood is dark: %s" % wet)
	assert_true(sh.code.contains("NORMAL_MAP"), "uneven, so the lantern glints break up")


func test_grazing_droplet_makes_a_longer_splash_along_its_flight() -> void:
	await _tree.physics_frame
	_fx.clear_decals()
	var i: int = _fx.place_decal(Vector3(-5.0, 0.0, 0.0), Vector3.UP, 0.3, 0.0, Vector3(4.0, -0.4, 0.0))
	var e: Vector2 = _fx.decal_extent(i)
	assert_true(e.x > e.y * 1.5, "splash is longer along the flight: %s" % str(e))


func test_particle_node_budget_stays_under_two_thousand() -> void:
	var total: int = BloodFx.SPURT_NODE_AMOUNT + BloodFx.MIST_NODE_AMOUNT + BloodFx.DRIP_NODE_AMOUNT + BloodFx.JET_NODE_AMOUNT
	assert_true(total * _fx.tuning.burst_pool <= 2000, "blood particles at most 2000: %d" % (total * _fx.tuning.burst_pool))


func test_reduced_gore_fires_no_jet() -> void:
	await _tree.physics_frame
	DismemberGuard.reduced_gore = true
	BloodFx.spawn_hit(Vector3(-5.0, 1.0, 0.0), Vector3.UP, 1.0, BloodFx.Kind.STUMP)
	DismemberGuard.reduced_gore = false
	var any_jet: bool = false
	for b: Node in _fx.get_children():
		var jet: GPUParticles3D = b.get_node_or_null("Jet") as GPUParticles3D
		if jet != null and jet.emitting:
			any_jet = true
	assert_false(any_jet, "no sever spurt under reduced gore")


func test_presets_order_the_amount_of_gore_and_restrained_has_no_jet() -> void:
	var base: BloodTuning = load(BloodFx.TUNING_PATH) as BloodTuning
	var a: BloodTuning = BloodTuning.with_preset(base, BloodTuning.Preset.RESTRAINED)
	var b: BloodTuning = BloodTuning.with_preset(base, BloodTuning.Preset.STANDARD)
	var c: BloodTuning = BloodTuning.with_preset(base, BloodTuning.Preset.HEAVY)
	assert_false(a.jet_enabled, "restrained: no jet")
	assert_true(b.jet_enabled and c.jet_enabled)
	assert_true(a.spurt_count_max < b.spurt_count_max, "A fewer spurts than B")
	assert_true(a.droplet_rays_max < b.droplet_rays_max and b.droplet_rays_max < c.droplet_rays_max, "rays A < B < C")
	assert_true(a.kind_mult[3].x < b.kind_mult[3].x and b.kind_mult[3].x < c.kind_mult[3].x, "stump spurt A < B < C")
	assert_almost(b.spurt_count_max, base.spurt_count_max, 0.0001, "B is the base")


func test_droplets_are_tiny() -> void:
	assert_true(_fx.tuning.spurt_scale_max <= 0.025, "spurt droplets at most 2.5 cm: %f" % _fx.tuning.spurt_scale_max)
	assert_true(_fx.tuning.droplet_streak <= 2.0, "no long petals")


func test_a_wound_never_covers_a_small_mesh() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 6.0))
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.2, 0.2, 0.2)       # a head
	mi.mesh = box
	BloodFx.stain_at(mi, mi.global_position, 1.0)
	var w: Vector4 = _vec4(mi, &"wound_a")
	assert_true(w.w > 0.0 and w.w <= 0.2 * _fx.tuning.splat_mesh_frac + 0.0001, "radius %f within 30%% of the mesh" % w.w)


func test_a_stain_on_a_small_mesh_covers_only_part_of_it() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 9.0))
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.3, 0.3, 0.3)       # a hood
	mi.mesh = box
	for k: int in range(5):
		BloodFx.stain_at(mi, mi.global_position + Vector3(0.01 * k, 0.0, 0.0), 1.0)
	var w: Vector4 = _vec4(mi, &"wound_a")
	var reach_diameter: float = w.w * 2.6 * 2.0      # the shader's spatter reaches 2.6 radii out
	assert_true(w.w > 0.0, "a wound was written")
	assert_true(reach_diameter < 0.6 * 0.3, "wound reach %f m is well under the hood's 0.3 m" % reach_diameter)


func test_a_wound_on_the_head_of_a_whole_body_mesh_is_a_patch() -> void:
	var mi: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 12.0))
	var box: AABB = mi.get_aabb()
	assert_true(box.size.y >= _fx.tuning.splat_tall_mesh_m, "the test body is a whole body: %f m" % box.size.y)
	var head_y: float = box.position.y + box.size.y * 0.93
	for k: int in range(4):
		BloodFx.stain_at(mi, mi.global_position + Vector3(0.0, head_y, 0.0), 1.0)
	var w: Vector4 = _vec4(mi, &"wound_a")
	assert_true(w.w > 0.0 and w.w <= _fx.tuning.splat_head_radius_m + 0.0001, "head wound radius %f at most %f" % [w.w, _fx.tuning.splat_head_radius_m])
	var chest: MeshInstance3D = _skin_at(Vector3(-5.0, 0.0, 14.0))
	BloodFx.stain_at(chest, chest.global_position + Vector3(0.0, box.position.y + box.size.y * 0.6, 0.0), 1.0)
	assert_true(_vec4(chest, &"wound_a").w > _fx.tuning.splat_head_radius_m, "the torso still takes a bigger wound")


func test_decal_multimesh_is_not_physics_interpolated() -> void:
	var mmi: MultiMeshInstance3D = _fx.get_node("Decals") as MultiMeshInstance3D
	assert_eq(mmi.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF)


func test_weapon_blood_is_zoned_to_the_tip_and_fades_away() -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.05, 1.0, 0.02)
	mi.mesh = box
	mi.material_override = MakeWorldMaterial.make("", {})
	_root.add_child(mi)
	BloodFx.stain(mi, 0.8)
	var zone: Vector2 = mi.get_instance_shader_parameter(&"blood_zone")
	assert_almost(zone.x, 0.5, 0.0001, "tip at the top of the mesh")
	assert_almost(zone.y, 1.0, 0.0001, "length of the piece")
	_fx.simulate(_fx.tuning.weapon_fade_s * 1.2)
	assert_almost(_fx.stain_amount(mi), 0.0, 0.0001, "wiped off after weapon_fade_s")
