extends TestCase
## MOOD-11: hair, beards, hoods and crosses of all forged people (tools/forge/hair_forms.py, enemy_forms.py).
## - Rays straight down on the crown find no hole in hair, hat, hood or skull: no spot lies in a pit with higher cloth all round it.
## - Beards, and the locks beside a face, hang from the head: at least 0.9 on the Head bone, or a bent neck drags them over the face.
## - All hair follows the head, also below the neck, and no lock lies out on a shoulder: when the head bows, such a lock stands off like a spike.
## - The thrall's cord and the skin round the sores of the struck are grey: only blood and fire keep their colour.
## - The brigand leader's cloak, sleeves and hood and the whole straw man are grey in the baked texture; the cloak stays paler than his
##   men's clothes and the straw paler than the sackcloth, so both are still told apart without colour (VIS-23).
## - The roots on the dug-up body touch the cloth or skin below them and take its weights, so they lie on it in every pose.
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
const HANG_MIN: float = 0.84                    # hair_forms.HANG_HEAD, less the rounding of the import
const LOCK_OUT_M: float = 0.125                 # sideways from the middle of the neck, for hair at or below the neck joint
const GREY_SATURATION: float = 0.15
const BLOOD_SATURATION: float = 0.6
const BLOOD_HUE: float = 0.04                   # distance from pure red, on a circle of 1
const CLOAK_LIFT: float = 1.5                   # the leader's cloak against the clothes of his men, in brightness
const HIP_Y: Vector2 = Vector2(1.06, 1.24)       # the demon's hips, below the belt and above the hem (m)
const TELL_DIR: String = "res://src/ai/tells/"
const TELL_SATURATION: float = 0.25              # the pale lights may keep a breath of blue
const FIRE_TELLS: Array[String] = ["tell_candles.gd/FLAME", "tell_torches.gd/WARM", "tell_eyes.gd/GLOW", "tell_eyes.gd/FLAME_BLUE"]
const STRAW_LIFT: float = 1.3                   # straw against sackcloth
const TEXEL_STEP: int = 4                       # every fourth texel of the baked texture, both ways
const MIN_RED: int = 100                        # sampled texels: the struck have 187 to 221, a bake with the old orange sores has none
const MAX_AMBER: int = 60                       # they have 8 to 22, the old bake 178 to 228
const ROOT_OFF_M: float = 0.012                 # a root is 10 mm thick at its start
const ROOT_SLIP: float = 0.12                   # share of the weights that may differ from the surface below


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
		if d.begins_with("en_") and ResourceLoader.exists(BODY_DIR + d + "/" + d + ".glb") \
				and FileAccess.file_exists(RECIPE_DIR + d + ".json"):      # film bodies: test_film_bodies.gd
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


## The hair of a head: hair-coloured faces joined to one above the nose. (A recipe may use the hair colour for a rope or a hem too.)
func _hair_of_head(b: Body) -> PackedInt32Array:
	var group: Dictionary[Vector3i, Vector3i] = {}
	var key: Array[Vector3i] = []
	for v: int in range(b.pos.size()):
		key.append(Vector3i((b.pos[v] * 10000.0).round()))
		if b.wears(v, ["hair"]):
			group[key[v]] = key[v]
	for t: int in range(0, b.idx.size(), 3):
		var k: Array[Vector3i] = [key[b.idx[t]], key[b.idx[t + 1]], key[b.idx[t + 2]]]
		if group.has(k[0]) and group.has(k[1]) and group.has(k[2]):
			group[_root(group, k[1])] = _root(group, k[0])
			group[_root(group, k[2])] = _root(group, k[0])
	var high: Dictionary[Vector3i, bool] = {}
	for v: int in range(b.pos.size()):
		if group.has(key[v]) and b.pos[v].y > b.nose_y:
			high[_root(group, key[v])] = true
	var out: PackedInt32Array = PackedInt32Array()
	for v: int in range(b.pos.size()):
		if group.has(key[v]) and high.has(_root(group, key[v])):
			out.append(v)
	return out


func _root(group: Dictionary[Vector3i, Vector3i], k: Vector3i) -> Vector3i:
	while group[k] != k:
		k = group[k]
	return k


func test_long_hair_follows_the_head_and_leaves_the_shoulders() -> void:
	var haired: int = 0
	for b: Body in _all():
		if not b.pieces.any(func(p: Dictionary) -> bool: return p["type"] == "hair"):
			continue
		haired += 1
		var least: float = 1.0
		var out: float = 0.0
		var hair: PackedInt32Array = _hair_of_head(b)
		for v: int in hair:
			least = minf(least, b.weight(v, "Head"))
			if b.pos[v].y < b.neck_y + 0.01:
				out = maxf(out, absf(b.pos[v].x) / b.scale.x)
		assert_true(hair.size() > 40, "%s: %d hair vertices found" % [b.id, hair.size()])
		assert_true(least >= HANG_MIN, "%s: hair with only %.2f on the Head bone" % [b.id, least])
		assert_true(out <= LOCK_OUT_M, "%s: a lock lies %.0f mm out on the shoulder" % [b.id, out * 1000.0])
	assert_true(haired >= 10, "%d haired people" % haired)


func test_cord_and_sores_are_grey() -> void:
	var thrall: Dictionary = _json(RECIPE_DIR + "en_thrall.json")
	var colours: Dictionary = thrall["colours"]
	assert_true(Color(str(colours["cord"])).s < GREY_SATURATION, "the thrall's cord is grey")
	for id: String in ["en_struck", "en_struck_b", "en_struck_c", "en_elite_struck"]:
		var dress: Dictionary = _json(RECIPE_DIR + id + ".json").get("dress", {})
		var paint: Dictionary = dress.get("paint", {})
		var sores: Dictionary = paint.get("sores", {})
		assert_true(sores.has("rim") and sores.has("core"), "%s: the recipe names the colours of the sores" % id)
		if not (sores.has("rim") and sores.has("core")):
			continue
		assert_true(Color(str(sores["rim"])).s < GREY_SATURATION, "%s: the skin round the sores is grey" % id)
		var core: Color = Color(str(sores["core"]))
		assert_true(core.s > BLOOD_SATURATION and minf(core.h, 1.0 - core.h) < BLOOD_HUE, "%s: the sores are blood red" % id)
		var baked: Vector2i = _red_and_amber(id)
		assert_true(baked.x >= MIN_RED, "%s: only %d blood-red texels in the baked texture (stale bake?)" % [id, baked.x])
		assert_true(baked.y <= MAX_AMBER, "%s: %d orange texels in the baked texture (stale bake?)" % [id, baked.y])
	var cord: Vector2i = _red_and_amber("en_thrall")
	assert_true(cord.x + cord.y <= MAX_AMBER, "the thrall's baked texture has %d red and orange texels (stale bake?)" % (cord.x + cord.y))


## A body's baked colour as it lies in the repository, .png or .webp, not as imported.
func _load_albedo(img: Image, id: String) -> Error:
	var path: String = MakeWorldMaterial.stored_path(BODY_DIR + id + "/" + id + "_albedo.png")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	return img.load_webp_from_buffer(bytes) if path.get_extension() == "webp" else img.load_png_from_buffer(bytes)


## Baked colour of the modelled pieces and body parts whose vertices wear these colours: mean saturation (x), highest
## saturation of a triangle (y), mean brightness (z), and the number of triangles (w).
func _baked(b: Body, keys: Array) -> Vector4:
	var img: Image = Image.new()
	var err: Error = _load_albedo(img, b.id)
	assert_eq(err, OK, "%s: the baked texture loads" % b.id)
	var out: Vector4 = Vector4.ZERO
	if err != OK:
		return out
	var worn: Array[Vector3] = []
	for key: String in keys:
		var c: Color = Color(str(b.colours[key])).srgb_to_linear()
		worn.append(Vector3(c.r, c.g, c.b) * 255.0 - Vector3.ONE * 0.5)
	for t: int in range(0, b.idx.size(), 3):
		var hits: int = 0
		var at: Vector2 = Vector2.ZERO
		for k: int in range(3):
			var v: int = b.idx[t + k]
			at += b.uv[v] / 3.0
			for w: Vector3 in worn:
				var off: Vector3 = (w - Vector3(b.col[v].r, b.col[v].g, b.col[v].b) * 255.0).abs()
				if off[off.max_axis_index()] < CUT_STEPS:
					hits += 1
					break
		if hits < 3:
			continue
		var px: Color = img.get_pixelv(Vector2i((at * Vector2(img.get_size())).clamp(Vector2.ZERO, Vector2(img.get_size() - Vector2i.ONE))))
		out += Vector4(px.s, 0.0, px.v, 1.0)
		out.y = maxf(out.y, px.s)
	if out.w > 0.0:
		out.x /= out.w
		out.z /= out.w
	return out


func test_leader_and_straw_man_are_grey() -> void:
	var leader: Body = _body("en_elite_brigand")
	for key: String in ["cloak", "sleeve", "hoodc"]:
		var c: Vector4 = _baked(leader, [key])
		assert_true(c.w >= 10.0, "the leader's %s: %d triangles found" % [key, int(c.w)])
		assert_true(c.y < GREY_SATURATION, "the leader's %s has a baked saturation of up to %.2f" % [key, c.y])
	var cloak: float = _baked(leader, ["cloak"]).z
	for id: String in ["en_brigand", "en_brigand_b"]:
		var men: Vector4 = _baked(_body(id), ["cloak", "tunic"] if id == "en_brigand" else ["tunic"])
		assert_true(men.w >= 10.0 and cloak > men.z * CLOAK_LIFT, "the leader's cloak (%.2f) is paler than the clothes of %s (%.2f)" % [cloak, id, men.z])
	var man: Body = _body("en_straw_man")
	var img: Image = Image.new()
	assert_eq(_load_albedo(img, "en_straw_man"), OK, "the straw man's texture loads")
	var hot: float = 0.0
	for y: int in range(0, img.get_height(), TEXEL_STEP):
		for x: int in range(0, img.get_width(), TEXEL_STEP):
			var c: Color = img.get_pixel(x, y)
			hot = maxf(hot, c.s if c.v > 0.05 else 0.0)
	assert_true(hot < GREY_SATURATION, "the straw man's texture has a saturation of up to %.2f" % hot)
	var straw: float = _baked(man, ["straw"]).z
	var sack: float = _baked(man, ["sack"]).z
	assert_true(straw > sack * STRAW_LIFT, "straw (%.2f) is paler than sackcloth (%.2f)" % [straw, sack])
	var tint: Color = (load("res://content/actors/arch_straw_man.tres") as ArchetypeDef).skin_tint
	assert_true(tint.s < GREY_SATURATION, "the tint for a borrowed straw man is grey")


## The omens before a night ambush and the earth that breaks over a grave keep to the same rule: a colour with a hue is a flame or a demon's eye.
func test_tells_keep_colour_for_fire() -> void:
	var seen: int = 0
	var paths: Array[String] = ["res://src/ai/grave_burst.gd"]
	for name: String in DirAccess.get_files_at(TELL_DIR):
		if name.ends_with(".gd"):
			paths.append(TELL_DIR + name)
	for path: String in paths:
		var file: String = path.get_file()
		var all: Dictionary = (load(path) as GDScript).get_script_constant_map()
		for key: String in all:
			if not all[key] is Color:
				continue
			seen += 1
			var c: Color = all[key]
			assert_true(FIRE_TELLS.has("%s/%s" % [file, key]) or c.s <= TELL_SATURATION, "%s/%s has a saturation of %.2f" % [file, key, c.s])
	assert_true(seen >= 11, "%d colours found" % seen)
	assert_true(TellCrows.STRAW.s < 0.01, "the straw posts have no hue")
	assert_true(TellCrows.STRAW.v > TellCrows.CROW.v * 5.0, "the straw posts are light, the crows dark")


## A demon is red in his skin, not in his clothes: where his hips show through the loincloth they are as grey as cloth.
func test_the_demons_loincloth_is_not_dyed() -> void:
	var b: Body = _body("en_demon")
	var img: Image = Image.new()
	assert_eq(_load_albedo(img, "en_demon"), OK, "the texture loads")
	var found: int = 0
	var hot: float = 0.0
	for t: int in range(0, b.idx.size(), 3):
		var mid: Vector3 = (b.pos[b.idx[t]] + b.pos[b.idx[t + 1]] + b.pos[b.idx[t + 2]]) / 3.0
		var at: Vector2 = (b.uv[b.idx[t]] + b.uv[b.idx[t + 1]] + b.uv[b.idx[t + 2]]) / 3.0
		if at.y <= STRIP_V or absf(mid.x) > 0.3 or mid.y < HIP_Y.x or mid.y > HIP_Y.y:
			continue
		found += 1
		hot = maxf(hot, img.get_pixelv(Vector2i(at * Vector2(img.get_size()))).s)
	assert_true(found >= 20, "%d hip triangles found" % found)
	assert_true(hot < GREY_SATURATION, "the hips under the loincloth have a saturation of up to %.2f" % hot)


## Sampled texels of a body's baked colour that are blood red (x) and orange or yellow (y).
func _red_and_amber(id: String) -> Vector2i:
	var img: Image = Image.new()
	var err: Error = _load_albedo(img, id)
	assert_eq(err, OK, "%s: the baked texture loads" % id)
	var out: Vector2i = Vector2i.ZERO
	if err != OK:
		return out
	for y: int in range(0, img.get_height(), TEXEL_STEP):
		for x: int in range(0, img.get_width(), TEXEL_STEP):
			var c: Color = img.get_pixel(x, y)
			if c.r8 > 40 and c.g < 0.5 * c.r and c.b < 0.6 * c.r:
				out.x += 1
			elif c.r8 > 60 and c.g > 0.45 * c.r and c.b < 0.45 * c.r:
				out.y += 1
	return out


## Nearest point of a triangle.
func _on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() > 1e-16:
		var flat: Vector3 = Plane(n.normalized(), a).project(p)
		var k: Vector3 = Geometry3D.get_triangle_barycentric_coords(flat, a, b, c)
		if minf(k.x, minf(k.y, k.z)) >= 0.0:
			return flat
	var best: Vector3 = Geometry3D.get_closest_point_to_segment(p, a, b)
	for q: Vector3 in [Geometry3D.get_closest_point_to_segment(p, b, c), Geometry3D.get_closest_point_to_segment(p, c, a)]:
		best = q if q.distance_squared_to(p) < best.distance_squared_to(p) else best
	return best


## Half the sum of the differences between the weights of vertex v and those of triangle t at the point q: 0 = they move as one.
func _slip(b: Body, v: int, t: int, q: Vector3) -> float:
	var k: Vector3 = Geometry3D.get_triangle_barycentric_coords(q, b.pos[b.idx[t]], b.pos[b.idx[t + 1]], b.pos[b.idx[t + 2]])
	var sum: float = 0.0
	for bone: String in b.names:
		sum += absf(b.weight(v, bone) - k.x * b.weight(b.idx[t], bone) - k.y * b.weight(b.idx[t + 1], bone) - k.z * b.weight(b.idx[t + 2], bone))
	return sum * 0.5


func test_roots_lie_on_the_body() -> void:
	var b: Body = _body("en_revived_c")
	var count: int = 0
	var far: float = 0.0
	var slips: int = 0
	for v: int in range(b.pos.size()):
		if not b.wears(v, ["root"]):
			continue
		count += 1
		var p: Vector3 = b.pos[v]
		var off: float = INF
		var under: int = -1
		var at: Vector3 = p
		for t: int in range(0, b.idx.size(), 3):
			var box: AABB = AABB(b.pos[b.idx[t]], Vector3.ZERO).expand(b.pos[b.idx[t + 1]]).expand(b.pos[b.idx[t + 2]]).grow(0.04)
			if not box.has_point(p) or b.wears(b.idx[t], ["root", "hair"]):
				continue
			var q: Vector3 = _on_triangle(p, b.pos[b.idx[t]], b.pos[b.idx[t + 1]], b.pos[b.idx[t + 2]])
			if q.distance_to(p) < off:
				off = q.distance_to(p)
				under = t
				at = q
		far = maxf(far, off)
		slips += 1 if under < 0 or _slip(b, v, under, at) > ROOT_SLIP else 0
	assert_true(count > 100, "%d root vertices found" % count)
	assert_true(far <= ROOT_OFF_M, "a root stands %.1f mm off the body" % (far * 1000.0))
	assert_true(slips <= count / 20, "%d of %d root vertices do not move with the surface below them" % [slips, count])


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
					else:
						stuck += 1
			assert_eq(stuck, 0, "%s: vertices of other pieces nailed to %s" % [b.id, bone])
			assert_true(nailed >= 24, "%s: the cross is rigid on %s (%d vertices)" % [b.id, bone, nailed])
	assert_true(crosses >= 3, "%d crosses" % crosses)
