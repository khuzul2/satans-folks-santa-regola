extends TestCase
## MOOD-11: hair, beards, hoods and crosses of all forged people (tools/forge/hair_forms.py, enemy_forms.py).
## - Rays straight down on the crown find no hole in hair, hat, hood or skull: no spot lies in a pit with higher cloth all round it.
## - Beards, and the locks beside a face, hang from the head: at least 0.9 on the Head bone, or a bent neck drags them over the face.
## - A cross is nailed to one spine bone and takes nothing with it: pieces made before it (hair, hood) keep their own bones.

const BODY_DIR: String = "res://assets/forged/characters/"
const RECIPE_DIR: String = "res://content_src/characters/"
const MIN_BODIES: int = 27
const PROBE_STEP_M: float = 0.01
const PROBE_N: int = 5                          # probes on each side of the skull's middle
const PROBE_SHIFT: Vector2 = Vector2(0.0013, 0.0017)      # never exactly on a seam
const PIT_REACH_M: Array[float] = [0.02, 0.03, 0.04, 0.05, 0.06]
const PIT_DEEP_M: float = 0.02                  # a dent between clumps is 13 mm at most, the open helmet of old was 56 mm
const HEAD_MIN: float = 0.9
const RIGID: float = 0.99
const STRIP_V: float = 0.2                      # UV0.v of the modelled pieces (the body's own skin lies above)
const CUT_STEPS: float = 0.6                    # the import cuts linear vertex colours down to 8 bits: the step below the true value, give or take 0.1
const EYE_TO_AXIS_M: float = 0.07               # from the eyes back to the middle of the skull
const LOCK_FRONT_M: float = 0.06                # in front of this distance behind the eyes: beard and side locks
const MIN_BEARD: int = 20


class Body:
	var id: String
	var recipe: Dictionary
	var pieces: Array = []
	var colours: Dictionary = {}
	var scale: Vector3 = Vector3.ONE
	var eye: Vector3
	var nose_y: float
	var neck_y: float
	var pos: PackedVector3Array
	var idx: PackedInt32Array
	var uv: PackedVector2Array
	var col: PackedColorArray
	var bones: PackedInt32Array
	var weights: PackedFloat32Array
	var names: PackedStringArray

	func weight(v: int, bone: String) -> float:
		var stride: int = bones.size() / pos.size()
		var w: float = 0.0
		for j: int in range(stride):
			w += weights[v * stride + j] if names[bones[v * stride + j]] == bone else 0.0
		return w

	## A vertex of a modelled piece in one of these colours of the recipe.
	func wears(v: int, keys: Array) -> bool:
		if uv[v].y > STRIP_V:
			return false
		for key: String in keys:
			var c: Color = Color(str(colours.get(key, "#000000"))).srgb_to_linear()
			var off: Vector3 = (Vector3(c.r, c.g, c.b) - Vector3(col[v].r, col[v].g, col[v].b)) * 255.0 - Vector3.ONE * 0.5
			if off.abs()[off.abs().max_axis_index()] < CUT_STEPS:
				return true
		return false


func _json(path: String) -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d


func _body(id: String) -> Body:
	var b: Body = Body.new()
	b.id = id
	b.recipe = _json(RECIPE_DIR + id + ".json")
	var base_colours: Dictionary = b.recipe["colours"]
	b.colours = base_colours.duplicate()
	if b.recipe.get("pieces") != null:
		var base_pieces: Array = b.recipe["pieces"]
		b.pieces.append_array(base_pieces)
	var dress: Dictionary = b.recipe.get("dress", {})
	var added: Array = dress.get("add", [])
	b.pieces.append_array(added)
	var recoloured: Dictionary = dress.get("colours", {})
	b.colours.merge(recoloured, true)
	var k: Variant = b.recipe.get("armature_scale")
	if k is Array:                                                 # width, depth, height
		var ks: Array = k
		var kx: float = ks[0]
		var kd: float = ks[1]
		var kh: float = ks[2]
		b.scale = Vector3(kx, kh, kd)
	elif k != null:
		var kf: float = k
		b.scale = Vector3.ONE * kf
	var built: Dictionary = _json(BODY_DIR + id + "/" + id + ".json")
	var head: Dictionary = built["head"]
	var face: Dictionary = head["face"]
	var eyes: Array = face["eyes"]
	var e: Array = eyes[0]
	var eye_y: float = face["eye_z"]
	var eye_z: float = e[1]
	b.eye = Vector3(0.0, eye_y, -eye_z) * b.scale
	var nose: float = face["nose_z"]
	b.nose_y = nose * b.scale.y
	var planes: Dictionary = built["planes"]
	var neck: float = planes["z_neck"]
	b.neck_y = neck * b.scale.y
	var root: Node = (load(BODY_DIR + id + "/" + id + ".glb") as PackedScene).instantiate()
	var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var a: Array = mi.mesh.surface_get_arrays(0)
	b.pos = a[Mesh.ARRAY_VERTEX]
	b.idx = a[Mesh.ARRAY_INDEX]
	b.uv = a[Mesh.ARRAY_TEX_UV]
	b.col = a[Mesh.ARRAY_COLOR]
	b.bones = a[Mesh.ARRAY_BONES]
	b.weights = a[Mesh.ARRAY_WEIGHTS]
	for i: int in range(mi.skin.get_bind_count()):
		var bone: String = mi.skin.get_bind_name(i)
		b.names.append(bone if not bone.is_empty() else skel.get_bone_name(mi.skin.get_bind_bone(i)))
	root.free()
	return b


func _all() -> Array[Body]:
	var out: Array[Body] = []
	for d: String in DirAccess.get_directories_at(BODY_DIR):
		if d.begins_with("en_") and ResourceLoader.exists(BODY_DIR + d + "/" + d + ".glb"):
			out.append(_body(d))
	assert_true(out.size() >= MIN_BODIES, "%d bodies" % out.size())
	return out


## Highest surface under a ray straight down at (x, z); -1 when it meets nothing.
func _top(tris: PackedVector3Array, x: float, z: float) -> float:
	var best: float = -1.0
	for t: int in range(0, tris.size(), 3):
		var p: Vector3 = tris[t]
		var q: Vector3 = tris[t + 1]
		var r: Vector3 = tris[t + 2]
		var d: float = (q.z - r.z) * (p.x - r.x) + (r.x - q.x) * (p.z - r.z)
		if absf(d) < 1e-10:
			continue
		var u: float = ((q.z - r.z) * (x - r.x) + (r.x - q.x) * (z - r.z)) / d
		var v: float = ((r.z - p.z) * (x - r.x) + (p.x - r.x) * (z - r.z)) / d
		if u >= 0.0 and v >= 0.0 and u + v <= 1.0:
			best = maxf(best, u * p.y + v * q.y + (1.0 - u - v) * r.y)
	return best


func test_no_hole_in_a_crown() -> void:
	for b: Body in _all():
		var mid: Vector2 = Vector2(0.0, b.eye.z - EYE_TO_AXIS_M * b.scale.z) + PROBE_SHIFT
		var far: float = PROBE_STEP_M * PROBE_N + PIT_REACH_M[-1]
		var near: Rect2 = Rect2(mid - Vector2.ONE * far, Vector2.ONE * far * 2.0)
		var tris: PackedVector3Array = PackedVector3Array()
		for t: int in range(0, b.idx.size(), 3):
			var p: Vector3 = b.pos[b.idx[t]]
			var q: Vector3 = b.pos[b.idx[t + 1]]
			var r: Vector3 = b.pos[b.idx[t + 2]]
			if maxf(p.y, maxf(q.y, r.y)) > b.eye.y and near.intersects(Rect2(p.x, p.z, 0.0, 0.0).expand(Vector2(q.x, q.z)).expand(Vector2(r.x, r.z)), true):
				tris.append_array([p, q, r])
		var seen: Dictionary[Vector2i, float] = {}
		var worst: float = 0.0
		for ix: int in range(-PROBE_N, PROBE_N + 1):
			for iz: int in range(-PROBE_N, PROBE_N + 1):
				var y: float = _probe(tris, seen, mid, Vector2(ix, iz) * PROBE_STEP_M)
				for reach: float in PIT_REACH_M:
					var rim: float = INF
					for s: int in range(8):
						rim = minf(rim, _probe(tris, seen, mid, Vector2(ix, iz) * PROBE_STEP_M + Vector2.from_angle(s * PI / 4.0) * reach))
						if rim - y <= worst:
							break
					worst = maxf(worst, rim - y)
		assert_true(worst < PIT_DEEP_M, "%s: a hole %.0f mm deep in the crown" % [b.id, worst * 1000.0])


func _probe(tris: PackedVector3Array, seen: Dictionary[Vector2i, float], mid: Vector2, at: Vector2) -> float:
	var key: Vector2i = Vector2i((at * 1000.0).round())
	if not seen.has(key):
		seen[key] = _top(tris, mid.x + at.x, mid.y + at.y)
	return seen[key]


func test_beards_and_side_locks_follow_the_head() -> void:
	var beards: int = 0
	for b: Body in _all():
		if not b.pieces.any(func(p: Dictionary) -> bool: return p["type"] in ["hair", "beard"]):
			continue
		var loose: int = 0
		var count: int = 0
		for v: int in range(b.pos.size()):
			if b.pos[v].y < b.nose_y and b.pos[v].y > b.neck_y and b.pos[v].z > b.eye.z - LOCK_FRONT_M * b.scale.z and b.wears(v, ["hair"]):
				count += 1
				loose += 1 if b.weight(v, "Head") < HEAD_MIN else 0
		assert_eq(loose, 0, "%s: vertices of beard and side locks with less than %.1f on the Head bone, of %d" % [b.id, HEAD_MIN, count])
		if b.pieces.any(func(p: Dictionary) -> bool: return p["type"] == "beard"):
			beards += 1
			assert_true(count >= MIN_BEARD, "%s: %d beard vertices found" % [b.id, count])
	assert_true(beards >= 3, "%d bearded people" % beards)


func test_a_cross_takes_no_other_piece_with_it() -> void:
	var crosses: int = 0
	for b: Body in _all():
		for p: Dictionary in b.pieces:
			if p["type"] != "cross":
				continue
			crosses += 1
			var bone: String = str(p["bone"])
			var own: Array = []                                    # everything the recipe fixes to that bone
			for o: Dictionary in b.pieces:
				if o.get("bone", "") == bone:
					own.append(o["key"])
					own.append(o.get("lash_key", o["key"]))
			var stuck: int = 0
			var nailed: int = 0
			for v: int in range(b.pos.size()):
				if b.uv[v].y <= STRIP_V and b.weight(v, bone) > RIGID:
					if b.wears(v, own):
						nailed += 1
					elif b.pos[v].y > b.neck_y:
						stuck += 1
			assert_eq(stuck, 0, "%s: vertices of other pieces above the neck nailed to %s" % [b.id, bone])
			assert_true(nailed >= 24, "%s: the cross is rigid on %s (%d vertices)" % [b.id, bone, nailed])
	assert_true(crosses >= 3, "%d crosses" % crosses)
