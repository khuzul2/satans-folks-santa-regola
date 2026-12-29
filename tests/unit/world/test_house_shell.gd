extends TestCase
## The forged outsides of the village houses (tools/forge/houses): every shell can be read, carries its levels of detail, and is
## what the baked house shows, within the draw calls a place may take.

const DIR: String = "res://content_src/houses/"
const BAKED: String = "res://scenes/world/buildings/%s_mesh.res"
const MAX_SURFACES: int = 9
const OPEN_ROOM: Dictionary[String, int] = {"poi_smith": 11, "poi_church": 10}      # a room one sees into; the nave with its tower
const NAVE_BAKED: String = "res://scenes/world/buildings/poi_church_nave.res"
const NAVE_SURFACES: int = 10
const ELSEWHERE: Dictionary[String, String] = {"poi_church_nave": NAVE_BAKED, "poi_inn_chimney": "res://scenes/world/poi/poi_inn_chimney.res",
		"poi_gate": "res://scenes/world/poi/poi_gate_shell.res"}   # tools/world/build_inn.gd


func _shells() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(DIR):
		if file.ends_with(".shell"):
			out.append(file.get_basename())
	return out


func test_every_shell_has_whole_surfaces_and_coarser_levels() -> void:
	var ids: PackedStringArray = _shells()
	assert_true(ids.size() >= 4, "two houses and two door leaves at least")
	for id: String in ids:
		var shell: HouseShell = HouseShell.of(id)
		assert_true(shell != null and not shell.parts.is_empty(), id + " can be read")
		for part: HouseShell.Part in shell.parts:
			var name: String = "%s %s" % [id, part.material]
			var count: int = part.verts.size()
			assert_true(count > 0 and part.normals.size() == count and part.colors.size() == count and part.marks.size() == count, name + " is whole")
			assert_true(part.uvs.is_empty() or part.uvs.size() == count and part.tangents.size() == 4 * count, name + " has its mapping")
			assert_true(part.material == HouseShell.SHADOW or ResourceLoader.exists("res://assets/forged/materials/%s.tres" % part.material), name + " has a material")
			var least: int = part.indices.size()
			for edge: float in part.lods:
				var coarser: PackedInt32Array = part.lods[edge]
				assert_true(not coarser.is_empty() and coarser.size() < part.indices.size(), name + " gets simpler with distance")
				least = mini(least, coarser.size())
			if part.indices.size() > 30000:
				assert_true(least * 4 <= part.indices.size(), name + " is at most a quarter as heavy from afar")


func test_the_baked_houses_show_their_shells() -> void:
	for id: String in _shells():
		if not id.begins_with("poi_"):
			continue
		var inside: bool = id.ends_with(HouseShell.INSIDE_END)
		var mesh: ArrayMesh = load(str(ELSEWHERE.get(id, BAKED % id)))
		assert_true(mesh.get_surface_count() <= (NAVE_SURFACES if inside else OPEN_ROOM[id] if OPEN_ROOM.has(id) else MAX_SURFACES), "%s takes %d draw calls" % [id, mesh.get_surface_count()])
		for part: HouseShell.Part in HouseShell.of(id).parts:
			if part.material == HouseShell.SHADOW:
				continue
			var found: bool = false
			for s: int in range(mesh.get_surface_count()):
				found = found or mesh.surface_get_material(s).resource_path.ends_with("/%s.tres" % part.material) and _ends_with(mesh, s, part.verts)
			assert_true(found, "%s was baked again after its %s was forged" % [id, part.material])


## The shell's part lies in the surface behind what the kit's own pieces bring of the same material (iron).
func _ends_with(mesh: ArrayMesh, surface: int, part: PackedVector3Array) -> bool:
	var verts: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var from: int = verts.size() - part.size()
	return from >= 0 and verts[from].is_equal_approx(part[0]) and verts[-1].is_equal_approx(part[-1])


func test_no_light_comes_through_the_doors() -> void:
	for id: String in ["door_flat", "door_round"]:
		var shell: HouseShell = HouseShell.of(id)
		var faces: PackedVector3Array = shell.mesh().get_faces()
		for x: float in [0.1, 0.25, 0.4, 0.56, 0.7, 0.9, 1.05]:
			for y: float in [0.1, 0.7, 1.4, 2.05]:
				var hit: bool = false
				for i: int in range(0, faces.size(), 3):
					if Geometry3D.segment_intersects_triangle(Vector3(x, y, 1.0), Vector3(x, y, -1.0), faces[i], faces[i + 1], faces[i + 2]) != null:
						hit = true
						break
				assert_true(hit, "%s is closed at %.2f, %.2f" % [id, x, y])


## The great doors, the gables and the walls between the windows: no ray gets into the nave but through a pane.
func test_the_church_is_closed() -> void:
	var faces: PackedVector3Array = HouseShell.of("poi_church").mesh().get_faces()
	for corner: Vector3 in HouseShell.of("door_church").mesh().get_faces():
		faces.append(corner + Vector3(-1.085, 0.0, -1.28))                  # its left leaf opens (tools/world/author_village.gd)
	for at: Vector2 in [Vector2(0.0, 1.2), Vector2(0.217, 1.5), Vector2(-0.435, 1.5), Vector2(-0.8, 0.6), Vector2(0.8, 2.0), Vector2(0.0, 3.2), Vector2(0.0, 6.35), Vector2(-2.6, 2.5), Vector2(2.6, 5.2), Vector2(0.0, 8.6)]:
		assert_true(_hit(faces, Vector3(at.x, at.y, 1.0), Vector3(at.x, at.y, -2.0)), "the front is closed at %s" % at)
		assert_true(_hit(faces, Vector3(at.x, at.y, -2.0), Vector3(at.x, at.y, 1.0)), "it is closed at %s from the nave too" % at)
	for z: float in [-2.0, -5.5, -9.0, -10.9, -14.6]:
		assert_true(_hit(faces, Vector3(6.0, 3.2, z), Vector3(2.0, 3.2, z)), "the right wall is closed at z %.1f" % z)


## Seen from the nave: the kit's stones have hairline joints, so the shell is dark right behind them, but not behind the windows.
func test_the_church_walls_are_closed_from_the_nave_but_for_the_windows() -> void:
	var faces: PackedVector3Array = HouseShell.of("poi_church").mesh().get_faces()
	_check_wall(faces, Vector3(4.0, 0.0, -1.0), Vector3.FORWARD, Vector3.RIGHT, 14.0, [12.0])
	_check_wall(faces, Vector3(4.0, 0.0, -15.0), Vector3.LEFT, Vector3.FORWARD, 8.0, [4.0])
	_check_wall(faces, Vector3(-4.0, 0.0, -15.0), Vector3.BACK, Vector3.LEFT, 9.5, [2.0, 6.0, 10.0])


## A normal map that was saved with the curve of colours leans as a whole: its stones turn away from every lamp below or to their left.
func test_the_surfaces_normals_point_out_of_the_wall() -> void:
	for id: String in ["rubble", "stone", "plaster", "wood"]:
		var picture: Image = Image.load_from_file(ProjectSettings.globalize_path(MakeWorldMaterial.stored_path("res://assets/forged/textures/tex_house_%s/normal.png" % id)))
		picture.convert(Image.FORMAT_RGB8)
		var sum: Vector2 = Vector2.ZERO
		var count: int = 0
		for y: int in range(0, picture.get_height(), 32):
			for x: int in range(0, picture.get_width(), 32):
				var c: Color = picture.get_pixel(x, y)
				sum += Vector2(c.r, c.g) * 2.0 - Vector2.ONE
				count += 1
		assert_true((sum / count).length() < 0.1, "tex_house_%s leans by %s" % [id, sum / count])


## A hairline along a ridge draws a dotted line of sun on the gable below it.
func test_no_sun_comes_through_the_ridge_of_a_shingle_roof() -> void:
	var ridges: Dictionary[String, float] = {"poi_church": 10.2, "poi_baker": 7.93, "poi_smith": 7.93, "poi_rectory": 12.2, "poi_priest_house": 7.93}
	for id: String in ridges:
		var mesh: ArrayMesh = load(BAKED % id)
		var box: AABB = HouseShell.of(id).mesh().get_aabb()
		var solid: TriangleMesh = mesh.generate_triangle_mesh()
		var through: int = 0
		for degrees: float in [-25.0, -12.0, 0.0, 12.0, 25.0]:
			var down: Vector3 = -Vector3(sin(deg_to_rad(degrees)), cos(deg_to_rad(degrees)), 0.0)
			for k: int in 9:
				for i: int in range(-20, 21):
					var under: Vector3 = Vector3(0.0011 + 0.003 * i, ridges[id], box.position.z + box.size.z * lerpf(0.1, 0.9, k / 8.0)) + down * 0.5
					through += int(solid.intersect_segment(under - down * 3.0, under).is_empty())
		assert_eq(through, 0, "%s: rays through the ridge" % id)


func test_the_market_cross_fills_what_stops_the_player() -> void:
	var seen: AABB = AABB()
	for part: HouseShell.Part in HouseShell.of("poi_square").parts:
		if part.material == "mat_house_stone":
			seen = part_box(part.verts)
	var body: Node3D = (load("res://scenes/props/forged/market_cross.tscn") as PackedScene).instantiate() as Node3D
	var solid: PackedVector3Array = PackedVector3Array()
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		for p: Vector3 in (shape.shape as ConvexPolygonShape3D).points:
			solid.append(shape.transform * p * 0.93)                                     # MARKET_CROSS_SCALE
	body.free()
	var box: AABB = part_box(solid)
	assert_true(absf(seen.size.y + seen.position.y - box.end.y) < 0.4, "as high as its collision")
	assert_true(maxf(seen.size.x, seen.size.z) < maxf(box.size.x, box.size.z) + 0.3, "its steps are no wider than what stops the player")


func part_box(verts: PackedVector3Array) -> AABB:
	var box: AABB = AABB(verts[0], Vector3.ZERO)
	for v: Vector3 in verts:
		box = box.expand(v)
	return box


## `foot`: the wall's foot at u = 0; `windows`: the u of their middles.
func _check_wall(faces: PackedVector3Array, foot: Vector3, along: Vector3, out: Vector3, length: float, windows: Array[float]) -> void:
	var open: int = 0
	var covered: int = 0
	var u: float = 0.35
	while u < length - 0.3:
		var off: float = INF
		for middle: float in windows:
			off = minf(off, absf(u - middle))
		for v: float in [0.45, 1.3, 2.1, 2.9, 4.2]:
			var at: Vector3 = foot + along * u + Vector3.UP * v
			var hit: bool = _hit(faces, at - out * 1.5, at + out * 0.6)
			if off > 1.5 or v < 0.7 or v > 4.0:
				open += int(not hit)
			elif off < 0.6:
				covered += int(hit)
		u += 0.31
	assert_eq(open, 0, "places with nothing behind them in the wall towards %s" % out)
	assert_eq(covered, 0, "places of a window that are covered in the wall towards %s" % out)


## Whether a triangle that shows its front to `from` lies between the two.
func _hit(faces: PackedVector3Array, from: Vector3, to: Vector3) -> bool:
	for i: int in range(0, faces.size(), 3):
		if (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).dot(to - from) < 0.0 and Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false
