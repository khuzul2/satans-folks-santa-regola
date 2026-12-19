class_name FoliageMeshBuilder
extends RefCounted
## PM1-R5-F: procedural low foliage that replaces two kit models when the vegetation cells stream in (GrassField restyle hook):
##   build_bush  a scrub bush (bramble, dogwood, hazel): a dome of crossing leaf-cluster cards in three shells plus bare stems.
##               UV 0..1 across a card (shaders/bush.gdshader cuts the leaves), COLOR r: darkening towards the inside and the
##               ground, g: card random, a: 1 for a leaf card, 0 for a stem.
##   build_weed  a rosette of broad soft leaves (dock, burdock, plantain) from one crown, optionally a seed stalk.
##               UV x -1..1 across a leaf (folded along the midrib), y 0..1 along it; COLOR r: leaf random, g: along,
##               a: 1 leaf, 0.5 seed, 0 stalk (shaders/weed.gdshader).
## Pure geometry, deterministic (hash, no RNG). Origin at the foot of the plant, metres.


static func hash01(n: float) -> float:
	var s: float = sin(n * 12.9898 + 78.233) * 43758.5453
	return s - floor(s)


static func _finish(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray,
		indices: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A thin tapered prism from `a` to `b` (four sides, two rings), appended as stem triangles.
static func _stem(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray,
		indices: PackedInt32Array, a: Vector3, b: Vector3, r0: float, r1: float, alpha: float) -> void:
	var axis: Vector3 = (b - a).normalized()
	var ref: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var s1: Vector3 = axis.cross(ref).normalized()
	var s2: Vector3 = axis.cross(s1).normalized()
	var first: int = verts.size()
	for ring: int in range(2):
		var c: Vector3 = a if ring == 0 else b
		var r: float = r0 if ring == 0 else r1
		for k: int in range(4):
			var ang: float = TAU * float(k) / 4.0
			var dir: Vector3 = s1 * cos(ang) + s2 * sin(ang)
			verts.append(c + dir * r)
			normals.append(dir)
			uvs.append(Vector2(0.5, 0.5))
			colors.append(Color(0.3, 0.5, float(ring), alpha))
	for k: int in range(4):
		var n: int = (k + 1) % 4
		indices.append_array(PackedInt32Array([first + k, first + n, first + 4 + k, first + n, first + 4 + n, first + 4 + k]))


## A scrub bush: `cards` leaf-cluster quads of about `card_m` metres spread over a dome of horizontal radius `radius_m` and height
## `height_m` (three shells, so there is depth: dark inner leaves behind lit outer ones), a skirt of low cards at the foot, and
## bare stems rising from the root. Vertex normals follow the dome, so the bush shades as a soft mass, not as flat cards.
static func build_bush(cards: int, radius_m: float, height_m: float, card_m: float) -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var heart: Vector3 = Vector3(0.0, height_m * 0.35, 0.0)
	for i: int in range(cards):
		var fi: float = float(i)
		var shell: int = i % 3
		var sk: float = [0.5, 0.78, 1.0][shell]
		var u: float = (fi + 0.5) / float(cards)
		# elevation: spread over the dome, the last tenth a skirt close to the ground
		var skirt: bool = i % 10 == 9
		var phi: float = acos(1.0 - 0.96 * hash01(fi * 5.3 + 1.0)) if not skirt else deg_to_rad(76.0 + 12.0 * hash01(fi * 2.9))
		var theta: float = fi * 2.399963 + 6.0 * hash01(fi * 0.37)
		var dir: Vector3 = Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
		var pos: Vector3 = Vector3(dir.x * radius_m, dir.y * height_m, dir.z * radius_m) * sk
		pos.y = maxf(pos.y, 0.04) - 0.24 + 0.12 * (1.0 - sk)
		var n_card: Vector3 = (pos - heart).normalized()
		n_card = (n_card + Vector3(hash01(fi * 3.7) - 0.5, hash01(fi * 8.1) - 0.5, hash01(fi * 1.3) - 0.5) * 0.7).normalized()
		var t1: Vector3 = Vector3.UP.cross(n_card)
		if t1.length() < 0.2:
			t1 = Vector3.RIGHT
		t1 = t1.normalized()
		var t2: Vector3 = n_card.cross(t1).normalized()
		var roll: float = TAU * hash01(fi * 6.1)
		var ra: Vector3 = t1 * cos(roll) + t2 * sin(roll)
		var rb: Vector3 = n_card.cross(ra).normalized()
		var hs: float = card_m * (0.5 + 0.22 * hash01(fi * 9.7)) * (1.15 if shell == 2 else 1.0) * (0.8 if skirt else 1.0)
		var ao: float = clampf(0.35 + 0.65 * (u * 0.0 + float(shell) / 2.0) * (0.55 + 0.45 * clampf(pos.y / maxf(height_m, 0.1) + 0.3, 0.0, 1.0)), 0.25, 1.0)
		var first: int = verts.size()
		for q: int in range(4):
			var sx: float = -1.0 if q == 0 or q == 3 else 1.0
			var sy: float = -1.0 if q < 2 else 1.0
			var p: Vector3 = pos + ra * (sx * hs) + rb * (sy * hs)
			verts.append(p)
			# dome normal, a little of the card's own so back and front stay different
			normals.append(((p - heart).normalized() * 0.75 + n_card * 0.25).normalized())
			uvs.append(Vector2(0.5 + 0.5 * sx, 0.5 + 0.5 * sy))
			colors.append(Color(ao, hash01(fi * 4.4), 0.0, 1.0))
		indices.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
	# bare stems from the root up into the dome
	for s: int in range(9):
		var fs: float = float(s)
		var ang: float = fs * 2.399963 + 1.0
		var reach: float = radius_m * (0.15 + 0.4 * hash01(fs * 3.3))
		var top: Vector3 = Vector3(cos(ang) * reach, height_m * (0.45 + 0.35 * hash01(fs * 7.7)), sin(ang) * reach)
		var mid: Vector3 = Vector3(cos(ang) * reach * 0.35, top.y * 0.5, sin(ang) * reach * 0.35)
		_stem(verts, normals, uvs, colors, indices, Vector3(0.0, -0.25, 0.0), mid, 0.032, 0.022, 0.0)
		_stem(verts, normals, uvs, colors, indices, mid, top, 0.022, 0.009, 0.0)
	return _finish(verts, normals, uvs, colors, indices)


## One leaf of a rosette: from `base`, pitched `pitch0` above horizontal and bending down by `bend` radians over its length,
## ovate with a wavy margin, folded along the midrib. `wide` 0..1 sets the shape (0 long and lanceolate like dock, 1 broad like
## burdock). Three vertices across (edge, midrib, edge), `segments` along.
static func _leaf(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray,
		indices: PackedInt32Array, base: Vector3, yaw: float, length: float, half_width: float, pitch0: float, bend: float,
		wide: float, tone: float, segments: int, seed_f: float) -> void:
	var dir: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
	var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
	var pos: Vector3 = base
	var first: int = verts.size()
	var step: float = length / float(segments)
	for l: int in range(segments + 1):
		var t: float = float(l) / float(segments)
		var ang: float = pitch0 - bend * t * t
		var fwd: Vector3 = dir * cos(ang) + Vector3.UP * sin(ang)
		var up: Vector3 = (Vector3.UP * cos(ang) - dir * sin(ang)).normalized()
		# ovate: widest in the lower third for broad leaves, mid-leaf for long ones; petiole narrow at the base, soft pointed tip
		var peak: float = lerpf(0.5, 0.33, wide)
		var prof: float = pow(sin(PI * pow(t, log(0.5) / log(peak))), 0.75) if t > 0.0 and t < 1.0 else 0.0
		var petiole: float = smoothstep(0.0, 0.18, t)
		var hw: float = half_width * prof * lerpf(0.18, 1.0, petiole)
		var wave: float = 0.18 * hw * sin(t * 15.0 + seed_f * 6.0) * smoothstep(0.1, 0.5, t)
		var fold: float = hw * 0.28 * (1.0 - t * 0.6)
		for c: int in range(3):
			var sd: float = float(c - 1)
			var p: Vector3 = pos + side * (hw + wave * sd) * sd + up * (fold * absf(sd))
			verts.append(p)
			var nrm: Vector3 = (up + side * sd * 0.5).normalized()
			normals.append(nrm)
			uvs.append(Vector2(sd, t))
			colors.append(Color(tone, t, 0.0, 1.0))
		pos += fwd * step
	for l: int in range(segments):
		var a: int = first + l * 3
		for c: int in range(2):
			indices.append_array(PackedInt32Array([a + c, a + c + 1, a + 3 + c, a + c + 1, a + 4 + c, a + 3 + c]))


## A rosette of broad soft leaves. `leaves` count, `radius_m` the reach of the longest, `height_m` the crown height of the
## upright inner leaves, `wide` 0..1 leaf shape (see _leaf), `stalk` adds a thin seed stalk with rusty seed whorls (dock).
static func build_weed(leaves: int, radius_m: float, height_m: float, wide: float, stalk: bool, seed_v: int) -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	for i: int in range(leaves):
		var fi: float = float(i) + float(seed_v) * 0.37
		var yaw: float = TAU * (float(i) / float(leaves)) + 0.9 * hash01(fi * 3.1)
		var inner: bool = i % 3 == 2
		var length: float = radius_m * (0.62 if inner else 0.8 + 0.28 * hash01(fi * 7.7))
		var pitch0: float = deg_to_rad(72.0 if inner else 34.0 + 30.0 * hash01(fi * 2.3))
		var bend: float = deg_to_rad(35.0 + 35.0 * hash01(fi * 4.9)) * (0.5 if inner else 1.0)
		var hwid: float = length * lerpf(0.22, 0.4, wide) * (0.85 + 0.3 * hash01(fi * 1.7))
		var base: Vector3 = Vector3(cos(yaw) * 0.02, 0.01 + height_m * 0.12 * (1.0 if inner else 0.0), sin(yaw) * 0.02)
		_leaf(verts, normals, uvs, colors, indices, base, yaw, length, hwid, pitch0, bend, wide, hash01(fi * 9.1), 7, hash01(fi * 5.5))
	if stalk:
		var top: Vector3 = Vector3(0.03, height_m * 2.2, -0.02)
		_stem(verts, normals, uvs, colors, indices, Vector3(0.0, 0.0, 0.0), top * 0.55 + Vector3(0.02, 0.0, 0.0), 0.014, 0.01, 0.0)
		_stem(verts, normals, uvs, colors, indices, top * 0.55 + Vector3(0.02, 0.0, 0.0), top, 0.01, 0.005, 0.0)
		for w: int in range(7):
			var fw: float = float(w)
			var t: float = 0.45 + 0.55 * fw / 6.0
			var cp: Vector3 = Vector3(0.03 * t, height_m * 2.2 * t, -0.02 * t)
			var sa: float = fw * 2.4 + 0.5
			var tipw: Vector3 = cp + Vector3(cos(sa) * 0.07, 0.04, sin(sa) * 0.07) * (1.0 - 0.5 * t)
			_stem(verts, normals, uvs, colors, indices, cp, tipw, 0.004, 0.003, 0.0)
			# a whorl of rusty seed flakes at the twig end
			for k: int in range(3):
				var ka: float = fw * 1.7 + float(k) * 2.1
				var c: Vector3 = tipw + Vector3(cos(ka), 0.2 * float(k), sin(ka)) * 0.012
				var hs: float = 0.016
				var first: int = verts.size()
				var ax: Vector3 = Vector3(cos(ka + 1.2), 0.0, sin(ka + 1.2))
				var ay: Vector3 = Vector3(0.0, 1.0, 0.0)
				for q: int in range(4):
					var sx: float = -1.0 if q == 0 or q == 3 else 1.0
					var sy: float = -1.0 if q < 2 else 1.0
					verts.append(c + ax * sx * hs + ay * sy * hs * 1.3)
					normals.append(Vector3.UP)
					uvs.append(Vector2(sx, 0.5))
					colors.append(Color(hash01(fw * 3.0 + float(k)), 1.0, 0.0, 0.5))
				indices.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
	return _finish(verts, normals, uvs, colors, indices)
