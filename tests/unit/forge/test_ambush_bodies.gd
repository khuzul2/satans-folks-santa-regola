extends TestCase
## P2-E: the five night-ambush bodies share the en_villager skeleton, bone names and bone order (so every clip plays unchanged), carry
## architecture.md 6.4 in UV2, stay under the 4,000-triangle character budget, and keep their master_skin material. Shade and demon add a
## second, emissive material slot for the eyes (the torch flame of the brigands is one too); P3-E: 21 bodies, each type has its own clip set.

const IDS: Array[String] = ["en_struck", "en_struck_b", "en_struck_c", "en_elite_struck", "en_shade", "en_shade_b", "en_demon", "en_demon_b",
	"en_brigand", "en_brigand_b", "en_brigand_c", "en_elite_brigand", "en_revived", "en_revived_b", "en_revived_c", "en_elite_revived",
	"en_straw_man", "en_penitent", "en_cross_bearer", "en_sister", "en_thrall"]
## P3-E: bodies with a second, emissive slot (eyes, or the brigand torch flame)
const GLOW: Array[String] = ["en_shade", "en_shade_b", "en_demon", "en_demon_b"]      # P3-M: the brigand has no baked flame slot any more; its torch is the mounted one with real flame particles and a light
const CLIP_DIR: String = "res://assets/forged/characters/clips/"
const CLIP_SETS: Array[String] = ["struck", "shade", "demon", "brigand", "revived", "straw_man", "penitent", "cross_bearer", "sister", "thrall"]
const BODY_DIR: String = "res://assets/forged/characters/"
const LIB_PATH: String = "res://assets/forged/characters/humanoid_animations.res"
const TRIANGLE_BUDGET: int = 4000
const CUTS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, 3), Vector2i(0, 6), Vector2i(3, 4), Vector2i(4, 5), Vector2i(6, 7),
	Vector2i(7, 8), Vector2i(0, 2), Vector2i(2, 9), Vector2i(2, 11), Vector2i(9, 10), Vector2i(11, 12)]

var _holder: Node3D


func before_each() -> void:
	_holder = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_holder)


func after_each() -> void:
	_holder.queue_free()


func _body(id: String) -> Node3D:
	var node: Node3D = (load(BODY_DIR + id + "/" + id + ".glb") as PackedScene).instantiate() as Node3D
	_holder.add_child(node)
	return node


func _mesh(root: Node) -> MeshInstance3D:
	return root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _skeleton(root: Node) -> Skeleton3D:
	return root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func test_same_skeleton_as_villager() -> void:
	var ref: Skeleton3D = _skeleton(_body("en_villager"))
	for id: String in IDS:
		var sk: Skeleton3D = _skeleton(_body(id))
		assert_eq(sk.get_bone_count(), ref.get_bone_count(), id + ": bone count")
		var differing: int = 0
		for b: int in range(ref.get_bone_count()):
			if sk.get_bone_name(b) != ref.get_bone_name(b) or sk.get_bone_parent(b) != ref.get_bone_parent(b):
				differing += 1
		assert_eq(differing, 0, id + ": bone names, order and parents equal en_villager")


func test_uv2_segments_caps_and_budget() -> void:
	for id: String in IDS:
		var mi: MeshInstance3D = _mesh(_body(id))
		var tris: int = 0
		for s: int in range(mi.mesh.get_surface_count()):
			var idx: PackedInt32Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			tris += idx.size() / 3
		assert_true(tris <= TRIANGLE_BUDGET, "%s: %d triangles" % [id, tris])
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		assert_eq(uv2.size(), verts.size(), id + ": UV2 on every vertex of the body surface")
		var present: Dictionary[int, bool] = {}
		var pairs: Dictionary[Vector2i, bool] = {}
		var bad: int = 0
		for uv: Vector2 in uv2:
			var seg: int = int(floorf(uv.x * 16.0))
			if seg < 0 or seg > 12:
				bad += 1
				continue
			present[seg] = true
			if uv.y > 1.0:
				var partner: int = int(floorf((uv.y - 1.0) * 16.0))
				if partner < 0 or partner > 12 or partner == seg:
					bad += 1
				else:
					pairs[Vector2i(seg, partner)] = true
			elif uv.y < -0.001 or uv.y > 0.9001:
				bad += 1
		assert_eq(bad, 0, id + ": valid segment ids and wear or cap values")
		assert_eq(present.size(), 13, id + ": all 13 segments present")
		for cut: Vector2i in CUTS:
			assert_true(pairs.has(cut) and pairs.has(Vector2i(cut.y, cut.x)), "%s: both caps of cut %s" % [id, str(cut)])


func test_materials() -> void:
	for id: String in IDS:
		var mi: MeshInstance3D = _mesh(_body(id))
		var skin: ShaderMaterial = mi.mesh.surface_get_material(0) as ShaderMaterial
		assert_not_null(skin, id + ": surface 0 is the master_skin material")
		if skin != null:
			assert_eq(skin.shader.resource_path, "res://shaders/master_skin.gdshader", id + ": master_skin")
			assert_not_null(skin.get_shader_parameter(&"albedo_tex"), id + ": baked albedo")
		if id in GLOW:
			assert_eq(mi.mesh.get_surface_count(), 2, id + ": body and eyes")
			var eyes: StandardMaterial3D = mi.mesh.surface_get_material(1) as StandardMaterial3D
			assert_not_null(eyes, id + ": eye material")
			if eyes != null:
				assert_true(eyes.emission_enabled and eyes.emission.r > 0.9, id + ": hot emission")
		else:
			assert_eq(mi.mesh.get_surface_count(), 1, id + ": one surface")


func test_demon_is_bigger() -> void:
	var arm: Node3D = _body("en_demon").get_node_or_null("Armature") as Node3D
	assert_not_null(arm, "Armature node")
	if arm != null:
		assert_true(arm.scale.y > 1.25 and absf(arm.scale.x - arm.scale.y) < 0.001, "demon is a uniformly scaled big body (Jolt hit zones cannot take a skewed scale): " + str(arm.scale))
	var man: Node3D = _body("en_struck").get_node_or_null("Armature") as Node3D
	assert_true(man != null and absf(man.scale.x - 1.0) < 0.2, "a plain man stays near 1.0")


func test_type_clip_sets_play_on_every_body() -> void:
	var root: Node3D = _body("en_struck")
	var skel: Skeleton3D = _skeleton(root)
	for set_name: String in CLIP_SETS:
		var lib: AnimationLibrary = load(CLIP_DIR + set_name + "_clips.res") as AnimationLibrary
		assert_not_null(lib, set_name + ": clip library")
		if lib == null:
			continue
		assert_true(lib.get_animation_list().size() >= 5, set_name + ": at least idle, walk, attack, hit, death")
		var unresolved: int = 0
		for clip: StringName in lib.get_animation_list():
			var anim: Animation = lib.get_animation(clip)
			for t: int in range(anim.get_track_count()):
				var path: String = String(anim.track_get_path(t))
				if skel.find_bone(path.get_slice(":", 1)) < 0:
					unresolved += 1
		assert_eq(unresolved, 0, set_name + ": every track resolves to a bone")


func test_library_plays_on_ambush_bodies() -> void:
	var lib: AnimationLibrary = load(LIB_PATH) as AnimationLibrary
	assert_not_null(lib, "humanoid_animations.res")
	for id: String in IDS:
		var root: Node3D = _body(id)
		var skel: Skeleton3D = _skeleton(root)
		var unresolved: int = 0
		for clip: StringName in lib.get_animation_list():
			var anim: Animation = lib.get_animation(clip)
			for t: int in range(anim.get_track_count()):
				var path: String = String(anim.track_get_path(t))
				var node: Node = root.get_node_or_null(NodePath(path.get_slice(":", 0)))
				if node != skel or skel.find_bone(path.get_slice(":", 1)) < 0:
					unresolved += 1
		assert_eq(unresolved, 0, id + ": every track of every clip resolves to a bone")
