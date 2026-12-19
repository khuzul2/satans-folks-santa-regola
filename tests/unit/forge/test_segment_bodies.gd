extends TestCase
## M1-06 / M2-C: segmented bodies carry architecture.md 6.4 in UV2 (every vertex a segment 0..12 or a cap with a real
## partner), stay inside the 4,000-triangle villager budget and keep the 65-bone skeleton; the shared animation library
## plays on them (every track resolves to a bone) and carries the pose clips and marker tracks.

const BODIES: Array[String] = ["en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b", "en_watchman"]
const BODY_DIR: String = "res://assets/forged/characters/"
const LIB_PATH: String = "res://assets/forged/characters/humanoid_animations.res"
const TRIANGLE_BUDGET: int = 4000
const BONES: int = 65
## every cut of art-direction.md 5.3 as (segment, partner)
const CUTS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, 3), Vector2i(0, 6), Vector2i(3, 4), Vector2i(4, 5), Vector2i(6, 7),
	Vector2i(7, 8), Vector2i(0, 2), Vector2i(2, 9), Vector2i(2, 11), Vector2i(9, 10), Vector2i(11, 12)]
const POSE_CLIPS: Array[String] = ["Bow_Draw", "Bow_Release", "Crossbow_Aim", "Crossbow_Crank_1", "Crossbow_Crank_2",
	"Crossbow_Crank_3", "Crossbow_Crank_4", "Pole_Thrust", "Cower", "Kneel_Pray"]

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


func test_uv2_segments_and_caps() -> void:
	for id: String in BODIES:
		var mi: MeshInstance3D = _mesh(_body(id))
		var mesh: Mesh = mi.mesh
		assert_eq(mesh.get_surface_count(), 1, id + ": one surface")
		var arrays: Array = mesh.surface_get_arrays(0)
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		assert_eq(uv2.size(), verts.size(), id + ": UV2 on every vertex")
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
		assert_eq(bad, 0, id + ": every vertex has a valid segment id and wear or cap value")
		assert_eq(present.size(), 13, id + ": all 13 segments present")
		for cut: Vector2i in CUTS:
			assert_true(pairs.has(cut), "%s: cap of %d facing %d" % [id, cut.x, cut.y])
			assert_true(pairs.has(Vector2i(cut.y, cut.x)), "%s: cap of %d facing %d" % [id, cut.y, cut.x])
		assert_eq(pairs.size(), CUTS.size() * 2, id + ": no cap without a partner")


## M2-J: garments carry the segment of the body region they hang from: the skirt, belt and panels are pelvis (2) although they hang
## below the hip cut, hood capes and wimple lappets are head (1) although they lie on the shoulders, so severing hides them with the body.
func test_garment_extras_carry_body_segment_ids() -> void:
	for id: String in BODIES:
		var mi: MeshInstance3D = _mesh(_body(id))
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var skirt: int = 0
		var below_neck_head: int = 0
		var hidden_with_pelvis: int = 0
		for i: int in range(verts.size()):
			var seg: int = int(floorf(uv2[i].x * 16.0))
			var is_cap: bool = uv2[i].y > 1.0
			if is_cap:
				continue
			if seg == 2 and verts[i].y < 0.80:
				skirt += 1
				if SkinTestBody.is_hidden(uv2[i], SkinTestBody.segment_bit(2), 0):
					hidden_with_pelvis += 1
			if seg == 1 and verts[i].y < 1.50:
				below_neck_head += 1
		assert_true(skirt > 40, "%s: skirt vertices below the hip cut belong to the pelvis (%d)" % [id, skirt])
		assert_eq(hidden_with_pelvis, skirt, id + ": severing the pelvis hides every skirt vertex")
		if id in ["en_villager_b", "en_villager_f", "en_watchman"]:       # hood cape and wimple lappet
			assert_true(below_neck_head > 10, "%s: cape or lappet on the shoulders belongs to the head (%d)" % [id, below_neck_head])


func test_budget_and_skeleton() -> void:
	for id: String in BODIES:
		var root: Node3D = _body(id)
		var mi: MeshInstance3D = _mesh(root)
		var idx: PackedInt32Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		assert_true(idx.size() / 3 <= TRIANGLE_BUDGET, "%s: %d triangles" % [id, idx.size() / 3])
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		assert_eq(skel.get_bone_count(), BONES, id + ": 65 bones")
		assert_eq(skel.get_bone_name(5), "neck_01", id + ": library bone order")
		assert_eq(skel.get_bone_name(6), "Head", id + ": library bone order")
		assert_not_null(mi.mesh.surface_get_material(0), id + ": one plain material slot")


func test_library_plays_on_bodies() -> void:
	var lib: AnimationLibrary = load(LIB_PATH) as AnimationLibrary
	assert_not_null(lib, "humanoid_animations.res")
	assert_true(lib.get_animation_list().size() >= 95, "85 library clips plus the pose clips")
	for clip: String in POSE_CLIPS:
		assert_true(lib.has_animation(clip), "pose clip " + clip)
	for clip: String in ["Walk", "Jog_Fwd", "Sprint"]:
		var markers: PackedStringArray = lib.get_animation(clip).get_marker_names()
		assert_true(markers.has("footstep_l") and markers.has("footstep_r"), clip + " has footstep markers")
	assert_true(lib.get_animation("Sword_Attack").get_marker_names().has("hit_start"), "attack hit window")
	for id: String in BODIES:
		var root: Node3D = _body(id)
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var unresolved: int = 0
		for clip: StringName in lib.get_animation_list():
			var anim: Animation = lib.get_animation(clip)
			for t: int in range(anim.get_track_count()):
				var path: String = String(anim.track_get_path(t))
				var node: Node = root.get_node_or_null(NodePath(path.get_slice(":", 0)))
				if node != skel or skel.find_bone(path.get_slice(":", 1)) < 0:
					unresolved += 1
		assert_eq(unresolved, 0, id + ": every track of every clip resolves to a bone")
