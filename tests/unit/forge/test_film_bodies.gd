extends TestCase
## The film bodies: people made in tools/forge/film/ and tools/forge/people/, so with no recipe in content_src/characters (every
## such folder is found by itself). The recipe bodies' tests (test_faces, test_hair) skip them; this one holds them and their light siblings to the same contract as the game needs:
## one surface (lit eyes are a second) on en_villager's skeleton, whole weights, the thirteen segments with their stump caps, a budget, eyes that
## stay in the head, a material and the gear list of the light body.

const BODY_DIR: String = "res://assets/forged/characters/"
const RECIPE_DIR: String = "res://content_src/characters/"
const PEOPLE_DIR: String = "res://tools/forge/people/recipes/"
const RIG: String = "en_villager"
## Bodies with the library skeleton's bone lengths too. The others (tools/forge/people) keep its names, order and rest
## rotations but have their own lengths.
const LIBRARY_LENGTHS: Array[String] = ["en_villager_film"]
## Carried in the arms: no skeleton, never cut.
const CARRIED: Array[String] = ["en_infant"]
const CARRIED_TRIANGLES: int = 16000
const DETAILED_TRIANGLES: int = 82000        # a cape, hood or armour over the clothes, and 2,000 for teeth and tongue; most have about 60,000
const LIGHT_TRIANGLES: int = 16000
const REST_M: float = 0.001                  # also the tolerance of a basis column
const WEIGHT_OFF: float = 0.01
const HEAD_SEGMENT: int = 1
## The eyeballs' own rectangle of the atlas, above the hair strips (tools/forge/film/hair.py: a disc of radius 0.047 about
## u 0.935, v 0.945 in Blender; the mesh counts v from the top).
const EYE_UV: Rect2 = Rect2(0.887, 0.007, 0.096, 0.096)
const BLIND_UV: Rect2 = Rect2(0.856, 0.039, 0.031, 0.031)   # a clouded eye (tools/forge/people/strips.py, BLIND)
const HEAD_MIN: float = 0.99
## every cut of art-direction.md 5.3 as (segment, partner), as test_segment_bodies.gd
const CUTS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, 3), Vector2i(0, 6), Vector2i(3, 4), Vector2i(4, 5), Vector2i(6, 7),
	Vector2i(7, 8), Vector2i(0, 2), Vector2i(2, 9), Vector2i(2, 11), Vector2i(9, 10), Vector2i(11, 12)]

var _roots: Array[Node] = []


func after_each() -> void:
	for root: Node in _roots:
		root.free()
	_roots.clear()


func _on_an_eye(at: Vector2) -> bool:
	return EYE_UV.has_point(at) or BLIND_UV.has_point(at)


func _ids() -> Array[String]:
	var out: Array[String] = []
	for d: String in DirAccess.get_directories_at(BODY_DIR):
		if d.begins_with("en_") and ResourceLoader.exists(BODY_DIR + d + "/" + d + ".glb") \
				and not FileAccess.file_exists(RECIPE_DIR + d + ".json") and not CARRIED.has(d):
			out.append(d)
	assert_true(out.size() >= 1, "%d film bodies" % out.size())
	return out


func _body(path: String) -> MeshInstance3D:
	var root: Node = (load(path) as PackedScene).instantiate()
	_roots.append(root)
	return root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _skeleton(body: MeshInstance3D) -> Skeleton3D:
	return body.get_parent() as Skeleton3D


func _near_basis(a: Basis, b: Basis) -> bool:
	return a.x.distance_to(b.x) <= REST_M and a.y.distance_to(b.y) <= REST_M and a.z.distance_to(b.z) <= REST_M


func _near_transform(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) <= REST_M and _near_basis(a.basis, b.basis)


func _check_rig(body: MeshInstance3D, rig: Skeleton3D, lengths: bool, label: String) -> void:
	var skel: Skeleton3D = _skeleton(body)
	assert_eq(skel.get_bone_count(), rig.get_bone_count(), label + ": bone count")
	assert_eq(skel.get_bone_count(), 65, label + ": 65 bones")
	var off: PackedStringArray = PackedStringArray()
	for i: int in range(mini(skel.get_bone_count(), rig.get_bone_count())):
		var rest: Transform3D = skel.get_bone_rest(i)
		var like: Transform3D = rig.get_bone_rest(i)
		var same: bool = _near_transform(rest, like) if lengths else _near_basis(rest.basis, like.basis)
		if skel.get_bone_name(i) != rig.get_bone_name(i) or not same:
			off.append(skel.get_bone_name(i))
	assert_eq(off.size(), 0, "%s: bones unlike %s's: %s" % [label, RIG, off])


## What the recipe of a body from tools/forge/people says of its eyes.
func _eyes_of(id: String) -> Dictionary:
	var path: String = PEOPLE_DIR + id + ".json"
	if not FileAccess.file_exists(path):
		return {}
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	return recipe["eyes"] if recipe.has("eyes") else {}


func _check_mesh(id: String, body: MeshInstance3D, budget: int, label: String) -> void:
	var lit: bool = _eyes_of(id).get("lit", false)          # a shade: its glow is a surface of its own (tools/forge/people/lit_eyes.py)
	assert_eq(body.mesh.get_surface_count(), 2 if lit else 1, label + ": surfaces")
	if lit and body.mesh.get_surface_count() == 2:
		assert_true(body.mesh.surface_get_material(1).resource_name.ends_with("_eyes"), label + ": the second surface is its lit eyes")
	assert_not_null(body.mesh.surface_get_material(0), label + ": a material")
	var a: Array = body.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	assert_true(idx.size() / 3 <= budget, "%s: %d triangles, budget %d" % [label, idx.size() / 3, budget])
	var stride: int = bones.size() / pos.size()
	var head: Array[bool] = []                  # per bind: is it the Head bone
	for i: int in range(body.skin.get_bind_count()):
		var bone: String = body.skin.get_bind_name(i)
		if bone.is_empty():
			bone = _skeleton(body).get_bone_name(body.skin.get_bind_bone(i))
		head.append(bone == "Head")
	var unweighted: int = 0
	var head_w: PackedFloat32Array = PackedFloat32Array()
	head_w.resize(pos.size())
	var present: Dictionary[int, bool] = {}
	var pairs: Dictionary[Vector2i, bool] = {}
	for v: int in range(pos.size()):
		var sum: float = 0.0
		for j: int in range(v * stride, (v + 1) * stride):
			sum += weights[j]
			head_w[v] += weights[j] if head[bones[j]] else 0.0
		unweighted += 1 if absf(sum - 1.0) > WEIGHT_OFF else 0
		var seg: int = int(floorf(uv2[v].x * 16.0))
		present[seg] = true
		if uv2[v].y > 1.0:
			pairs[Vector2i(seg, int(floorf((uv2[v].y - 1.0) * 16.0)))] = true
	assert_eq(unweighted, 0, label + ": vertices whose weights do not sum to 1")
	if not id.contains("child"):        # children are never cut, and what their clothes hide is left out
		for seg: int in range(13):
			assert_true(present.has(seg), "%s: segment %d present" % [label, seg])
		assert_eq(present.size(), 13, label + ": no other segment")
		for cut: Vector2i in CUTS:
			assert_true(pairs.has(cut), "%s: cap of %d facing %d" % [label, cut.x, cut.y])
			assert_true(pairs.has(Vector2i(cut.y, cut.x)), "%s: cap of %d facing %d" % [label, cut.y, cut.x])
		assert_eq(pairs.size(), CUTS.size() * 2, label + ": no cap without a partner")
	var eyes: Array[int] = [0, 0]
	var loose: int = 0
	for t: int in range(0, idx.size(), 3):
		if not (_on_an_eye(uv[idx[t]]) and _on_an_eye(uv[idx[t + 1]]) and _on_an_eye(uv[idx[t + 2]])):
			continue
		eyes[0 if pos[idx[t]].x > 0.0 else 1] += 1
		for k: int in range(3):
			var v: int = idx[t + k]
			loose += 1 if head_w[v] < HEAD_MIN or int(floorf(uv2[v].x * 16.0)) != HEAD_SEGMENT else 0
	var only: Variant = _eyes_of(id).get("only")           # a sack or a skull hides one eye or both
	if only == null:
		assert_true(eyes[0] > 0 and eyes[1] > 0, "%s: triangles of both eyes (%s)" % [label, eyes])
	assert_eq(loose, 0, label + ": eye corners not of the head segment and the Head bone alone")


func test_film_bodies_and_their_light_siblings() -> void:
	var rig: Skeleton3D = _skeleton(_body(BODY_DIR + RIG + "/" + RIG + ".glb"))
	for id: String in _ids():
		var light_path: String = BODY_DIR + id + "/" + id + "_light.glb"
		assert_true(ResourceLoader.exists(light_path), id + ": has a light sibling")
		if not ResourceLoader.exists(light_path):
			continue
		var detailed: MeshInstance3D = _body(BODY_DIR + id + "/" + id + ".glb")
		var light: MeshInstance3D = _body(light_path)
		_check_rig(detailed, rig, LIBRARY_LENGTHS.has(id), id)
		_check_rig(light, rig, LIBRARY_LENGTHS.has(id), id + " light")
		_check_mesh(id, detailed, DETAILED_TRIANGLES, id)
		_check_mesh(id, light, LIGHT_TRIANGLES, id + " light")
		var skin: Skin = detailed.skin
		assert_eq(light.skin.get_bind_count(), skin.get_bind_count(), id + ": as many binds in both")
		var off: int = 0
		for i: int in range(mini(skin.get_bind_count(), light.skin.get_bind_count())):
			off += 1 if skin.get_bind_name(i) != light.skin.get_bind_name(i) or skin.get_bind_bone(i) != light.skin.get_bind_bone(i) \
					or not _near_transform(skin.get_bind_pose(i), light.skin.get_bind_pose(i)) else 0
		assert_eq(off, 0, id + ": binds that differ between the two")


## The shapes a face has by `"moving_face"` in a recipe of tools/forge/people (its own or that of the person it is `like`), as KINDS in face.py.
func _moving_face(id: String, detailed: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	var path: String = PEOPLE_DIR + id + ".json"
	if not FileAccess.file_exists(path):
		return out
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not recipe.has("moving_face"):
		return _moving_face(str(recipe["like"]), detailed) if recipe.has("like") else out
	match recipe["moving_face"]:
		true, "speaks":
			out.append_array([&"fear", &"pain", &"scream", &"blink"])
			if detailed:
				out.append_array(FaceMoves.SPEECH)
		"fights":
			out.append_array([&"fear", &"pain", &"scream", &"blink", &"snarl"])
		"dead":
			out.append_array([&"pain", &"scream", &"snarl"])
	return out


## A body that is exported again without the step face.py stands there with a still face, and nothing else tells.
func test_faces_that_move() -> void:
	var found: int = 0
	for id: String in _ids():
		if _moving_face(id, true).is_empty():
			continue
		found += 1
		for end: String in ["", "_light"]:
			var mesh: ArrayMesh = _body(BODY_DIR + id + "/" + id + end + ".glb").mesh as ArrayMesh
			var names: Array[StringName] = []
			for i: int in range(mesh.get_blend_shape_count()):
				names.append(mesh.get_blend_shape_name(i))
			for move: StringName in _moving_face(id, end.is_empty()):
				assert_true(names.has(move), "%s: the shape %s (tools/forge/people/face.py)" % [id + end, move])
	assert_true(found >= 40, "%d faces that move" % found)


func test_carried_bodies() -> void:
	for id: String in CARRIED:
		for end: String in ["", "_light"]:
			var path: String = BODY_DIR + id + "/" + id + end + ".glb"
			assert_true(ResourceLoader.exists(path), path)
			if not ResourceLoader.exists(path):
				continue
			var body: MeshInstance3D = _body(path)
			var idx: PackedInt32Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
			assert_eq(body.mesh.get_surface_count(), 1, id + end + ": one surface")
			assert_true(idx.size() / 3 <= CARRIED_TRIANGLES, "%s: %d triangles" % [id + end, idx.size() / 3])
			assert_null(body.skin, id + end + ": moves with the arms that hold it")


## The rigid pieces that take no wounds are listed per body in ExactCuts.gear_tris, for the mesh that is cut.
func test_the_light_body_lists_its_gear() -> void:
	for id: String in _ids():
		var body: MeshInstance3D = _body(BODY_DIR + id + "/" + id + "_light.glb")
		var name: StringName = MeshSlicer.body_name(body.mesh)
		var gear: Dictionary[StringName, PackedInt32Array] = ExactCuts.tuning().gear_tris
		assert_true(gear.has(name), "%s has no gear entry in ExactCuts.gear_tris" % name)
		if not gear.has(name):
			continue
		var src: MeshSlicer.Source = MeshSlicer.read(MeshSlicer.with_rest(body.mesh))
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(src.comp_kind.size())
		for t: int in range(src.tri_comp.size()):
			counts[src.tri_comp[t]] += 1
		for want: int in gear[name]:
			assert_true(counts.has(want), "%s: no piece of %d triangles: rebuilt? check ExactCuts.gear_tris" % [name, want])


## The film shaders are written from the ordinary ones (tools/forge/film/make_shaders.py). A change there that nobody carried over
## had left the film brigands' plates without their iron: only the three lines that the script replaces may be missing.
func test_the_film_shaders_follow_their_sources() -> void:
	for pair: Array in [["master_skin", "film_skin"], ["exact_skin", "film_exact_skin"]]:
		var film: Dictionary[String, bool] = {}
		for line: String in FileAccess.get_file_as_string("res://shaders/%s.gdshader" % pair[1]).split("\n"):
			film[line.strip_edges()] = true
		var missing: Array[String] = []
		for line: String in FileAccess.get_file_as_string("res://shaders/%s.gdshader" % pair[0]).split("\n"):
			var code: String = line.strip_edges()
			if code != "" and not code.begins_with("//") and not film.has(code):
				missing.append(code)
		assert_eq(missing.size(), 3, "%s: run tools/forge/film/make_shaders.py, missing %s" % [pair[1], str(missing)])
