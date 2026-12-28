extends TestCase
## The dream village is read from its bake (DreamTownBake) and the sleepers' lids from their table (DreamLidColors):
## both must be what would be made now. Float noise (the check runs on Windows, the bake is made on Linux) passes.

const AGAIN: String = "bake again: python tools/gd.py tool tools/world/bake_dream_town.tscn"
const NEAR_M: float = 0.002
const NEAR_UNIT: float = 0.01          # normals, tangents, colours and UVs, as they come out of the mesh's packing
const NEAR_LID: float = 0.03           # the texture's compression may round another way


func test_the_bake_is_up_to_date() -> void:
	var made: DreamTownBuild.Town = DreamTownBuild.build()
	var bake: DreamTownBake = ResourceLoader.load(DreamTownBake.PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as DreamTownBake
	assert_not_null(bake, AGAIN)
	if bake == null:
		return
	var read: DreamTownBuild.Town = bake.to_town(DreamTownBuild.pane_material(), DreamTownBuild._wet_material())
	var off: Array[String] = []
	_check(off, "water height", absf(read.water_h - made.water_h) < NEAR_M)
	_check(off, "house count", read.houses.size() == made.houses.size())
	for i: int in range(mini(read.houses.size(), made.houses.size())):
		var a: DreamTownBuild.House = read.houses[i]
		var b: DreamTownBuild.House = made.houses[i]
		var id: String = String(b.id)
		_check(off, id + " place", a.id == b.id and a.at.distance_to(b.at) < NEAR_M and absf(a.yaw - b.yaw) < 0.0001
				and absf(a.far_from_well - b.far_from_well) < NEAR_M)
		_check(off, id + " box", a.box.position.distance_to(b.box.position) < NEAR_M and a.box.size.distance_to(b.box.size) < NEAR_M)
		_mesh(off, id, a.mesh, b.mesh)
		_mesh(off, id + " panes", a.panes, b.panes)
		_mesh(off, id + " forge", a.forge, b.forge)
	_check(off, "window count", read.windows.size() == made.windows.size())
	for i: int in range(mini(read.windows.size(), made.windows.size())):
		var a: DreamTownBuild.Pane = read.windows[i]
		var b: DreamTownBuild.Pane = made.windows[i]
		_check(off, "window %d" % i, a.place == b.place and a.at.distance_to(b.at) < NEAR_M and a.out.distance_to(b.out) < NEAR_UNIT)
	_check(off, "shape count", read.shapes.size() == made.shapes.size() and read.shape_at.size() == made.shape_at.size())
	for i: int in range(mini(read.shapes.size(), made.shapes.size())):
		var a: Transform3D = read.shape_at[i]
		var b: Transform3D = made.shape_at[i]
		_check(off, "shape %d" % i, a.origin.distance_to(b.origin) < NEAR_M and a.basis.x.distance_to(b.basis.x) < NEAR_UNIT
				and a.basis.y.distance_to(b.basis.y) < NEAR_UNIT and a.basis.z.distance_to(b.basis.z) < NEAR_UNIT
				and _same_shape(read.shapes[i], made.shapes[i]))
	_mesh(off, "ground", read.ground, made.ground)
	_check(off, "floor", read.floor_shape.map_width == made.floor_shape.map_width
			and _near(read.floor_shape.map_data, made.floor_shape.map_data, NEAR_M))
	_check(off, "inn faces", _near(read.inn_faces, made.inn_faces, NEAR_M))
	assert_eq(off, [] as Array[String], AGAIN)


func test_the_lid_table_is_up_to_date() -> void:
	var table: DreamLidColors = load(DreamLidColors.PATH) as DreamLidColors
	assert_not_null(table, AGAIN)
	if table == null:
		return
	for body: StringName in DreamLidColors.bodies():
		var now: Color = DreamSleeper.body_lid_color(body)
		if now.a <= 0.0:
			continue
		assert_true(table.colors.has(body), "%s is not in the lid table; %s" % [body, AGAIN])
		var held: Color = table.colors.get(body, Color.BLACK)
		assert_true(absf(held.r - now.r) < NEAR_LID and absf(held.g - now.g) < NEAR_LID and absf(held.b - now.b) < NEAR_LID,
				"%s: lids %s, now %s; %s" % [body, held, now, AGAIN])


func _check(off: Array[String], what: String, ok: bool) -> void:
	if not ok and off.size() < 12:
		off.append(what)


func _mesh(off: Array[String], what: String, a: ArrayMesh, b: ArrayMesh) -> void:
	if a == null or b == null:
		_check(off, what + " mesh", a == b)
		return
	if a.get_surface_count() != b.get_surface_count():
		_check(off, what + " surfaces", false)
		return
	for s: int in range(a.get_surface_count()):
		var named: String = "%s surface %d" % [what, s]
		_check(off, named + " material", _material(a.surface_get_material(s)) == _material(b.surface_get_material(s)))
		_check(off, named + " counts", a.surface_get_array_len(s) == b.surface_get_array_len(s)
				and a.surface_get_array_index_len(s) == b.surface_get_array_index_len(s))
		var x: Array = a.surface_get_arrays(s)
		var y: Array = b.surface_get_arrays(s)
		for k: int in range(Mesh.ARRAY_MAX):
			_check(off, "%s array %d" % [named, k], _near(x[k], y[k], NEAR_M if k == Mesh.ARRAY_VERTEX else NEAR_UNIT))


## A file of its own: its path. Made in code or inside another file: what it is set to.
func _material(m: Material) -> String:
	if m == null:
		return ""
	if not m.resource_path.is_empty() and not m.resource_path.contains("::"):
		return m.resource_path
	var out: String = m.get_class()
	for p: Dictionary in m.get_property_list():
		var key: String = p["name"]
		var usage: int = p["usage"]
		if usage & PROPERTY_USAGE_STORAGE == 0 or key.begins_with("resource_") or key == "script":
			continue
		var value: Variant = m.get(key)
		if value is Resource:
			var res: Resource = value
			out += " %s=%s" % [key, res.resource_path]
		else:
			out += " %s=%s" % [key, str(value)]
	return out


func _same_shape(a: Shape3D, b: Shape3D) -> bool:
	if a.get_class() != b.get_class():
		return false
	if a is ConvexPolygonShape3D:
		return _near((a as ConvexPolygonShape3D).points, (b as ConvexPolygonShape3D).points, NEAR_M)
	if a is ConcavePolygonShape3D:
		return _near((a as ConcavePolygonShape3D).get_faces(), (b as ConcavePolygonShape3D).get_faces(), NEAR_M)
	if a is BoxShape3D:
		return (a as BoxShape3D).size.distance_to((b as BoxShape3D).size) < NEAR_M
	if a is CylinderShape3D:
		var c: CylinderShape3D = a
		var d: CylinderShape3D = b
		return absf(c.radius - d.radius) < NEAR_M and absf(c.height - d.height) < NEAR_M
	return false                              # a new kind of shape: compare it here


## Two packed arrays of the same kind, equal or nearly so.
func _near(a: Variant, b: Variant, tolerance: float) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a == b:
		return true
	match typeof(a):
		TYPE_PACKED_VECTOR3_ARRAY:
			var x: PackedVector3Array = a
			var y: PackedVector3Array = b
			if x.size() != y.size():
				return false
			for i: int in range(x.size()):
				if absf(x[i].x - y[i].x) > tolerance or absf(x[i].y - y[i].y) > tolerance or absf(x[i].z - y[i].z) > tolerance:
					return false
		TYPE_PACKED_VECTOR2_ARRAY:
			var x: PackedVector2Array = a
			var y: PackedVector2Array = b
			if x.size() != y.size():
				return false
			for i: int in range(x.size()):
				if absf(x[i].x - y[i].x) > tolerance or absf(x[i].y - y[i].y) > tolerance:
					return false
		TYPE_PACKED_FLOAT32_ARRAY:
			var x: PackedFloat32Array = a
			var y: PackedFloat32Array = b
			if x.size() != y.size():
				return false
			for i: int in range(x.size()):
				if absf(x[i] - y[i]) > tolerance:
					return false
		TYPE_PACKED_COLOR_ARRAY:
			var x: PackedColorArray = a
			var y: PackedColorArray = b
			if x.size() != y.size():
				return false
			for i: int in range(x.size()):
				if absf(x[i].r - y[i].r) > tolerance or absf(x[i].g - y[i].g) > tolerance or absf(x[i].b - y[i].b) > tolerance \
						or absf(x[i].a - y[i].a) > tolerance:
					return false
		_:
			return false                  # whole numbers (indices) must be the same
	return true
