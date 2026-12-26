extends TestCase
## VIS-11: the modelled eyes of the forged people (tools/forge/face_forms.py). Every eyeball is a loose piece of 42 vertices on a sphere. It must follow
## the Head bone alone (or it slides out of its socket when the neck bends), belong to the head segment (or it stays behind when the head is cut off)
## and own its part of the texture (or an iris appears on an apron).

const BODY_DIR: String = "res://assets/forged/characters/"
const RECIPE_DIR: String = "res://content_src/characters/"       # bodies without one (film) are test_film_bodies.gd's
## Shades and demons have glowing slits instead of eyeballs.
const SLIT_EYES: Array[String] = ["en_shade", "en_shade_b", "en_demon", "en_demon_b"]
const HEAD_SEGMENT: int = 1
const BALL_VERTS: int = 42
const MIN_R: float = 0.008
const MAX_R: float = 0.03
const FIT_M: float = 0.0015
const FAR_M: float = 0.12                # the head around the eye may touch its rectangle; cloth and limbs may not
const UV_INSET: float = 0.0003
## The faces the owner approved, measured by tools/forge/approved_faces.py. Write it anew only after a new approval.
const APPROVED: String = "res://tests/unit/forge/approved_faces.json"
const FACE_M: float = 0.001
const BLUNT_FINGERS: Array[String] = ["en_brigand", "en_brigand_b", "en_brigand_c", "en_elite_brigand", "en_villager", "en_villager_b", "en_villager_c", "en_villager_f", "en_villager_f_b"]
const HAND_SEGMENTS: Array[int] = [5, 8]
const FINGER_M: float = 0.001
const TRIS_OFF: int = 2                  # the cut at the neck or wrist may split a triangle differently
const STRIP_V: float = 0.21              # the skin lies below this part of the texture, hair, hats and eyeballs in it
const NOSE_X: float = 0.02


func _ids() -> Array[String]:
	var out: Array[String] = []
	for d: String in DirAccess.get_directories_at(BODY_DIR):
		if d.begins_with("en_") and ResourceLoader.exists(BODY_DIR + d + "/" + d + ".glb") \
				and FileAccess.file_exists(RECIPE_DIR + d + ".json"):      # film bodies: test_film_bodies.gd
			out.append(d)
	return out


func _root_of(par: PackedInt32Array, v: int) -> int:
	while par[v] != v:
		v = par[v]
	return v


## Loose pieces of the mesh with the vertex count of an eyeball.
func _pieces(count: int, idx: PackedInt32Array) -> Array[PackedInt32Array]:
	var par: PackedInt32Array = PackedInt32Array(range(count))
	for t: int in range(0, idx.size(), 3):
		var a: int = _root_of(par, idx[t])
		for k: int in [1, 2]:
			var b: int = _root_of(par, idx[t + k])
			par[maxi(a, b)] = mini(a, b)
			a = mini(a, b)
	var groups: Dictionary[int, PackedInt32Array] = {}
	for v: int in range(count):
		var r: int = _root_of(par, v)
		var g: PackedInt32Array = groups.get(r, PackedInt32Array())
		g.append(v)
		groups[r] = g
	var out: Array[PackedInt32Array] = []
	for r: int in groups:
		if groups[r].size() == BALL_VERTS:
			out.append(groups[r])
	return out


## Centre and radius of the sphere through the piece, radius 0 when it is not an eyeball.
func _sphere(pos: PackedVector3Array, piece: PackedInt32Array) -> Vector4:
	var p0: Vector3 = pos[piece[0]]
	var best: Basis = Basis()
	var best_det: float = 0.0
	var picks: Array[int] = [piece.size() / 4, piece.size() / 3, piece.size() / 2, piece.size() * 2 / 3, piece.size() - 1]
	for i: int in range(picks.size()):
		for j: int in range(i + 1, picks.size()):
			for k: int in range(j + 1, picks.size()):
				var m: Basis = Basis(pos[piece[picks[i]]] - p0, pos[piece[picks[j]]] - p0, pos[piece[picks[k]]] - p0)
				if absf(m.determinant()) > absf(best_det):
					best = m
					best_det = m.determinant()
	if absf(best_det) < 1e-9:
		return Vector4.ZERO
	var half: Vector3 = Vector3(best.x.length_squared(), best.y.length_squared(), best.z.length_squared()) * 0.5
	var c: Vector3 = best.transposed().inverse() * half
	var r: float = c.length()
	if r < MIN_R or r > MAX_R:
		return Vector4.ZERO
	for v: int in piece:
		if absf(pos[v].distance_to(p0 + c) - r) > FIT_M:
			return Vector4.ZERO
	return Vector4(p0.x + c.x, p0.y + c.y, p0.z + c.z, r)


func test_eyes_follow_the_head_and_own_their_texture() -> void:
	var ids: Array[String] = _ids()
	assert_true(ids.size() >= 27, "%d bodies" % ids.size())
	for id: String in ids:
		var root: Node = (load(BODY_DIR + id + "/" + id + ".glb") as PackedScene).instantiate()
		var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var a: Array = mi.mesh.surface_get_arrays(0)
		var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var stride: int = bones.size() / pos.size()
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var eyes: int = 0
		for piece: PackedInt32Array in _pieces(pos.size(), idx):
			var ball: Vector4 = _sphere(pos, piece)
			if ball.w == 0.0:
				continue
			eyes += 1
			var loose: int = 0
			var off_head: int = 0
			var rect: Rect2 = Rect2(uv[piece[0]], Vector2.ZERO)
			for v: int in piece:
				rect = rect.expand(uv[v])
				var head_w: float = 0.0
				for j: int in range(stride):
					var bind: int = bones[v * stride + j]
					var bone: String = mi.skin.get_bind_name(bind)
					if bone.is_empty():
						bone = skel.get_bone_name(mi.skin.get_bind_bone(bind))
					head_w += weights[v * stride + j] if bone == "Head" else 0.0
				loose += 1 if head_w < 0.99 else 0
				off_head += 1 if int(floorf(uv2[v].x * 16.0)) != HEAD_SEGMENT else 0
			assert_eq(loose, 0, id + ": eye vertices not carried by the Head bone alone")
			assert_eq(off_head, 0, id + ": eye vertices outside the head segment")
			assert_true(rect.size.x > UV_INSET * 4.0 and rect.size.y > UV_INSET * 4.0, id + ": the eye has its own part of the texture")
			var inner: Rect2 = Rect2(rect.position + Vector2.ONE * UV_INSET, (rect.size - Vector2.ONE * UV_INSET * 2.0).abs())
			var shared: int = 0
			for t: int in range(0, idx.size(), 3):
				var mid: Vector3 = (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) / 3.0
				if mid.distance_to(Vector3(ball.x, ball.y, ball.z)) < FAR_M:
					continue
				var box: Rect2 = Rect2(uv[idx[t]], Vector2.ZERO).expand(uv[idx[t + 1]]).expand(uv[idx[t + 2]])
				shared += 1 if inner.intersects(box) else 0
			assert_eq(shared, 0, id + ": triangles of the body on the texture of an eye")
		assert_eq(eyes, 0 if id in SLIT_EYES else 2, id + ": eyeballs")
		root.free()


## The collapse ended the fingers in spikes a third short of the hand's bones (VIS-29, P3-56).
func test_blunt_fingers_reach_their_leaf_bones() -> void:
	for id: String in BLUNT_FINGERS:
		var root: Node = (load(BODY_DIR + id + "/" + id + ".glb") as PackedScene).instantiate()
		var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for side: String in ["l", "r"]:
			for finger: String in ["index", "middle", "ring", "pinky", "thumb"]:
				var from: Vector3 = skel.get_bone_global_rest(skel.find_bone("%s_01_%s" % [finger, side])).origin
				var to: Vector3 = skel.get_bone_global_rest(skel.find_bone("%s_04_leaf_%s" % [finger, side])).origin
				var axis: Vector3 = (to - from).normalized()
				var reach: float = 0.0
				for v: Vector3 in verts:
					var along: float = (v - from).dot(axis)
					if (v - from - axis * along).length() < 0.02:
						reach = maxf(reach, along)
				assert_true(reach > from.distance_to(to) * 0.85, "%s %s_%s: the finger ends %.3f of %.3f m out" % [id, finger, side, reach, from.distance_to(to)])
		root.free()


## VIS-22: clothes and hair are paid by trunk and legs, never by the face or the hands. A head that is simplified more moves its nose and mouth,
## and a hand loses its fingertips.
func test_approved_faces_and_hands_stay() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(APPROVED))
	var approved: Dictionary = parsed if parsed is Dictionary else {}
	for id: String in _ids():
		assert_true(approved.has(id), id + " has an approved face on record")
		var want: Dictionary = JsonUtil.get_dict(approved, id)
		var root: Node = (load(BODY_DIR + id + "/" + id + ".glb") as PackedScene).instantiate()
		var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var a: Array = mi.mesh.surface_get_arrays(0)
		var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var tris: int = 0
		var hands: Array[int] = [0, 0]
		var reach: Array[float] = [0.0, 0.0]
		var nose: Vector3 = Vector3(0.0, 0.0, -9.0)
		for t: int in range(0, idx.size(), 3):
			var seg: int = int(floorf(uv2[idx[t]].x * 16.0))
			if (uv[idx[t]].y + uv[idx[t + 1]].y + uv[idx[t + 2]].y) / 3.0 <= STRIP_V:
				continue
			var side: int = HAND_SEGMENTS.find(seg)
			if side >= 0 and minf(uv2[idx[t]].y, minf(uv2[idx[t + 1]].y, uv2[idx[t + 2]].y)) < 1.0:     # 1.0 and more: the wound of a cut
				hands[side] += 1
				for k: int in range(3):
					reach[side] = maxf(reach[side], absf(pos[idx[t + k]].x))
			if seg != HEAD_SEGMENT:
				continue
			tris += 1
			for k: int in range(3):
				var p: Vector3 = pos[idx[t + k]]
				if absf(p.x) < NOSE_X and p.z > nose.z:
					nose = p
		assert_true(absi(tris - JsonUtil.get_int(want, "head_triangles")) <= TRIS_OFF, "%s: %d triangles in the bare head, approved %d" % [id, tris, JsonUtil.get_int(want, "head_triangles")])
		var tip: Vector3 = JsonUtil.to_vec3(JsonUtil.get_array(want, "nose"))
		assert_true(nose.distance_to(tip) < FACE_M, "%s: the tip of the nose is at %s, approved %s" % [id, nose, tip])
		var want_hands: Array = JsonUtil.get_array(want, "hand_triangles")
		var want_reach: Array = JsonUtil.get_array(want, "fingertips")
		for side: int in range(2):
			var hand: String = "%s, %s hand" % [id, "left" if side == 0 else "right"]
			assert_true(absi(hands[side] - JsonUtil.to_int(want_hands[side])) <= TRIS_OFF, "%s: %d triangles, approved %d" % [hand, hands[side], JsonUtil.to_int(want_hands[side])])
			assert_true(absf(reach[side] - JsonUtil.to_float(want_reach[side])) < FINGER_M, "%s: the fingertips reach %.4f m, approved %.4f" % [hand, reach[side], JsonUtil.to_float(want_reach[side])])
		var balls: Array[Vector4] = []
		for piece: PackedInt32Array in _pieces(pos.size(), idx):
			var ball: Vector4 = _sphere(pos, piece)
			if ball.w > 0.0:
				balls.append(ball)
		for eye: Variant in JsonUtil.get_array(want, "eyes"):
			var off: float = INF
			for ball: Vector4 in balls:
				off = minf(off, Vector3(ball.x, ball.y, ball.z).distance_to(JsonUtil.to_vec3(eye)))
			assert_true(off < FACE_M, "%s: an eye is %.4f m from its approved place" % [id, off])
		root.free()

