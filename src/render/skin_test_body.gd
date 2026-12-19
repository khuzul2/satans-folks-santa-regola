class_name SkinTestBody
extends RefCounted
## M1-18: a procedural segmented capsule-man for proving master_skin before the forged library body exists.
## One mesh, one surface, UV2 written exactly as architecture.md 6.4 says (values inside Godot, no V flip):
## UV2.x = (segment + 0.5) / 16, UV2.y = wear 0..0.9, or 1.0 + (partner + 0.5) / 16 on a stump cap.
## T-pose, 1.78 m, facing +Z; "L" is the -X side. Legs and arms are tubes that end in a cut plane.

const SEGMENTS: int = 13
const SEGMENT_NAMES: PackedStringArray = [
	"torso", "head", "pelvis", "upper_arm_L", "lower_arm_L", "hand_L", "upper_arm_R", "lower_arm_R", "hand_R",
	"upper_leg_L", "lower_leg_L", "upper_leg_R", "lower_leg_R"]
## Joints: [segment a, segment b]. Each side of a joint carries a cap that faces the other segment.
const JOINTS: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(3, 4), Vector2i(4, 5), Vector2i(0, 6), Vector2i(6, 7),
	Vector2i(7, 8), Vector2i(2, 9), Vector2i(9, 10), Vector2i(2, 11), Vector2i(11, 12)]
const SIDES: int = 14
const CAP_LIFT: float = 0.003
const WALL_DEPTH: float = 0.025   # a cap on a wall sits this far past the partner's end plane (the arm starts inside the torso)

var _verts: PackedVector3Array = PackedVector3Array()
var _norms: PackedVector3Array = PackedVector3Array()
var _uvs: PackedVector2Array = PackedVector2Array()
var _uv2s: PackedVector2Array = PackedVector2Array()
var _idx: PackedInt32Array = PackedInt32Array()
var _ends: Dictionary = {}   # segment -> {a, b, axis, u, v, ra, rb, pa, pb}


static func build() -> ArrayMesh:
	var b: SkinTestBody = SkinTestBody.new()
	return b._make()


static func segment_bit(segment: int) -> int:
	return 1 << segment


## The vertex rule of master_skin.gdshader in GDScript (tests and tools): is a vertex with this UV2 collapsed?
static func is_hidden(uv2: Vector2, severed_mask: int, keep_only: int) -> bool:
	var seg: int = clampi(floori(uv2.x * 16.0), 0, 15)
	var hide: bool = _seg_hidden(seg, severed_mask, keep_only)
	if uv2.y > 0.95 and not hide:
		var partner: int = clampi(floori((uv2.y - 1.0) * 16.0), 0, 15)
		hide = not _seg_hidden(partner, severed_mask, keep_only)
	return hide


static func _seg_hidden(seg: int, severed_mask: int, keep_only: int) -> bool:
	var gone: bool = ((severed_mask >> seg) & 1) == 1
	if keep_only != 0 and ((keep_only >> seg) & 1) == 0:
		gone = true
	return gone


## Bits of a segment and all its children (what a cut sets).
static func with_children(segment: int) -> int:
	var bits: int = 1 << segment
	for j: Vector2i in JOINTS:
		if j.x == segment:
			bits |= with_children(j.y)
	return bits


func _make() -> ArrayMesh:
	# torso: pelvis plane y 1.0, neck plane y 1.56; the arms leave its sides at y 1.42 (ring 6, radius 0.19)
	_tube(0, Vector3(0, 1.0, 0), Vector3(0, 1.56, 0), [0.155, 0.16, 0.17, 0.18, 0.185, 0.19, 0.19, 0.13, 0.055], 2, 1, 0.15, 0.8)
	_tube(1, Vector3(0, 1.56, 0), Vector3(0, 1.78, 0), [0.055, 0.085, 0.097, 0.09, 0.05, 0.002], 0, -1, 0.2, 0.2)
	_tube(2, Vector3(0, 0.88, 0), Vector3(0, 1.0, 0), [0.17, 0.17, 0.155], -1, 0, 0.6, 0.2)
	_arm(3, 4, 5, -1.0)
	_arm(6, 7, 8, 1.0)
	_leg(9, 10, -1.0)
	_leg(11, 12, 1.0)
	_add_joint_caps()
	var mesh: ArrayMesh = ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2s
	arrays[Mesh.ARRAY_INDEX] = _idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _arm(upper: int, lower: int, hand: int, side: float) -> void:
	var y: float = 1.42
	_tube(upper, Vector3(0.17 * side, y, 0), Vector3(0.5 * side, y, 0), [0.058, 0.062, 0.058, 0.05], 0, lower, 0.2, 0.7)
	_tube(lower, Vector3(0.5 * side, y, 0), Vector3(0.76 * side, y, 0), [0.05, 0.05, 0.042, 0.038], upper, hand, 0.7, 0.3)
	_tube(hand, Vector3(0.76 * side, y, 0), Vector3(0.88 * side, y, 0), [0.04, 0.045, 0.035, 0.012], lower, -1, 0.3, 0.2)


func _leg(upper: int, lower: int, side: float) -> void:
	var x: float = 0.09 * side
	_tube(upper, Vector3(x, 0.88, 0), Vector3(x, 0.5, 0), [0.088, 0.085, 0.07, 0.058], 2, lower, 0.1, 0.6)
	_tube(lower, Vector3(x, 0.5, 0), Vector3(x, 0.05, 0), [0.058, 0.05, 0.04, 0.042, 0.05], upper, -1, 0.6, 0.9)


## A tube of rings from a to b, radii[i] per ring. partner_a / partner_b: the segment across that end plane, -1 = free
## end, closed by a plain disc of this segment. Caps for joints are added afterwards by _add_joint_caps().
func _tube(seg: int, a: Vector3, b: Vector3, radii: Array[float], partner_a: int, partner_b: int, wear_a: float, wear_b: float) -> void:
	var axis: Vector3 = (b - a).normalized()
	var ref: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.FORWARD
	var u: Vector3 = axis.cross(ref).normalized()
	var v: Vector3 = axis.cross(u).normalized()
	var rings: int = radii.size()
	var base: int = _verts.size()
	var ux: float = (float(seg) + 0.5) / 16.0
	for i: int in range(rings):
		var t: float = float(i) / float(rings - 1)
		var centre: Vector3 = a.lerp(b, t)
		var r: float = radii[i]
		var wear: float = lerpf(wear_a, wear_b, t)
		for s: int in range(SIDES + 1):
			var ang: float = TAU * float(s) / float(SIDES)
			var dir: Vector3 = u * cos(ang) + v * sin(ang)
			_verts.append(centre + dir * r)
			_norms.append(dir)
			_uvs.append(Vector2(float(s) / float(SIDES) * 0.2 + 0.2 * float(seg % 4), t * 0.2 + 0.2 * float(seg / 4)))
			_uv2s.append(Vector2(ux, clampf(wear * (0.75 + 0.25 * sin(ang * 2.0 + float(seg))), 0.0, 0.9)))
	var stride: int = SIDES + 1
	for i: int in range(rings - 1):
		for s: int in range(SIDES):
			var i0: int = base + i * stride + s
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			_idx.append_array([i0, i2, i1, i1, i2, i3])
	if partner_a < 0:
		_disc(seg, a, -axis, u, v, radii[0], 0.1, false, -1)
	if partner_b < 0:
		_disc(seg, b, axis, u, v, radii[rings - 1], 0.1, false, -1)
	_ends[seg] = {"a": a, "b": b, "axis": axis, "u": u, "v": v, "ra": radii[0], "rb": radii[rings - 1],
		"pa": partner_a, "pb": partner_b}


## Disc at `centre` facing `normal`. cap = true: UV2.y marks a stump cap facing `partner`; lifted 3 mm so it never z-fights.
func _disc(seg: int, centre: Vector3, normal: Vector3, u: Vector3, v: Vector3, radius: float, wear: float, cap: bool, partner: int) -> void:
	var lift: Vector3 = normal * (CAP_LIFT if cap else 0.0)
	var c: int = _verts.size()
	var uy: float = wear
	if cap:
		uy = 1.0 + (float(partner) + 0.5) / 16.0
	var ux: float = (float(seg) + 0.5) / 16.0
	_verts.append(centre + lift)
	_norms.append(normal)
	_uvs.append(Vector2(0.5, 0.5))
	_uv2s.append(Vector2(ux, uy))
	for s: int in range(SIDES + 1):
		var ang: float = TAU * float(s) / float(SIDES)
		var dir: Vector3 = u * cos(ang) + v * sin(ang)
		_verts.append(centre + lift + dir * radius)
		_norms.append(normal)
		_uvs.append(Vector2(0.5 + 0.5 * cos(ang), 0.5 + 0.5 * sin(ang)))
		_uv2s.append(Vector2(ux, uy))
	var winding: float = normal.dot(u.cross(v))
	for s: int in range(SIDES):
		if winding > 0.0:
			_idx.append_array([c, c + 2 + s, c + 1 + s])
		else:
			_idx.append_array([c, c + 1 + s, c + 2 + s])


## Every joint gets two caps, one per side. A segment whose tube ends at the joint plane closes that end with its own
## cap (facing away from the segment). A segment whose surface runs past the joint (the torso beside an arm) gets its
## cap on its wall, in the partner's end plane, facing the partner.
func _add_joint_caps() -> void:
	for j: Vector2i in JOINTS:
		_cap_for(j.x, j.y)
		_cap_for(j.y, j.x)


func _cap_for(seg: int, partner: int) -> void:
	var e: Dictionary = _ends[seg]
	var axis: Vector3 = e["axis"]
	var u: Vector3 = e["u"]
	var v: Vector3 = e["v"]
	var a: Vector3 = e["a"]
	var b: Vector3 = e["b"]
	var ra: float = e["ra"]
	var rb: float = e["rb"]
	var e_pa: int = e["pa"]
	var e_pb: int = e["pb"]
	if e_pa == partner:
		_disc(seg, a, -axis, u, v, ra, 0.1, true, partner)
		return
	if e_pb == partner:
		_disc(seg, b, axis, u, v, rb, 0.1, true, partner)
		return
	var pe: Dictionary = _ends[partner]
	var paxis: Vector3 = pe["axis"]
	var pu: Vector3 = pe["u"]
	var pv: Vector3 = pe["v"]
	var p_pa: int = pe["pa"]
	if p_pa == seg:
		var pa: Vector3 = pe["a"]
		var pra: float = pe["ra"]
		_disc(seg, pa + paxis * WALL_DEPTH, paxis, pu, pv, pra, 0.1, true, partner)
	else:
		var pb: Vector3 = pe["b"]
		var prb: float = pe["rb"]
		_disc(seg, pb - paxis * WALL_DEPTH, -paxis, pu, pv, prb, 0.1, true, partner)


## Albedo atlas for the test body: one 20 x 20 cell per segment (see the UVs of _tube): tunic, sleeves, skin, hose, boots.
static func make_albedo() -> ImageTexture:
	var colors: Array[Color] = [
		Color(0.36, 0.27, 0.19), Color(0.62, 0.45, 0.36), Color(0.2, 0.19, 0.2),
		Color(0.36, 0.27, 0.19), Color(0.44, 0.34, 0.24), Color(0.62, 0.45, 0.36),
		Color(0.36, 0.27, 0.19), Color(0.44, 0.34, 0.24), Color(0.62, 0.45, 0.36),
		Color(0.2, 0.19, 0.2), Color(0.14, 0.11, 0.09), Color(0.2, 0.19, 0.2), Color(0.14, 0.11, 0.09)]
	var img: Image = Image.create(100, 100, false, Image.FORMAT_RGB8)
	img.fill(Color(0.3, 0.3, 0.3))
	for seg: int in range(SEGMENTS):
		var x0: int = (seg % 4) * 20
		var y0: int = (seg / 4) * 20
		for y: int in range(20):
			for x: int in range(20):
				var k: float = 0.88 + 0.24 * sin(float(x) * 1.7 + float(y) * 0.9 + float(seg)) * sin(float(y) * 2.3 - float(x) * 0.7)
				var c: Color = colors[seg]
				img.set_pixel(x0 + x, y0 + y, Color(c.r * k, c.g * k, c.b * k))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
