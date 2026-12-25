class_name MakeDressingProps
extends Node
## Builds the small procedural props of PM1-L2 (firewood, logs, stumps, straw, laundry, troughs, hurdles, signs, inn clutter)
## as one ArrayMesh per prop, one surface per shared material (assets/forged/materials), written to
## scenes/world/props/dressing/<name>.tscn (a Node3D with one MeshInstance3D; no new textures, shapes only).
## Run: python tools/gd.py tool res://tools/world/make_dressing_props.tscn
## Everything is deterministic (hash, no RNG). Metres, origin at the foot of the prop, long axis along X, front along +Z.

const OUT_DIR: String = "res://scenes/world/props/dressing/"
const MAT_DIR: String = "res://assets/forged/materials/"

var _surf: Dictionary = {}        # Material -> SurfaceTool
var _smooth: Dictionary = {}      # Material -> true: surfaces whose normals are generated smooth (soft_blob)
var _mats: Dictionary = {}
var _tris: int = 0
var _written: int = 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_make_web_material()
	_make_stain_material()
	_make_decal_materials()
	var props: Dictionary[String, Callable] = {
		"firewood_stack": _firewood_stack, "firewood_stack_big": _firewood_big, "log_pile": _log_pile,
		"fallen_log_1": _fallen_log_a, "fallen_log_2": _fallen_log_b, "stump_1": _stump_a, "stump_2": _stump_b,
		"branch_pile": _branch_pile, "straw_patch": _straw_patch, "straw_heap": _straw_heap, "trough": _trough,
		"hurdle": _hurdle, "laundry_line": _laundry_line, "garden_bed": _garden_bed, "wheelbarrow": _wheelbarrow,
		"sacks": _sacks, "sack_one": _sack_one, "tool_pitchfork": _tool_fork, "tool_rake": _tool_rake, "tool_spade": _tool_spade,
		"sign_inn": _sign_inn, "sign_smith": _sign_smith, "droppings": _droppings, "crockery_shards": _crockery,
		"chamber_pot": _chamber_pot, "straw_mattress": _straw_mattress, "inn_mug": _inn_mug, "inn_table_plate": _inn_plate, "inn_bucket": _inn_bucket, "straw_floor": _straw_floor, "straw_clump": _straw_clump, "tallow_stub": _tallow_stub, "web_corner": _web_corner,
		"stain_1": _stain_a, "stain_2": _stain_b, "milestone": _milestone, "stile": _stile, "coal_heap": _coal_heap,
		"drying_rack": _drying_rack, "wall_pegs": _wall_pegs, "plank_stack": _plank_stack, "grave_mound": _grave_mound,
		"low_wall": _low_wall, "rubble": _rubble, "cart_broken": _cart_broken, "puddle_mud": _puddle_mud,
		"nettles": _nettles, "boards_leaning": _boards_leaning,
		"pollard": _pollard, "pollard_bare": _pollard_bare, "hen_coop": _hen_coop, "midden": _midden, "dirt_path": _dirt_path,
		"dirt_path_long": _dirt_path_long, "bean_poles": _bean_poles, "cabbage_rows": _cabbage_rows, "woodshed": _woodshed,
	}
	var ok: bool = true
	for key: String in props.keys():
		_surf.clear()
		_smooth.clear()
		_tris = 0
		var builder: Callable = props[key]
		builder.call()
		ok = _save(key) and ok
	print("[PROPS] written=%d ok=%s" % [_written, ok])
	get_tree().quit(0 if ok else 1)


# ------------------------------------------------------------------------------------------------ helpers
func _m(mat_name: String) -> Material:
	if not _mats.has(mat_name):
		var path: String = mat_name if mat_name.begins_with("res://") else MAT_DIR + mat_name + ".tres"
		_mats[mat_name] = load(path)
	var out: Material = _mats[mat_name]
	return out


static func h01(a: int, b: int = 0, c: int = 0) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


func _st(mat: String) -> SurfaceTool:
	var m: Material = _m(mat)
	if not _surf.has(m):
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surf[m] = st
	var out: SurfaceTool = _surf[m]
	return out


func _uv(p: Vector3, n: Vector3) -> Vector2:
	var a: Vector3 = n.abs()
	if a.y >= a.x and a.y >= a.z:
		return Vector2(p.x, p.z)
	if a.x >= a.z:
		return Vector2(p.z, p.y)
	return Vector2(p.x, p.y)


## A flat triangle of a round body (cyl, blob). Its corners run clockwise seen from outside, which is Godot's front, and its
## normal points out of that front.
func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	_tri_n(st, a, b, c, (c - a).cross(b - a).normalized())


## A flat triangle of a box or a sheet, its corners clockwise seen from outside. Its normal points in, away from its front.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(_uv(p, n))
		st.add_vertex(p)
	_tris += 1


## A triangle with an explicit normal (for faces whose winding must differ from the normal the cross product gives).
func _tri_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(_uv(p, n))
		st.add_vertex(p)
	_tris += 1


## A flat quad, its corners clockwise seen from outside.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)


func _basis(euler_deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z)))


## Box centred at `c`, size `s`, turned by Euler degrees.
func box(mat: String, c: Vector3, s: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var st: SurfaceTool = _st(mat)
	var b: Basis = _basis(rot)
	var h: Vector3 = s * 0.5
	var v: Array[Vector3] = []
	for i: int in range(8):
		v.append(c + b * Vector3(h.x if (i & 1) else -h.x, h.y if (i & 2) else -h.y, h.z if (i & 4) else -h.z))
	_quad(st, v[1], v[5], v[7], v[3])   # +x
	_quad(st, v[4], v[0], v[2], v[6])   # -x
	_quad(st, v[2], v[3], v[7], v[6])   # +y
	_quad(st, v[0], v[4], v[5], v[1])   # -y
	_quad(st, v[4], v[6], v[7], v[5])   # +z
	_quad(st, v[0], v[1], v[3], v[2])   # -z


## Cylinder along local Y, from `c` (centre of the base), radii at the bottom and the top, turned by Euler degrees.
## A negative `h` runs down from `c`; its faces look out all the same.
func cyl(mat: String, c: Vector3, r0: float, r1: float, h: float, rot: Vector3 = Vector3.ZERO, sides: int = 7, caps: bool = true, wob: float = 0.0, seed_v: int = 0) -> void:
	var st: SurfaceTool = _st(mat)
	var b: Basis = _basis(rot)
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for i: int in range(sides):
		var a: float = TAU * float(i) / float(sides)
		var j: float = 1.0 + wob * (h01(seed_v, i, 1) - 0.5)
		ring0.append(c + b * Vector3(cos(a) * r0 * j, 0.0, sin(a) * r0 * j))
		ring1.append(c + b * Vector3(cos(a) * r1 * j, h, sin(a) * r1 * j))
	for i: int in range(sides):
		var k: int = (i + 1) % sides
		if h < 0.0:
			_face(st, ring0[i], ring1[i], ring1[k])
			_face(st, ring0[i], ring1[k], ring0[k])
		else:
			_face(st, ring0[i], ring0[k], ring1[k])
			_face(st, ring0[i], ring1[k], ring1[i])
	if caps:
		var top: Vector3 = c + b * Vector3(0.0, h, 0.0)
		var bot: Vector3 = c
		for i: int in range(sides):
			var k: int = (i + 1) % sides
			# PM1-R4-F: the caps wound the wrong way and were culled (firewood stacks showed hollow, black-and-white zigzag ends)
			_tri_n(st, top, ring1[i], ring1[k], b * Vector3.UP)
			_tri_n(st, bot, ring0[k], ring0[i], b * Vector3.DOWN)


## Lumpy ellipsoid blob centred at `c` with radii `r`.
func blob(mat: String, c: Vector3, r: Vector3, rot: Vector3 = Vector3.ZERO, rows: int = 4, sides: int = 7, lump: float = 0.15, seed_v: int = 0) -> void:
	var st: SurfaceTool = _st(mat)
	var b: Basis = _basis(rot)
	var grid: Array = []
	for i: int in range(rows + 1):
		var ph: float = PI * float(i) / float(rows)
		var line: Array[Vector3] = []
		for j: int in range(sides):
			var th: float = TAU * float(j) / float(sides)
			var jit: float = 1.0 + lump * (h01(seed_v, i, j) - 0.5) * 2.0
			if i == 0 or i == rows:
				jit = 1.0
			var p: Vector3 = Vector3(sin(ph) * cos(th) * r.x, cos(ph) * r.y, sin(ph) * sin(th) * r.z) * jit
			line.append(c + b * p)
		grid.append(line)
	for i: int in range(rows):
		var l0: Array = grid[i]
		var l1: Array = grid[i + 1]
		for j: int in range(sides):
			var k: int = (j + 1) % sides
			var a0: Vector3 = l0[j]
			var a1: Vector3 = l0[k]
			var b0: Vector3 = l1[j]
			var b1: Vector3 = l1[k]
			if i == 0:
				_face(st, a0, b0, b1)
			elif i == rows - 1:
				_face(st, a0, b0, a1)
			else:
				_face(st, a0, b1, a1)
				_face(st, a0, b0, b1)


static func _spow(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)


## Smooth-shaded lumpy soft body (mattress, blanket, pillow, straw mound): a superellipsoid with half-extents `h`
## (boxy when `boxy` < 1), low-frequency sine lumps of relative size `lump`, edges pulled down by `droop` (x: long
## edges, z: short edges, y: dip of the middle). Normals are generated smooth, so it never reads faceted.
func soft_blob(mat: String, c: Vector3, h: Vector3, rot: Vector3, rows: int, sides: int, boxy: float, lump: float, seed_v: int, droop: Vector3 = Vector3.ZERO, clip_y: float = -1000.0) -> void:
	var st: SurfaceTool = _st(mat)
	_smooth[_m(mat)] = true
	var b: Basis = _basis(rot)
	var ph1: float = h01(seed_v, 1) * TAU
	var ph2: float = h01(seed_v, 2) * TAU
	var ph3: float = h01(seed_v, 3) * TAU
	var grid: Array = []
	for i: int in range(rows + 1):
		var phi: float = PI * float(i) / float(rows)
		var line: Array[Vector3] = []
		for j: int in range(sides + 1):
			var th: float = TAU * float(j % sides) / float(sides)
			var ux: float = _spow(sin(phi), boxy) * _spow(cos(th), boxy)
			var uy: float = _spow(cos(phi), boxy)
			var uz: float = _spow(sin(phi), boxy) * _spow(sin(th), boxy)
			var n: float = sin(ux * 5.0 + ph1) * 0.5 + sin(uz * 6.5 + ph2) * 0.35 + sin((ux + uz) * 9.0 + ph3) * 0.15
			var k: float = 1.0 + lump * n * (0.35 + 0.65 * maxf(uy, 0.0))
			var p: Vector3 = Vector3(ux * h.x, uy * h.y, uz * h.z) * k
			if uy > 0.0:
				p.y -= droop.x * pow(absf(ux), 4.0) + droop.z * pow(absf(uz), 4.0) + droop.y * (1.0 - ux * ux) * (1.0 - uz * uz)
			p.y = maxf(p.y, clip_y)
			line.append(c + b * p)
		grid.append(line)
	for i: int in range(rows):
		var l0: Array = grid[i]
		var l1: Array = grid[i + 1]
		for j: int in range(sides):
			var a: Vector3 = l0[j]
			var d: Vector3 = l0[j + 1]
			var cc: Vector3 = l1[j + 1]
			var bb: Vector3 = l1[j]
			var uv_a: Vector2 = Vector2(float(j) / float(sides), float(i) / float(rows))
			var du: Vector2 = Vector2(1.0 / float(sides), 0.0)
			var dv: Vector2 = Vector2(0.0, 1.0 / float(rows))
			if i > 0:
				_vtx(st, a, uv_a)
				_vtx(st, cc, uv_a + du + dv)
				_vtx(st, d, uv_a + du)
				_tris += 1
			if i < rows - 1:
				_vtx(st, a, uv_a)
				_vtx(st, bb, uv_a + dv)
				_vtx(st, cc, uv_a + du + dv)
				_tris += 1


func _vtx(st: SurfaceTool, p: Vector3, uv: Vector2) -> void:
	st.set_smooth_group(0)
	st.set_normal(Vector3.UP)      # placeholder: generate_normals replaces it
	st.set_uv(uv)
	st.add_vertex(p)


## A flat blade of straw lying on the floor: three short segments with a small bend each, tapered at both ends.
## `dome_h` / `dome_r`: the blade follows a mound of that height and radius around the prop origin (0 = flat floor).
func _blade(mat: String, c: Vector3, yaw: float, len: float, wid: float, bend: float, dome_h: float = 0.0, dome_r: float = 1.0) -> void:
	var st: SurfaceTool = _st(mat)
	var a: float = yaw
	var p: Vector3 = c - Vector3(cos(a), 0.0, sin(a)) * len * 0.5
	var widths: Array[float] = [0.3, 1.0, 1.0, 0.3]
	var pts: Array[Vector3] = []
	var sides: Array[Vector3] = []
	for k: int in range(4):
		var q: Vector3 = p
		if dome_h > 0.0:
			var r: float = Vector2(q.x, q.z).length() / dome_r
			q.y = c.y + dome_h * maxf(1.0 - r * r, 0.0)
		pts.append(q)
		sides.append(Vector3(-sin(a), 0.0, cos(a)) * wid * 0.5 * widths[k])
		a += bend * (1.0 if k % 2 == 0 else -0.6)
		p += Vector3(cos(a), 0.0, sin(a)) * len / 3.0
	for k: int in range(3):
		_up_tri(st, pts[k] - sides[k], pts[k] + sides[k], pts[k + 1] + sides[k + 1])
		_up_tri(st, pts[k] - sides[k], pts[k + 1] + sides[k + 1], pts[k + 1] - sides[k + 1])


## An up-facing triangle (Godot front faces are clockwise seen from the front) with an up normal, for floor straw.
func _up_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	var p1: Vector3 = b
	var p2: Vector3 = c
	if n.y > 0.0:
		p1 = c
		p2 = b
	for p: Vector3 in [a, p1, p2]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(p.x, p.z))
		st.add_vertex(p)
	_tris += 1


## Irregular up-facing polygon fan on the floor (trodden straw underlay).
func ground_poly(mat: String, c: Vector3, rad: float, n: int, seed_v: int, squash: float = 1.0) -> void:
	var st: SurfaceTool = _st(mat)
	var ring: Array[Vector3] = []
	for i: int in range(n):
		var a: float = TAU * float(i) / float(n)
		var rr: float = rad * (0.55 + 0.45 * h01(seed_v, i, 7))
		ring.append(c + Vector3(cos(a) * rr, 0.0, sin(a) * rr * squash))
	for i: int in range(n):
		_up_tri(st, c, ring[(i + 1) % n], ring[i])


## A flat quad in the XZ plane (up-facing), irregular polygon fan for stains. Both faces drawn.
func flat_poly(mat: String, c: Vector3, rad: float, n: int, seed_v: int, squash: float = 1.0) -> void:
	var st: SurfaceTool = _st(mat)
	var ring: Array[Vector3] = []
	for i: int in range(n):
		var a: float = TAU * float(i) / float(n)
		var rr: float = rad * (0.55 + 0.45 * h01(seed_v, i, 7))
		ring.append(c + Vector3(cos(a) * rr, 0.0, sin(a) * rr * squash))
	for i: int in range(n):
		var k: int = (i + 1) % n
		_tri(st, c, ring[i], ring[k])


## A torn scrap: the rim jumps between deep notches and long tongues, so no circle or ellipse reads from any distance.
func ragged_poly(mat: String, c: Vector3, rad: float, n: int, seed_v: int, squash: float = 1.0) -> void:
	var st: SurfaceTool = _st(mat)
	var ring: Array[Vector3] = []
	for i: int in range(n):
		var a: float = TAU * float(i) / float(n)
		var reach: float = 1.25 if i % 2 == 0 else 0.6
		var rr: float = rad * reach * (0.35 + 0.85 * h01(seed_v, i, 7))
		ring.append(c + Vector3(cos(a) * rr, 0.0, sin(a) * rr * squash))
	for i: int in range(n):
		var k: int = (i + 1) % n
		_tri(st, c, ring[i], ring[k])


## PM1-R3-W: a feathered decal that sits in the ground. Three rings: a solid core, a mid ring, a rim at alpha 0, so no polygon
## outline shows. The vertex colour carries the alpha; `peak` is the core opacity. Up-facing, normal UP.
func soft_poly(mat: String, c: Vector3, rad: float, n: int, seed_v: int, squash: float = 1.0, peak: float = 1.0) -> void:
	var st: SurfaceTool = _st(mat)
	var core: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var rim: Array[Vector3] = []
	for i: int in range(n):
		var a: float = TAU * float(i) / float(n)
		var wob: float = 0.72 + 0.28 * h01(seed_v, i, 7)
		var rr: float = rad * wob
		core.append(c + Vector3(cos(a) * rr * 0.45, 0.0, sin(a) * rr * 0.45 * squash))
		mid.append(c + Vector3(cos(a) * rr * 0.78, 0.0, sin(a) * rr * 0.78 * squash))
		rim.append(c + Vector3(cos(a) * rr * 1.12, 0.0, sin(a) * rr * 1.12 * squash))
	for i: int in range(n):
		var k: int = (i + 1) % n
		_soft_tri(st, c, core[i], core[k], peak, peak, peak)
		_soft_tri(st, core[i], mid[i], mid[k], peak, peak * 0.65, peak * 0.65)
		_soft_tri(st, core[i], mid[k], core[k], peak, peak * 0.65, peak)
		_soft_tri(st, mid[i], rim[i], rim[k], peak * 0.65, 0.0, 0.0)
		_soft_tri(st, mid[i], rim[k], mid[k], peak * 0.65, 0.0, peak * 0.65)


func _soft_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, aa: float, ab: float, ac: float) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	var pts: Array[Vector3] = [a, b, c]
	var als: Array[float] = [aa, ab, ac]
	if n.y > 0.0:
		pts = [a, c, b]
		als = [aa, ac, ab]
	for j: int in range(3):
		st.set_color(Color(1.0, 1.0, 1.0, als[j]))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(pts[j].x, pts[j].z) * 0.25)
		st.add_vertex(pts[j])
	_tris += 1


func _make_decal_materials() -> void:
	# wet mud: the trodden ground darkened and cooled, textured with the mud albedo; water: dark sky mirror, glossy, faint
	var tex: Texture2D = load("res://assets/forged/textures/tex_mud/albedo.png")
	var defs: Dictionary = {
		"decal_earth": [Color(0.62, 0.55, 0.46, 0.85), 0.92, 0.1, tex],
		"decal_mud": [Color(0.44, 0.38, 0.32, 0.7), 0.45, 0.5, tex],
		"decal_water": [Color(0.27, 0.31, 0.35, 0.5), 0.04, 0.9, null],
		"decal_stain": [Color(0.12, 0.09, 0.07, 0.5), 0.55, 0.4, tex],
	}
	for key: String in defs.keys():
		var d: Array = defs[key]
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.resource_name = "mat_" + key
		m.albedo_color = d[0]
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = d[1]
		m.metallic_specular = d[2]
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if d[3] != null:
			m.albedo_texture = d[3]
		ResourceSaver.save(m, OUT_DIR + "mat_" + key + ".tres")
		_mats[key] = load(OUT_DIR + "mat_" + key + ".tres")


func _save(prop_name: String) -> bool:
	var mesh: ArrayMesh = ArrayMesh.new()
	for m: Material in _surf.keys():
		var st: SurfaceTool = _surf[m]
		if _smooth.has(m):
			st.generate_normals()
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var root: Node3D = Node3D.new()
	root.name = prop_name.to_pascal_case()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	if _is_saved(prop_name, mesh):
		root.free()
		print("[PROPS] %s tris=%d unchanged" % [prop_name, _tris])
		return true
	var packed: PackedScene = PackedScene.new()
	packed.pack(root)
	var err: int = ResourceSaver.save(packed, OUT_DIR + prop_name + ".tscn")
	root.free()
	print("[PROPS] %s tris=%d surfaces=%d err=%d" % [prop_name, _tris, mesh.get_surface_count(), err])
	_written += 1
	return err == OK


## True when the prop's file already holds this mesh: it is left alone, because saving gives a scene new random ids.
func _is_saved(prop_name: String, mesh: ArrayMesh) -> bool:
	var path: String = OUT_DIR + prop_name + ".tscn"
	if not ResourceLoader.exists(path):
		return false
	var root: Node = (load(path) as PackedScene).instantiate()
	var part: MeshInstance3D = root.get_node_or_null("Mesh") as MeshInstance3D
	var old: ArrayMesh = part.mesh as ArrayMesh if part != null else null
	root.free()
	if old == null or old.get_surface_count() != mesh.get_surface_count():
		return false
	for s: int in range(mesh.get_surface_count()):
		if old.surface_get_material(s) != mesh.surface_get_material(s) or old.surface_get_arrays(s) != mesh.surface_get_arrays(s):
			return false
	return true


func _make_web_material() -> void:
	# PM1-R3-F: a soft, dusty, semi-transparent card (assets/forged/textures/tex_web/web.png), not a wireframe
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.resource_name = "mat_dressing_web"
	m.albedo_color = Color(0.72, 0.70, 0.64, 1.0)
	m.albedo_texture = load("res://assets/forged/textures/tex_web/web.png") as Texture2D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ResourceSaver.save(m, OUT_DIR + "mat_dressing_web.tres")
	_mats["web"] = load(OUT_DIR + "mat_dressing_web.tres")


func _make_stain_material() -> void:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.resource_name = "mat_dressing_stain"
	m.albedo_color = Color(0.07, 0.045, 0.03, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.35
	m.metallic_specular = 0.6
	ResourceSaver.save(m, OUT_DIR + "mat_dressing_stain.tres")
	_mats["stain"] = load(OUT_DIR + "mat_dressing_stain.tres")


# ------------------------------------------------------------------------------------------------ firewood and logs
func _firewood(cols: int, rows: int, len: float, rr: float, seed_v: int) -> void:
	for r: int in range(rows):
		for c: int in range(cols):
			var jx: float = (h01(seed_v, r, c) - 0.5) * 0.02
			var x: float = (float(c) - float(cols - 1) * 0.5) * rr * 2.05 + (rr if r % 2 == 1 else 0.0) * 0.0
			var rad: float = rr * (0.8 + 0.4 * h01(seed_v, c, r + 9))
			cyl("mat_timber" if h01(seed_v, c, r) < 0.6 else "mat_bark", Vector3(x + jx, rr + r * rr * 1.9, len * 0.5 + (h01(seed_v, r, c + 5) - 0.5) * 0.08),
					rad, rad * 0.95, len, Vector3(-90.0, 0.0, 0.0), 6, true, 0.15, seed_v + r * 13 + c)
	# two stakes at the ends
	box("mat_timber", Vector3(-(cols * rr * 1.05), rows * rr * 0.95, len * 0.5), Vector3(0.07, rows * rr * 1.9 + 0.1, 0.07))
	box("mat_timber", Vector3((cols * rr * 1.05), rows * rr * 0.95, len * 0.5), Vector3(0.07, rows * rr * 1.9 + 0.1, 0.07))


func _firewood_stack() -> void:
	_firewood(9, 5, 0.5, 0.075, 3)


func _firewood_big() -> void:
	_firewood(14, 8, 0.55, 0.08, 11)


func _log_pile() -> void:
	var seed_v: int = 21
	for i: int in range(10):
		var row: int = 0 if i < 4 else (1 if i < 7 else (2 if i < 9 else 3))
		var col: int = i if i < 4 else (i - 4 if i < 7 else (i - 7 if i < 9 else 0))
		var per: int = 4 if row == 0 else (3 if row == 1 else (2 if row == 2 else 1))
		var x: float = (float(col) - float(per - 1) * 0.5) * 0.36
		var y: float = 0.17 + row * 0.3
		cyl("mat_bark", Vector3(x, y, 0.0), 0.17, 0.15, 2.2, Vector3(-90.0 + (h01(seed_v, i) - 0.5) * 6.0, 0.0, (h01(seed_v, i, 2) - 0.5) * 4.0), 7, true, 0.12, seed_v + i)


func _log(mat: String, len: float, r0: float, r1: float, seed_v: int, tilt: float) -> void:
	cyl(mat, Vector3(-len * 0.5, r0 * 0.85, 0.0), r0, r1, len, Vector3(0.0, 0.0, -90.0 + tilt), 8, true, 0.12, seed_v)


func _fallen_log_a() -> void:
	_log("mat_bark_dead", 3.2, 0.26, 0.2, 31, 1.5)
	# broken branch stubs
	cyl("mat_bark_dead", Vector3(-1.1, 0.35, 0.08), 0.05, 0.03, 0.55, Vector3(-48.0, 10.0, 0.0), 5)
	cyl("mat_bark_dead", Vector3(-2.2, 0.32, -0.06), 0.045, 0.025, 0.45, Vector3(52.0, -20.0, 0.0), 5)
	blob("mat_moss", Vector3(-1.6, 0.44, 0.02), Vector3(0.9, 0.08, 0.2), Vector3.ZERO, 3, 7, 0.3, 4)


func _fallen_log_b() -> void:
	_log("mat_bark", 2.4, 0.2, 0.16, 37, -2.0)
	_log("mat_bark", 1.7, 0.14, 0.11, 38, 2.0)


func _stump_a() -> void:
	cyl("mat_timber", Vector3(0.0, 0.0, 0.0), 0.32, 0.26, 0.5, Vector3.ZERO, 9, false, 0.12, 41)
	cyl("mat_timber", Vector3(0.0, 0.5, 0.0), 0.26, 0.24, 0.02, Vector3.ZERO, 9, true, 0.1, 41)
	for i: int in range(4):
		var a: float = float(i) * 1.7 + 0.4
		cyl("mat_timber", Vector3(cos(a) * 0.24, 0.0, sin(a) * 0.24), 0.07, 0.03, 0.3, Vector3(sin(a) * 55.0, 0.0, -cos(a) * 55.0), 5)


func _stump_b() -> void:
	cyl("mat_bark_dead", Vector3.ZERO, 0.24, 0.2, 0.28, Vector3.ZERO, 8, false, 0.2, 43)
	cyl("mat_timber", Vector3(0.0, 0.28, 0.0), 0.2, 0.18, 0.02, Vector3.ZERO, 8, true, 0.2, 43)
	blob("mat_moss", Vector3(0.1, 0.1, 0.12), Vector3(0.14, 0.06, 0.12), Vector3.ZERO, 3, 6, 0.3, 5)


func _branch_pile() -> void:
	for i: int in range(9):
		var a: float = h01(51, i) * TAU
		var l: float = 0.7 + h01(52, i) * 0.9
		cyl("mat_bark_dead", Vector3(cos(a) * 0.15, 0.05 + 0.04 * float(i % 3), sin(a) * 0.15), 0.025, 0.012, l,
				Vector3((h01(53, i) - 0.5) * 30.0 + 80.0, rad_to_deg(a), (h01(54, i) - 0.5) * 30.0), 4, false)


# ------------------------------------------------------------------------------------------------ straw and debris
func _straw_stick(c: Vector3, yaw: float, len: float, tilt: float) -> void:
	box("mat_hay", c, Vector3(len, 0.008, 0.013), Vector3(tilt, yaw, 0.0))


func _straw_patch() -> void:
	# trodden straw: a few torn scraps of bed and loose stalks reaching past them (VIS-36: never a round mat)
	ragged_poly("mat_hay", Vector3(0.0, 0.006, 0.0), 0.5, 18, 61, 0.62)
	ragged_poly("mat_hay", Vector3(0.38, 0.008, 0.22), 0.3, 10, 62, 0.75)
	ragged_poly("mat_hay", Vector3(-0.42, 0.007, -0.2), 0.24, 8, 63, 0.7)
	ragged_poly("mat_hay", Vector3(0.62, 0.009, -0.26), 0.13, 6, 64, 0.8)
	for i: int in range(20):
		var a: float = h01(61, i) * TAU
		var d: float = sqrt(h01(62, i)) * 0.85
		_straw_stick(Vector3(cos(a) * d, 0.014 + 0.008 * float(i % 3), sin(a) * d * 0.8), h01(63, i) * 360.0, 0.22 + h01(64, i) * 0.22, (h01(65, i) - 0.5) * 14.0)


func _straw_heap() -> void:
	blob("mat_hay", Vector3(0.0, 0.18, 0.0), Vector3(0.7, 0.26, 0.55), Vector3(0.0, 20.0, 0.0), 4, 8, 0.2, 7)
	flat_poly("mat_hay", Vector3(0.0, 0.006, 0.0), 1.1, 12, 66, 0.85)
	for i: int in range(18):
		var a: float = h01(66, i) * TAU
		var d: float = 0.3 + h01(67, i) * 0.7
		_straw_stick(Vector3(cos(a) * d, 0.03 + 0.14 * (1.0 - d), sin(a) * d * 0.8), h01(69, i) * 360.0, 0.3 + h01(70, i) * 0.3, (h01(71, i) - 0.5) * 30.0)


func _droppings() -> void:
	for i: int in range(11):
		var a: float = h01(81, i) * TAU
		var d: float = h01(82, i) * 0.22
		blob("mat_black", Vector3(cos(a) * d, 0.006, sin(a) * d), Vector3(0.012, 0.006, 0.006), Vector3(0.0, h01(83, i) * 360.0, 0.0), 2, 5, 0.1, i)
	soft_poly("decal_mud", Vector3(0.0, 0.004, 0.0), 0.3, 9, 85, 0.8, 1.0)


func _crockery() -> void:
	for i: int in range(7):
		var a: float = h01(91, i) * TAU
		var d: float = h01(92, i) * 0.32
		var s: float = 0.04 + h01(93, i) * 0.05
		var c: Vector3 = Vector3(cos(a) * d, 0.012, sin(a) * d)
		var st: SurfaceTool = _st("mat_clay")
		var yaw: float = h01(94, i) * TAU
		var p0: Vector3 = c + Vector3(cos(yaw), 0.0, sin(yaw)) * s
		var p1: Vector3 = c + Vector3(cos(yaw + 2.2), 0.012, sin(yaw + 2.2)) * s * 0.8
		var p2: Vector3 = c + Vector3(cos(yaw + 4.1), 0.0, sin(yaw + 4.1)) * s * 0.7
		_tri(st, p0, p1, p2)
		_tri(st, p0, p2, p1)


func _coal_heap() -> void:
	blob("mat_black", Vector3(0.0, 0.12, 0.0), Vector3(0.5, 0.17, 0.42), Vector3.ZERO, 4, 8, 0.3, 91)
	for i: int in range(10):
		var a: float = h01(95, i) * TAU
		blob("mat_black", Vector3(cos(a) * 0.55, 0.03, sin(a) * 0.5), Vector3(0.05, 0.03, 0.04), Vector3(0.0, 40.0 * float(i), 0.0), 2, 5, 0.25, i)


func _puddle_mud() -> void:
	soft_poly("decal_mud", Vector3(0.0, 0.01, 0.0), 1.0, 14, 97, 0.7, 1.0)
	soft_poly("decal_water", Vector3(0.0, 0.016, 0.0), 0.7, 14, 98, 0.7, 1.0)


func _rubble() -> void:
	for i: int in range(9):
		var a: float = h01(101, i) * TAU
		var d: float = sqrt(h01(102, i)) * 0.5
		# boxes, not blobs: broken stone has flat faces and sharp edges
		var sz: Vector3 = Vector3(0.16 + 0.16 * h01(103, i), 0.1 + 0.08 * h01(104, i), 0.16 + 0.14 * h01(105, i))
		box("mat_church_stone" if i % 3 != 0 else "mat_rock", Vector3(cos(a) * d, sz.y * 0.5 - 0.01, sin(a) * d), sz,
				Vector3((h01(107, i) - 0.5) * 24.0, h01(106, i) * 360.0, (h01(108, i) - 0.5) * 24.0))


# ------------------------------------------------------------------------------------------------ farm and yard
func _trough() -> void:
	# a hewn trough with water, on two trestles
	box("mat_planks", Vector3(0.0, 0.42, 0.0), Vector3(1.9, 0.06, 0.55))
	box("mat_planks", Vector3(0.0, 0.62, 0.28), Vector3(1.9, 0.35, 0.06))
	box("mat_planks", Vector3(0.0, 0.62, -0.28), Vector3(1.9, 0.35, 0.06))
	box("mat_planks", Vector3(0.95, 0.62, 0.0), Vector3(0.06, 0.35, 0.55))
	box("mat_planks", Vector3(-0.95, 0.62, 0.0), Vector3(0.06, 0.35, 0.55))
	box("mat_timber", Vector3(0.65, 0.21, 0.0), Vector3(0.1, 0.42, 0.5))
	box("mat_timber", Vector3(-0.65, 0.21, 0.0), Vector3(0.1, 0.42, 0.5))
	soft_poly("decal_water", Vector3(0.0, 0.7, 0.0), 0.42, 8, 107, 0.4)


func _hurdle() -> void:
	# wattle panel 2 m wide, 0.95 m high
	var stakes: int = 7
	for i: int in range(stakes):
		var x: float = -1.0 + 2.0 * float(i) / float(stakes - 1)
		box("mat_timber", Vector3(x, 0.47, 0.0), Vector3(0.045, 0.95 + 0.06 * h01(111, i), 0.045), Vector3(0.0, 0.0, (h01(112, i) - 0.5) * 4.0))
	for r: int in range(7):
		var y: float = 0.1 + float(r) * 0.125
		for i: int in range(stakes - 1):
			var x0: float = -1.0 + 2.0 * float(i) / float(stakes - 1)
			var z: float = 0.03 if (i + r) % 2 == 0 else -0.03
			box("mat_bark_dead", Vector3(x0 + 0.17, y, z), Vector3(0.36, 0.035, 0.03), Vector3(0.0, 0.0, (h01(113, i, r) - 0.5) * 6.0))


func _laundry_line() -> void:
	# two posts 4.4 m apart, a sagging rope, six cloths
	var span: float = 4.4
	for sx: float in [-span * 0.5, span * 0.5]:
		box("mat_timber", Vector3(sx, 1.15, 0.0), Vector3(0.1, 2.3, 0.1), Vector3(0.0, 0.0, 3.0 * signf(sx)))
	var n: int = 8
	var prev: Vector3 = Vector3(-span * 0.5, 2.1, 0.0)
	for i: int in range(1, n + 1):
		var t: float = float(i) / float(n)
		var p: Vector3 = Vector3(-span * 0.5 + span * t, 2.1 - 0.32 * sin(PI * t), 0.0)
		var mid: Vector3 = (prev + p) * 0.5
		var dir: Vector3 = p - prev
		box("mat_iron", mid, Vector3(dir.length() + 0.02, 0.012, 0.012), Vector3(0.0, 0.0, rad_to_deg(atan2(dir.y, dir.x))))
		prev = p
	var cloths: Array[Vector3] = [Vector3(0.9, 0.7, 0.35), Vector3(0.6, 0.45, 0.22), Vector3(0.75, 1.0, 0.3), Vector3(0.5, 0.9, 0.5), Vector3(0.8, 0.6, 0.3), Vector3(0.55, 0.8, 0.4)]
	for i: int in range(6):
		var t2: float = 0.12 + 0.76 * float(i) / 5.0
		var top_y: float = 2.1 - 0.32 * sin(PI * t2) - 0.02
		var w: float = 0.35 + 0.35 * h01(115, i)
		var hgt: float = 0.5 + 0.7 * h01(116, i)
		box("mat_cloth", Vector3(-span * 0.5 + span * t2, top_y - hgt * 0.5, 0.0), Vector3(w, hgt, 0.012), Vector3(0.0, (h01(117, i) - 0.5) * 12.0, (h01(118, i) - 0.5) * 6.0))
	cloths.clear()


func _garden_bed() -> void:
	# a raised plot 2.4 x 1.2 with cabbages and leeks in rows
	box("mat_ground_mud", Vector3(0.0, 0.09, 0.0), Vector3(2.4, 0.18, 1.2))
	for r: int in range(3):
		for c: int in range(5):
			var x: float = -0.96 + 0.48 * float(c)
			var z: float = -0.36 + 0.36 * float(r)
			if r == 1:
				cyl("mat_leaves", Vector3(x, 0.18, z), 0.015, 0.05, 0.42, Vector3((h01(121, r, c) - 0.5) * 20.0, 0.0, (h01(122, r, c) - 0.5) * 20.0), 5, false)
			else:
				blob("mat_leaves", Vector3(x, 0.27, z), Vector3(0.16, 0.12, 0.16), Vector3.ZERO, 3, 7, 0.2, r * 7 + c)
	box("mat_timber", Vector3(0.0, 0.1, 0.62), Vector3(2.5, 0.2, 0.05))
	box("mat_timber", Vector3(0.0, 0.1, -0.62), Vector3(2.5, 0.2, 0.05))
	box("mat_timber", Vector3(1.22, 0.1, 0.0), Vector3(0.05, 0.2, 1.3))
	box("mat_timber", Vector3(-1.22, 0.1, 0.0), Vector3(0.05, 0.2, 1.3))


func _wheelbarrow() -> void:
	box("mat_planks", Vector3(0.1, 0.5, 0.0), Vector3(0.9, 0.05, 0.6), Vector3(0.0, 0.0, 0.0))
	box("mat_planks", Vector3(0.1, 0.62, 0.3), Vector3(0.85, 0.28, 0.04), Vector3(8.0, 0.0, 0.0))
	box("mat_planks", Vector3(0.1, 0.62, -0.3), Vector3(0.85, 0.28, 0.04), Vector3(-8.0, 0.0, 0.0))
	box("mat_planks", Vector3(-0.35, 0.62, 0.0), Vector3(0.04, 0.28, 0.6))
	box("mat_planks", Vector3(0.58, 0.58, 0.0), Vector3(0.04, 0.2, 0.52))
	cyl("mat_timber", Vector3(0.7, 0.28, 0.0), 0.28, 0.28, 0.06, Vector3(90.0, 0.0, 0.0), 10, true)
	box("mat_timber", Vector3(-0.6, 0.55, 0.26), Vector3(0.95, 0.05, 0.05), Vector3(0.0, 0.0, -14.0))
	box("mat_timber", Vector3(-0.6, 0.55, -0.26), Vector3(0.95, 0.05, 0.05), Vector3(0.0, 0.0, -14.0))
	box("mat_timber", Vector3(-0.35, 0.25, 0.26), Vector3(0.05, 0.5, 0.05), Vector3(0.0, 0.0, 6.0))
	box("mat_timber", Vector3(-0.35, 0.25, -0.26), Vector3(0.05, 0.5, 0.05), Vector3(0.0, 0.0, 6.0))
	blob("mat_hay", Vector3(0.1, 0.7, 0.0), Vector3(0.38, 0.14, 0.24), Vector3.ZERO, 3, 7, 0.25, 131)


func _sack_at(c: Vector3, s: float, yaw: float, seed_v: int) -> void:
	blob("mat_cloth", c + Vector3(0.0, 0.28 * s, 0.0), Vector3(0.24, 0.3, 0.2) * s, Vector3(0.0, yaw, 0.0), 4, 8, 0.12, seed_v)
	cyl("mat_cloth", c + Vector3(0.0, 0.54 * s, 0.0), 0.1 * s, 0.07 * s, 0.1 * s, Vector3(0.0, yaw, 6.0), 6, true, 0.2, seed_v)
	cyl("mat_iron", c + Vector3(0.0, 0.56 * s, 0.0), 0.075 * s, 0.075 * s, 0.015, Vector3(0.0, yaw, 0.0), 6, false)


func _sacks() -> void:
	_sack_at(Vector3(-0.3, 0.0, 0.0), 1.0, 10.0, 1)
	_sack_at(Vector3(0.3, 0.0, 0.05), 1.05, 70.0, 2)
	_sack_at(Vector3(0.0, 0.0, 0.5), 0.9, 140.0, 3)
	blob("mat_cloth", Vector3(0.0, 0.84, 0.15), Vector3(0.25, 0.14, 0.34), Vector3(0.0, 90.0, 0.0), 3, 8, 0.12, 4)


func _sack_one() -> void:
	_sack_at(Vector3.ZERO, 1.0, 30.0, 5)


func _tool_fork() -> void:
	# a pitchfork leaning on a wall: +Z is the wall side, the tool leans 14 degrees towards it
	cyl("mat_timber", Vector3(0.0, 0.0, 0.0), 0.022, 0.02, 1.75, Vector3(14.0, 0.0, 0.0), 5)
	var tip: Vector3 = Vector3(0.0, 1.75 * cos(deg_to_rad(14.0)), -1.75 * sin(deg_to_rad(14.0)))
	box("mat_iron", tip + Vector3(0.0, 0.0, 0.0), Vector3(0.2, 0.02, 0.02))
	for dx: float in [-0.09, 0.0, 0.09]:
		box("mat_iron", tip + Vector3(dx, 0.13, -0.03), Vector3(0.015, 0.26, 0.015), Vector3(14.0, 0.0, 0.0))


func _tool_rake() -> void:
	cyl("mat_timber", Vector3.ZERO, 0.022, 0.02, 1.7, Vector3(12.0, 0.0, 0.0), 5)
	var tip: Vector3 = Vector3(0.0, 1.7 * cos(deg_to_rad(12.0)), -1.7 * sin(deg_to_rad(12.0)))
	box("mat_timber", tip, Vector3(0.5, 0.035, 0.035))
	for i: int in range(6):
		box("mat_iron", tip + Vector3(-0.22 + 0.088 * float(i), 0.0, 0.05), Vector3(0.012, 0.012, 0.1), Vector3(12.0, 0.0, 0.0))


func _tool_spade() -> void:
	cyl("mat_timber", Vector3.ZERO, 0.022, 0.02, 1.2, Vector3(10.0, 0.0, 0.0), 5)
	var tip: Vector3 = Vector3(0.0, 1.2 * cos(deg_to_rad(10.0)), -1.2 * sin(deg_to_rad(10.0)))
	box("mat_timber", tip + Vector3(0.0, 0.0, 0.0), Vector3(0.22, 0.03, 0.03))
	box("mat_iron", Vector3(0.0, 0.12, 0.02), Vector3(0.2, 0.28, 0.015), Vector3(10.0, 0.0, 0.0))


func _wall_pegs() -> void:
	# a plank with pegs, hung at 1.6 m, carrying a cloak and a satchel
	box("mat_planks", Vector3(0.0, 1.6, 0.0), Vector3(1.0, 0.1, 0.03))
	for i: int in range(4):
		cyl("mat_timber", Vector3(-0.38 + 0.25 * float(i), 1.6, 0.015), 0.012, 0.012, 0.1, Vector3(90.0, 0.0, 0.0), 5)
	box("mat_cloth", Vector3(-0.13, 1.18, 0.08), Vector3(0.38, 0.78, 0.05), Vector3(0.0, 0.0, 3.0))
	box("mat_cloth", Vector3(-0.13, 0.83, 0.1), Vector3(0.44, 0.1, 0.07), Vector3(0.0, 0.0, 3.0))
	blob("mat_cloth", Vector3(0.37, 1.35, 0.1), Vector3(0.14, 0.17, 0.06), Vector3.ZERO, 3, 7, 0.1, 3)


func _plank_stack() -> void:
	for i: int in range(6):
		box("mat_planks", Vector3(0.0, 0.03 + 0.055 * float(i), 0.0), Vector3(2.0 - 0.03 * float(i % 3), 0.045, 0.28), Vector3(0.0, (h01(141, i) - 0.5) * 6.0, 0.0))
	for sx: float in [-0.7, 0.7]:
		box("mat_timber", Vector3(sx, 0.0, 0.0), Vector3(0.06, 0.04, 0.4))


func _boards_leaning() -> void:
	for i: int in range(4):
		box("mat_planks", Vector3(-0.3 + 0.2 * float(i), 0.7, -0.1 - 0.015 * float(i)), Vector3(0.18, 1.5, 0.025), Vector3(-9.0 - float(i), 0.0, (h01(151, i) - 0.5) * 3.0))


func _drying_rack() -> void:
	# A frame 2.2 x 1.6 with hanging herb bundles drawn as small cones.
	for sx: float in [-1.0, 1.0]:
		box("mat_timber", Vector3(sx, 0.85, 0.0), Vector3(0.07, 1.7, 0.07))
	box("mat_timber", Vector3(0.0, 1.62, 0.0), Vector3(2.1, 0.06, 0.06))
	box("mat_timber", Vector3(0.0, 1.0, 0.0), Vector3(2.0, 0.05, 0.05))
	for i: int in range(8):
		var x: float = -0.85 + 0.24 * float(i)
		var y: float = 1.62 if i % 2 == 0 else 1.0
		cyl("mat_hay" if i % 3 != 0 else "mat_leaves", Vector3(x, y - 0.42, 0.0), 0.02, 0.1, 0.4, Vector3(0.0, 0.0, 0.0), 6, false)
		cyl("mat_timber", Vector3(x, y - 0.03, 0.0), 0.006, 0.006, 0.03, Vector3.ZERO, 4)


# ------------------------------------------------------------------------------------------------ signs
func _sign_inn() -> void:
	# bracket out of the wall (+Z is out), board hanging on two chains, a tankard in iron on the board
	box("mat_iron", Vector3(0.0, 0.0, 0.5), Vector3(0.05, 0.05, 1.0))
	box("mat_iron", Vector3(0.0, -0.3, 0.3), Vector3(0.04, 0.04, 0.7), Vector3(-25.0, 0.0, 0.0))
	box("mat_iron", Vector3(0.0, 0.0, 0.0), Vector3(0.12, 0.3, 0.05))
	for z: float in [0.3, 0.85]:
		box("mat_iron", Vector3(0.0, -0.18, z), Vector3(0.015, 0.36, 0.015))
	box("mat_planks", Vector3(0.0, -0.62, 0.575), Vector3(0.06, 0.55, 0.8))
	cyl("mat_iron", Vector3(0.05, -0.74, 0.575), 0.1, 0.1, 0.22, Vector3(0.0, 0.0, 90.0), 8, true)
	cyl("mat_iron", Vector3(0.07, -0.74, 0.575), 0.1, 0.1, 0.22, Vector3(0.0, 0.0, -90.0), 8, true)
	box("mat_iron", Vector3(0.07, -0.74, 0.7), Vector3(0.025, 0.14, 0.04))


func _sign_smith() -> void:
	box("mat_iron", Vector3(0.0, 0.0, 0.5), Vector3(0.05, 0.05, 1.0))
	box("mat_iron", Vector3(0.0, -0.3, 0.3), Vector3(0.04, 0.04, 0.7), Vector3(-25.0, 0.0, 0.0))
	box("mat_iron", Vector3(0.0, 0.0, 0.0), Vector3(0.12, 0.3, 0.05))
	for z: float in [0.3, 0.85]:
		box("mat_iron", Vector3(0.0, -0.18, z), Vector3(0.015, 0.36, 0.015))
	# a horseshoe plate and an anvil silhouette
	box("mat_rust", Vector3(0.0, -0.58, 0.575), Vector3(0.04, 0.45, 0.7))
	for i: int in range(7):
		var a: float = PI * (0.1 + 0.8 * float(i) / 6.0)
		box("mat_iron", Vector3(0.04, -0.58 + cos(a) * 0.16, 0.575 + sin(a) * 0.2 - 0.0), Vector3(0.03, 0.06, 0.06))


# ------------------------------------------------------------------------------------------------ inn clutter
func _chamber_pot() -> void:
	cyl("mat_clay", Vector3.ZERO, 0.13, 0.17, 0.22, Vector3.ZERO, 9, false)
	cyl("mat_clay", Vector3(0.0, 0.0, 0.0), 0.0, 0.13, 0.0, Vector3.ZERO, 9, true)
	cyl("mat_black", Vector3(0.0, 0.2, 0.0), 0.15, 0.15, 0.015, Vector3.ZERO, 9, true)
	box("mat_clay", Vector3(0.2, 0.13, 0.0), Vector3(0.05, 0.12, 0.03), Vector3(0.0, 0.0, 20.0))


func _straw_mattress() -> void:
	# PM1-R2-I: a coarse, lumpy straw tick 1.06 x 0.2 x 2.0 (base at y=0), a stained grey-brown wool blanket drooping over the
	# lower two thirds and a sagging sack pillow at the head (-Z). Smooth shading; a few stalks poke out of the tick seams.
	soft_blob("mat_inn_straw_tick", Vector3(0.0, 0.1, 0.0), Vector3(0.53, 0.105, 1.0), Vector3.ZERO, 16, 36, 0.5, 0.07, 201, Vector3(0.0, 0.025, 0.0))
	soft_blob("mat_inn_wool", Vector3(0.02, 0.2, 0.42), Vector3(0.575, 0.05, 0.64), Vector3(0.0, 3.0, 0.0), 12, 32, 0.5, 0.18, 202, Vector3(0.10, 0.0, 0.12))
	soft_blob("mat_inn_sack", Vector3(0.0, 0.255, -0.74), Vector3(0.3, 0.075, 0.17), Vector3(0.0, 2.0, 0.0), 10, 24, 0.7, 0.14, 204, Vector3(0.03, 0.03, 0.0))
	for i: int in range(14):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var z: float = -0.9 + 1.8 * h01(205, i)
		_blade("mat_inn_straw", Vector3(side * (0.47 + 0.05 * h01(206, i)), 0.1 + 0.05 * h01(208, i), z), (0.5 + side * 0.35) * PI + (h01(207, i) - 0.5) * 0.8, 0.2 + 0.1 * h01(209, i), 0.014, 0.12)


## Flat loose straw for interior floors (PM1-R2-I): trodden damp underlay and dry ochre blades lying in drifts. Never above 2 cm.
func _straw_floor() -> void:
	ground_poly("mat_inn_straw_trodden", Vector3(0.0, 0.003, 0.0), 0.62, 11, 301, 0.8)
	ground_poly("mat_inn_straw_trodden", Vector3(0.38, 0.003, 0.18), 0.34, 8, 302, 0.9)
	ground_poly("mat_inn_straw_trodden", Vector3(-0.3, 0.003, -0.22), 0.28, 8, 303, 0.9)
	for g: int in range(4):
		var gx: float = (h01(310, g) - 0.5) * 1.1
		var gz: float = (h01(311, g) - 0.5) * 0.9
		var gyaw: float = h01(312, g) * TAU
		for k: int in range(9):
			var i: int = g * 9 + k
			var off: Vector3 = Vector3(gx + (h01(313, i) - 0.5) * 0.45, 0.0, gz + (h01(314, i) - 0.5) * 0.35)
			var mat: String = "mat_inn_straw" if h01(315, i) > 0.3 else "mat_inn_straw_trodden"
			_blade(mat, Vector3(off.x, 0.005 + 0.0010 * float(i % 9), off.z), gyaw + (h01(316, i) - 0.5) * 1.3, 0.2 + h01(317, i) * 0.26, 0.010 + h01(318, i) * 0.006, (h01(319, i) - 0.5) * 0.5)


## A trodden mound of straw swept into a corner or against a wall: smooth bulk plus blades along its surface.
func _straw_clump() -> void:
	soft_blob("mat_inn_straw_trodden", Vector3(0.0, 0.0, 0.0), Vector3(0.52, 0.12, 0.4), Vector3(0.0, 15.0, 0.0), 8, 20, 0.7, 0.18, 321, Vector3.ZERO, 0.004)
	ground_poly("mat_inn_straw_trodden", Vector3(0.0, 0.004, 0.0), 0.8, 11, 322, 0.8)
	for i: int in range(30):
		var a: float = h01(323, i) * TAU
		var d: float = sqrt(h01(324, i)) * 0.45
		var mat: String = "mat_inn_straw" if h01(325, i) > 0.35 else "mat_inn_straw_trodden"
		_blade(mat, Vector3(cos(a) * d, 0.12 * pow(maxf(1.0 - d * d / 0.25, 0.0), 0.45) + 0.012 + 0.002 * float(i % 5), sin(a) * d * 0.8), h01(326, i) * TAU, 0.18 + h01(327, i) * 0.22, 0.013, (h01(328, i) - 0.5) * 0.6, 0.0, 1.0)


## Kit pieces of the inn with the shared timber, planks and iron swapped for the aged inn materials (the kit iron reads blue
## under warm light: the blue stripes of the taproom tables and mugs, PM1-R2-I). Same geometry, origin and size as the kit piece.
const KIT_FANT: String = "res://assets/library/quaternius-fantasy-props-megakit/models/%s/quaternius-fantasy-props-megakit/lowpoly_%s_quaternius-fantasy-props-megakit_%s_unrigged.glb"


func _kit_copy(category: String, kind: String, piece: String) -> void:
	var packed: PackedScene = load(KIT_FANT % [category, kind, piece]) as PackedScene
	var root: Node = packed.instantiate()
	var swap: Dictionary = {_m("mat_timber"): _m("mat_inn_wood_aged"), _m("mat_planks"): _m("mat_inn_planks_aged"), _m("mat_iron"): _m("mat_inn_iron")}
	_kit_walk(root, Transform3D.IDENTITY, swap)
	root.free()


func _kit_walk(node: Node, parent_xf: Transform3D, swap: Dictionary) -> void:
	var xf: Transform3D = parent_xf
	var n3: Node3D = node as Node3D
	if n3 != null:
		xf = parent_xf * n3.transform
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		_tris += roundi(float(mi.mesh.get_faces().size()) / 3.0)
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			if swap.has(mat):
				mat = swap[mat]
			if not _surf.has(mat):
				var st: SurfaceTool = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_surf[mat] = st
			var out: SurfaceTool = _surf[mat]
			out.append_from(mi.mesh, s, xf)
	for c: Node in node.get_children():
		_kit_walk(c, xf, swap)


func _inn_mug() -> void:
	_kit_copy("items", "item", "mug")


func _inn_plate() -> void:
	_kit_copy("items", "item", "table-plate")


func _inn_bucket() -> void:
	_kit_copy("props", "prop", "bucket-wooden-1")


func _tallow_stub() -> void:
	cyl("mat_wax", Vector3.ZERO, 0.032, 0.028, 0.09, Vector3.ZERO, 7, true, 0.15, 211)
	blob("mat_wax", Vector3(0.0, 0.006, 0.0), Vector3(0.075, 0.012, 0.065), Vector3.ZERO, 2, 8, 0.3, 212)
	cyl("mat_wax", Vector3(0.025, 0.09, 0.0), 0.006, 0.01, -0.07, Vector3.ZERO, 4, false)
	box("mat_black", Vector3(0.0, 0.095, 0.0), Vector3(0.004, 0.02, 0.004))


func _web_corner() -> void:
	# A cobweb card in a corner: 0.7 m square from the corner point (0,0,0) along +X and -Y(down); the quarter web is in the texture.
	var st: SurfaceTool = _st("web")
	var r: float = 0.7
	var pts: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(r, 0.0, 0.0), Vector3(r, -r, 0.0), Vector3(0.0, -r, 0.0)]
	var uvs: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for idx: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])
	_tris += 2


func _strip(st: SurfaceTool, a: Vector3, b: Vector3, side: Vector3, w: float) -> void:
	var s: Vector3 = side * w
	_quad(st, a - s, a + s, b + s, b - s)


func _stain_a() -> void:
	soft_poly("decal_stain", Vector3(0.0, 0.004, 0.0), 0.34, 9, 221, 0.7)
	soft_poly("decal_stain", Vector3(0.22, 0.004, 0.12), 0.12, 6, 222, 0.9)


func _stain_b() -> void:
	soft_poly("decal_stain", Vector3(0.0, 0.004, 0.0), 0.5, 11, 223, 0.55)
	soft_poly("decal_stain", Vector3(-0.35, 0.004, 0.2), 0.14, 6, 224, 1.0)
	soft_poly("decal_stain", Vector3(0.4, 0.004, -0.15), 0.1, 6, 225, 1.0)


# ------------------------------------------------------------------------------------------------ road and church
func _milestone() -> void:
	box("mat_church_stone", Vector3(0.0, 0.45, 0.0), Vector3(0.45, 0.9, 0.3), Vector3(0.0, 0.0, 2.0))
	cyl("mat_church_stone", Vector3(0.0, 0.9, 0.0), 0.15, 0.15, 0.3, Vector3(90.0, 0.0, 0.0), 8, true)
	blob("mat_moss", Vector3(0.0, 0.1, 0.17), Vector3(0.22, 0.12, 0.05), Vector3.ZERO, 3, 7, 0.3, 231)
	blob("mat_rock", Vector3(0.0, 0.03, 0.0), Vector3(0.38, 0.05, 0.3), Vector3.ZERO, 2, 8, 0.2, 232)


func _stile() -> void:
	# two posts in a fence line and a stepped crossing: +X is along the fence
	for sx: float in [-0.7, 0.7]:
		box("mat_timber", Vector3(sx, 0.55, 0.0), Vector3(0.12, 1.1, 0.12))
	box("mat_planks", Vector3(0.0, 0.95, 0.0), Vector3(1.4, 0.1, 0.05))
	box("mat_planks", Vector3(0.0, 0.2, 0.55), Vector3(0.9, 0.08, 0.3))
	box("mat_planks", Vector3(0.0, 0.5, 0.0), Vector3(0.9, 0.08, 0.3))
	box("mat_timber", Vector3(0.0, 0.1, 0.55), Vector3(0.06, 0.2, 0.06))
	box("mat_timber", Vector3(0.0, 0.25, 0.0), Vector3(0.06, 0.5, 0.06))


func _grave_mound() -> void:
	blob("mat_grave_soil", Vector3(0.0, 0.0, 0.0), Vector3(0.55, 0.16, 1.1), Vector3.ZERO, 3, 9, 0.12, 241)
	blob("mat_moss", Vector3(0.0, 0.1, 0.1), Vector3(0.35, 0.07, 0.8), Vector3.ZERO, 2, 8, 0.2, 242)


func _low_wall() -> void:
	# dry-stone wall segment 2 m long, 0.7 m high, 0.5 m thick
	for r: int in range(4):
		for c: int in range(5):
			var x: float = -0.9 + 0.45 * float(c) + (0.22 if r % 2 == 1 else 0.0)
			if x > 1.0:
				continue
			box("mat_church_stone" if h01(251, r, c) < 0.6 else "mat_rock", Vector3(x, 0.09 + 0.17 * float(r), (h01(252, r, c) - 0.5) * 0.05),
					Vector3(0.42 + 0.06 * h01(253, r, c), 0.17, 0.46 + 0.05 * h01(254, r, c)), Vector3(0.0, (h01(255, r, c) - 0.5) * 6.0, 0.0))
	blob("mat_moss", Vector3(0.1, 0.7, 0.0), Vector3(0.7, 0.05, 0.2), Vector3.ZERO, 2, 8, 0.3, 256)


func _cart_broken() -> void:
	# a farm cart tipped on its missing wheel: bed, one wheel, a shaft on the ground, spilled straw
	box("mat_planks", Vector3(0.0, 0.6, 0.0), Vector3(2.0, 0.07, 1.1), Vector3(0.0, 0.0, 12.0))
	box("mat_planks", Vector3(0.0, 0.85, 0.55), Vector3(2.0, 0.3, 0.05), Vector3(0.0, 0.0, 12.0))
	box("mat_planks", Vector3(0.0, 0.85, -0.55), Vector3(2.0, 0.3, 0.05), Vector3(0.0, 0.0, 12.0))
	box("mat_planks", Vector3(-0.97, 0.7, 0.0), Vector3(0.05, 0.3, 1.1), Vector3(0.0, 0.0, 12.0))
	cyl("mat_timber", Vector3(-0.95, 0.42, 0.62), 0.42, 0.42, 0.07, Vector3(90.0, 0.0, 0.0), 12, true)
	cyl("mat_iron", Vector3(-0.95, 0.42, 0.66), 0.43, 0.43, 0.02, Vector3(90.0, 0.0, 0.0), 12, false)
	box("mat_timber", Vector3(1.9, 0.12, 0.25), Vector3(1.9, 0.07, 0.07), Vector3(0.0, 8.0, -4.0))
	box("mat_timber", Vector3(1.9, 0.1, -0.25), Vector3(1.9, 0.07, 0.07), Vector3(0.0, -8.0, -3.0))
	box("mat_timber", Vector3(0.95, 0.28, 0.0), Vector3(0.07, 0.7, 0.07), Vector3(0.0, 0.0, 14.0))
	blob("mat_hay", Vector3(0.0, 0.17, 0.7), Vector3(0.9, 0.12, 0.35), Vector3.ZERO, 3, 8, 0.25, 261)


func _nettles() -> void:
	# a clump of nettles: thin stems and dark leaves
	for i: int in range(9):
		var a: float = h01(271, i) * TAU
		var d: float = h01(272, i) * 0.3
		var base: Vector3 = Vector3(cos(a) * d, 0.0, sin(a) * d)
		var hgt: float = 0.55 + 0.35 * h01(273, i)
		cyl("mat_leaves", base, 0.008, 0.005, hgt, Vector3((h01(274, i) - 0.5) * 24.0, 0.0, (h01(275, i) - 0.5) * 24.0), 4, false)
		for k: int in range(3):
			blob("mat_leaves", base + Vector3(0.0, hgt * (0.35 + 0.25 * float(k)), 0.0), Vector3(0.1, 0.012, 0.07), Vector3(0.0, h01(276, i, k) * 360.0, 12.0), 2, 5, 0.15, i + k)


# ------------------------------------------------------------------------------------------------ plots (PM1-R2-V)
## One shoot or twig as a chain of short tapered cylinders: it starts along `dir` (unit), the heading turns by `bend_deg` in total
## towards `bend_to` (a unit vector: up for a rising shoot, down for a drooping tip) and the radius runs from `r0` to `r1`.
## Returns the tip position and, in `_tip_dir`, the final heading.
var _tip_dir: Vector3 = Vector3.UP


func _branch(mat: String, start: Vector3, dir: Vector3, length: float, r0: float, r1: float, bend_deg: float, bend_to: Vector3, segs: int, sides: int) -> Vector3:
	var pos: Vector3 = start
	var d: Vector3 = dir.normalized()
	var seg_len: float = length / float(segs)
	for k: int in range(segs):
		var ra: float = lerpf(r0, r1, float(k) / float(segs))
		var rb: float = lerpf(r0, r1, float(k + 1) / float(segs))
		var q: Quaternion = Quaternion(Vector3.UP, d)
		var eul: Vector3 = Basis(q).get_euler()
		cyl(mat, pos, ra, rb, seg_len * 1.08, Vector3(rad_to_deg(eul.x), rad_to_deg(eul.y), rad_to_deg(eul.z)), sides, false)
		pos += d * seg_len
		var axis: Vector3 = d.cross(bend_to)
		if axis.length() > 0.001:
			d = d.rotated(axis.normalized(), deg_to_rad(bend_deg) / float(segs) * minf(axis.length() * 1.5, 1.0)).normalized()
	_tip_dir = d
	return pos


## A pollarded willow or lime: a fat trunk with a knotted, knuckled head, and a crown of curved, tapering shoots of different
## length and lean, each with thin twig ends; the leafy one carries a few sparse long leaves, the bare one none.
func _pollard_tree(seed_v: int, leaves: bool) -> void:
	cyl("mat_timber", Vector3.ZERO, 0.46, 0.34, 2.1, Vector3(2.0, 0.0, -3.0), 9, false, 0.22, seed_v)
	for i: int in range(5):
		var a: float = float(i) * 1.25 + h01(seed_v, i) * 0.4
		cyl("mat_timber", Vector3(cos(a) * 0.38, 0.05, sin(a) * 0.38), 0.12, 0.05, 0.9, Vector3(sin(a) * 40.0, 0.0, -cos(a) * 40.0), 5, false)
	# the knotted head: a swollen cap with knuckles round its rim and a few scars where old shoots were cut
	blob("mat_timber", Vector3(0.0, 2.2, 0.0), Vector3(0.54, 0.3, 0.54), Vector3.ZERO, 3, 9, 0.3, seed_v + 3)
	for i: int in range(9):
		var ka: float = TAU * (float(i) + 0.5 * h01(seed_v + 20, i)) / 9.0
		var kr: float = 0.34 + 0.14 * h01(seed_v + 21, i)
		var ks: float = 0.11 + 0.1 * h01(seed_v + 22, i)
		blob("mat_timber", Vector3(cos(ka) * kr, 2.16 + 0.17 * h01(seed_v + 23, i), sin(ka) * kr), Vector3(ks, ks * 0.8, ks), Vector3(0.0, h01(seed_v + 24, i) * 360.0, 0.0), 2, 6, 0.35, seed_v + i)
	for i: int in range(4):
		var sa: float = h01(seed_v + 25, i) * TAU
		blob("mat_black", Vector3(cos(sa) * 0.5, 1.7 + 0.3 * h01(seed_v + 26, i), sin(sa) * 0.5), Vector3(0.08, 0.14, 0.03), Vector3(0.0, -rad_to_deg(sa), 0.0), 2, 6, 0.2, i)
	var shoots: int = 19
	for i: int in range(shoots):
		var a2: float = TAU * (float(i) + 0.8 * h01(seed_v + 1, i)) / float(shoots)
		var d: float = 0.10 + 0.34 * h01(seed_v + 2, i)
		var lean: float = deg_to_rad(10.0 + 40.0 * h01(seed_v + 3, i))
		var l: float = 0.9 + 1.7 * h01(seed_v + 4, i)
		var base: Vector3 = Vector3(cos(a2) * d, 2.3 + 0.1 * h01(seed_v + 7, i), sin(a2) * d)
		var out: Vector3 = Vector3(cos(a2), 0.0, sin(a2))
		var dir: Vector3 = (Vector3.UP * cos(lean) + out * sin(lean)).normalized()
		# the long ones arch over and droop at the tip, the short ones keep rising
		var droop: bool = l > 1.7 and h01(seed_v + 8, i) > 0.35
		var bend_to: Vector3 = Vector3.DOWN if droop else Vector3.UP
		var bend: float = (55.0 + 40.0 * h01(seed_v + 9, i)) if droop else (14.0 + 20.0 * h01(seed_v + 9, i))
		var tip: Vector3 = _branch("mat_timber", base, dir, l, 0.05 - 0.012 * h01(seed_v + 10, i), 0.007, bend, bend_to, 5, 4)
		var tdir: Vector3 = _tip_dir
		# thin twig ends: two or three fine side twigs on the upper half, and a fork at the tip
		for t: int in range(3):
			var f: float = 0.5 + 0.18 * float(t) + 0.06 * h01(seed_v + 11, i * 4 + t)
			var along: Vector3 = base + dir * l * f + (bend_to * bend * 0.004 * l * f * f)
			var ta: float = a2 + (1.0 if t % 2 == 0 else -1.0) * (0.9 + 0.8 * h01(seed_v + 12, i * 4 + t))
			var tdirn: Vector3 = (Vector3(cos(ta), 0.35, sin(ta)) + dir * 0.6).normalized()
			var tl: float = 0.32 + 0.3 * h01(seed_v + 13, i * 4 + t)
			var ttip: Vector3 = _branch("mat_timber", along, tdirn, tl, 0.011, 0.003, 30.0, Vector3.DOWN if droop else Vector3.UP, 2, 3)
			if leaves and (i + t) % 3 != 0:
				for k: int in range(3):
					var lp: Vector3 = along + (ttip - along) * (0.45 + 0.28 * float(k))
					blob("mat_leaves_twist", lp + Vector3(0.0, -0.04, 0.0), Vector3(0.018, 0.006, 0.07), Vector3(0.0, rad_to_deg(-ta) + 40.0 * float(k - 1), 22.0), 2, 5, 0.12, i * 7 + t + k)
		var fork_a: float = a2 + 0.7
		var fork_dir: Vector3 = (tdir + Vector3(cos(fork_a), 0.2, sin(fork_a)) * 0.9).normalized()
		_branch("mat_timber", tip, fork_dir, 0.28 + 0.2 * h01(seed_v + 14, i), 0.008, 0.002, 35.0, Vector3.DOWN if droop else Vector3.UP, 2, 3)
		if leaves and i % 2 == 0:
			blob("mat_leaves_twist", tip + tdir * 0.03, Vector3(0.025, 0.007, 0.09), Vector3(0.0, rad_to_deg(-a2), 20.0), 2, 5, 0.12, i)


func _pollard() -> void:
	_pollard_tree(301, true)


func _pollard_bare() -> void:
	_pollard_tree(311, false)


## A hen coop: a plank box on four legs under a pitched lid, a ramp and a perch, 1.5 x 0.9 m.
func _hen_coop() -> void:
	for sx: float in [-0.65, 0.65]:
		for sz: float in [-0.32, 0.32]:
			box("mat_timber", Vector3(sx, 0.2, sz), Vector3(0.07, 0.4, 0.07))
	box("mat_planks", Vector3(0.0, 0.62, 0.0), Vector3(1.5, 0.44, 0.84))
	box("mat_planks", Vector3(0.0, 0.93, -0.22), Vector3(1.62, 0.05, 0.62), Vector3(-24.0, 0.0, 0.0))
	box("mat_planks", Vector3(0.0, 0.93, 0.22), Vector3(1.62, 0.05, 0.62), Vector3(24.0, 0.0, 0.0))
	box("mat_black", Vector3(0.45, 0.58, 0.425), Vector3(0.26, 0.3, 0.02))
	box("mat_planks", Vector3(0.45, 0.25, 0.7), Vector3(0.22, 0.02, 0.8), Vector3(-30.0, 0.0, 0.0))
	for i: int in range(4):
		box("mat_timber", Vector3(0.45, 0.2 + 0.1 * float(i), 0.52 + 0.17 * float(i)), Vector3(0.22, 0.015, 0.03))
	box("mat_timber", Vector3(-0.2, 0.2, 0.62), Vector3(0.8, 0.03, 0.03))
	blob("mat_hay", Vector3(-0.1, 0.02, 0.8), Vector3(0.5, 0.04, 0.3), Vector3.ZERO, 2, 7, 0.3, 17)


## A midden: a low heap of rotting straw, dung, shards and bones in a shallow hollow.
func _midden() -> void:
	blob("mat_ground_mud", Vector3(0.0, 0.02, 0.0), Vector3(1.5, 0.22, 1.2), Vector3(0.0, 10.0, 0.0), 3, 9, 0.2, 321)
	blob("mat_bark_dead", Vector3(0.1, 0.18, 0.0), Vector3(1.0, 0.2, 0.8), Vector3.ZERO, 3, 8, 0.3, 322)
	blob("mat_hay", Vector3(-0.5, 0.26, 0.2), Vector3(0.5, 0.1, 0.4), Vector3.ZERO, 2, 7, 0.3, 323)
	for i: int in range(9):
		var a: float = h01(324, i) * TAU
		var d: float = 0.2 + h01(325, i) * 1.0
		var key: String = "mat_bone" if i % 3 == 0 else ("mat_clay" if i % 3 == 1 else "mat_planks")
		box(key, Vector3(cos(a) * d, 0.2, sin(a) * d * 0.8), Vector3(0.14 + 0.1 * h01(326, i), 0.03, 0.05 + 0.05 * h01(327, i)), Vector3(0.0, h01(328, i) * 360.0, (h01(329, i) - 0.5) * 30.0))


## Trodden earth from a door to the lane: overlapping ragged ovals, 1.6 m wide, 3 m long (long axis along +Z).
func _path_strip(len: float, wid: float, seed_v: int) -> void:
	var n: int = maxi(3, roundi(len / 0.9))
	for i: int in range(n):
		var z: float = (float(i) + 0.5) / float(n) * len
		var w: float = wid * (0.8 + 0.3 * h01(seed_v, i))
		soft_poly("decal_earth", Vector3((h01(seed_v + 1, i) - 0.5) * 0.3, 0.012 + 0.002 * float(i % 2), z), w * 0.62, 10, seed_v + i, 1.0, 0.8)


func _dirt_path() -> void:
	_path_strip(3.0, 1.5, 331)


func _dirt_path_long() -> void:
	_path_strip(5.5, 1.4, 341)


## Bean poles: three tripods of hazel stakes tied at the top, with a little dead bine.
func _bean_poles() -> void:
	for k: int in range(3):
		var cx: float = (float(k) - 1.0) * 0.85
		for i: int in range(3):
			var a: float = float(i) * TAU / 3.0 + 0.3 * float(k)
			cyl("mat_bark_dead", Vector3(cx + cos(a) * 0.3, 0.0, sin(a) * 0.3), 0.02, 0.012, 1.85, Vector3(sin(a) * 9.0, 0.0, -cos(a) * 9.0).rotated(Vector3.UP, 0.0), 4, false)
		blob("mat_leaves", Vector3(cx, 0.8, 0.0), Vector3(0.18, 0.5, 0.18), Vector3.ZERO, 3, 6, 0.3, 350 + k)


## Four cabbage rows with a leek row, flat on the ground, no frame (a kitchen-garden field).
func _cabbage_rows() -> void:
	soft_poly("decal_earth", Vector3(0.0, 0.01, 0.0), 1.9, 14, 361, 0.6, 0.9)
	for r: int in range(4):
		for c: int in range(6):
			var x: float = -1.2 + 0.48 * float(c) + 0.04 * h01(362, r, c)
			var z: float = -0.7 + 0.46 * float(r)
			if r == 3:
				cyl("mat_leaves", Vector3(x, 0.0, z), 0.015, 0.05, 0.42, Vector3((h01(363, r, c) - 0.5) * 20.0, 0.0, (h01(364, r, c) - 0.5) * 20.0), 5, false)
			else:
				blob("mat_leaves", Vector3(x, 0.14, z), Vector3(0.17, 0.12, 0.17), Vector3.ZERO, 3, 7, 0.2, r * 7 + c)


## A lean-to woodshed: two posts, a sloped board roof, a stack of split logs under it, 2.6 x 1.2 m.
func _woodshed() -> void:
	for sx: float in [-1.25, 1.25]:
		box("mat_timber", Vector3(sx, 0.9, 0.5), Vector3(0.1, 1.8, 0.1))
		box("mat_timber", Vector3(sx, 0.7, -0.5), Vector3(0.1, 1.4, 0.1))
	box("mat_planks", Vector3(0.0, 1.62, 0.0), Vector3(2.9, 0.05, 1.4), Vector3(-17.0, 0.0, 0.0))
	box("mat_planks", Vector3(0.0, 0.7, -0.62), Vector3(2.5, 1.2, 0.04))
	for r: int in range(5):
		for c: int in range(12):
			var x: float = -1.12 + 0.2 * float(c)
			cyl("mat_timber" if h01(371, r, c) < 0.5 else "mat_bark_dead", Vector3(x, 0.08 + 0.17 * float(r), -0.3), 0.075, 0.075, 0.55, Vector3(90.0, 0.0, 0.0), 6, true)
