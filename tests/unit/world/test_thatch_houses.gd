extends TestCase
## MOOD-7: the poor houses wear one low thatched roof each, the better houses have shingles, no two thatched houses show the same
## side, each roof sits on its walls, and every aged house tells the shader where its openings are. Read from the baked meshes.

const BAKED: String = "res://scenes/world/buildings/%s_mesh.res"
const THATCHED: Array[String] = ["poi_house_1", "poi_house_2", "poi_house_3", "poi_house_4", "poi_house_5", "poi_house_6", "poi_house_7",
		"poi_house_8", "poi_square_row_1", "poi_square_row_2", "poi_square_row_3", "poi_square_row_4", "poi_square_row_5",
		"poi_herbalist", "poi_housekeeper"]
const SHINGLED: Array[String] = ["poi_baker", "poi_smith", "poi_rectory", "poi_priest_house"]
const OPEN_FRONT: String = "poi_smith"      # the smithy has no door, its ground floor is open
const THATCH: String = "mat_thatch"
const TILES: String = "mat_slate_roof"
const SHINGLES: String = "mat_house_wood"
const SHINGLES_RISE: float = 4.8        # from the walls' top to the ridge
const INN: String = "res://scenes/world/poi/poi_inn_shell.res"
const KIT_ROOF: String = "res://assets/library/quaternius-medieval-village-megakit/models/structures/quaternius-medieval-village-megakit/lowpoly_structure_quaternius-medieval-village-megakit_roof-round-tiles-6x10_unrigged.glb"
const MATERIALS: String = "res://assets/forged/materials/"
const ROOM: String = "res://scenes/world/buildings/%s_room.res"
const PANE: String = "res://scenes/world/buildings/clear_window_glow.tres"
const STOREY: float = 3.0
const WALL_TOP: float = 3.12
## Where the fringe may end above the floor: loose straws hang 0.25 m below the eave.
const STRAW_CLEAR: float = 1.8
const TRIANGLES: int = 2800


## material name -> its vertices in one baked mesh.
func _parts(path: String) -> Dictionary[String, PackedVector3Array]:
	var out: Dictionary[String, PackedVector3Array] = {}
	var mesh: ArrayMesh = load(path) as ArrayMesh
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		out[mesh.surface_get_material(s).resource_path.get_file().get_basename()] = verts
	return out


func _box(points: PackedVector3Array) -> AABB:
	var box: AABB = AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	return box


func test_the_listed_houses_and_no_others_are_thatched() -> void:
	assert_eq(VillageHouses.THATCHED.size(), THATCHED.size(), "the builder's list")
	for id: String in THATCHED:
		assert_true(VillageHouses.THATCHED.has(id), "%s is on the builder's list" % id)
		var parts: Dictionary[String, PackedVector3Array] = _parts(BAKED % id)
		assert_true(parts.has(THATCH), "%s wears thatch" % id)
		assert_false(parts.has(TILES), "%s keeps no tiles, awning or second roof" % id)
	for id: String in SHINGLED:
		var parts: Dictionary[String, PackedVector3Array] = _parts(BAKED % id)
		assert_false(parts.has(THATCH), "%s has no thatch" % id)
		assert_false(parts.has(TILES), "%s keeps none of the kit's tiles" % id)
		var wood: AABB = _box(parts[SHINGLES])
		assert_true(wood.end.y > STOREY + SHINGLES_RISE, "%s has shingles up to its ridge (%.2f)" % [id, wood.end.y])
	var inn: Dictionary[String, PackedVector3Array] = _parts(INN)
	assert_true(inn.has(TILES) and not inn.has(THATCH), "the inn keeps its tiles")


func test_each_roof_sits_on_its_walls() -> void:
	for id: String in THATCHED:
		var parts: Dictionary[String, PackedVector3Array] = _parts(BAKED % id)
		if not parts.has(THATCH):
			continue
		var roof: AABB = _box(parts[THATCH])
		var plaster: PackedVector3Array = parts.get("mat_plaster", PackedVector3Array())
		# GLASS-1: the inner faces of the walls are baked into the room of the house.
		plaster.append_array(_parts(ROOM % id)["mat_plaster"])
		var walls: AABB = _box(plaster)
		var wall_top: float = walls.end.y
		assert_true(absf(wall_top - STOREY) < 0.35 or absf(wall_top - 2.0 * STOREY) < 0.35, "%s: a gable rises to %.2f m" % [id, wall_top])
		assert_true(roof.position.y < wall_top - 0.3, "%s: the eave hangs over the wall top, no gap (%.2f)" % [id, roof.position.y])
		# On two storeys the straw droops at the four corners only, beside the lit windows and never in front of them.
		var low: float = wall_top - STOREY + STRAW_CLEAR
		var drooped: float = INF
		for p: Vector3 in parts[THATCH]:
			var corner: Vector2 = Vector2(minf(p.x - roof.position.x, roof.end.x - p.x), minf(p.z - roof.position.z, roof.end.z - p.z))
			if wall_top < 1.5 * STOREY or corner.length() > 1.1:
				low = minf(low, p.y)
			drooped = minf(drooped, p.y)
		assert_true(low >= wall_top - STOREY + STRAW_CLEAR, "%s: the straw stays clear of heads and of upper windows (%.2f)" % [id, low])
		assert_true(drooped > low - 0.4 and drooped > STRAW_CLEAR, "%s: no corner hangs lower than an arm's length (%.2f)" % [id, drooped])
		for side: float in [walls.position.x - roof.position.x, walls.position.z - roof.position.z,
				roof.end.x - walls.end.x, roof.end.z - walls.end.z]:
			assert_true(side > 0.3 and side < 1.1, "%s: the straw reaches %.2f m past the wall" % [id, side])


func test_the_drooping_corners_stay_clear_of_upper_panes() -> void:
	for id: String in ["poi_house_2", "poi_square_row_1", "poi_square_row_3", "poi_square_row_5"]:
		var scene: Node = (load("res://content_src/buildings/%s.tscn" % id) as PackedScene).instantiate()
		var straw: PackedVector3Array = _parts(BAKED % id)[THATCH]
		var panes: int = 0
		for child: Node in scene.get_children():
			var pane: MeshInstance3D = child as MeshInstance3D
			if pane == null or pane.position.y < STOREY or pane.material_override == null \
					or pane.material_override.resource_path != PANE:
				continue
			panes += 1
			var glass: AABB = pane.mesh.get_aabb()          # in the shape of the window's glass, from the foot of its wall
			var to_pane: Transform3D = pane.transform.affine_inverse()
			var lowest: float = INF
			for p: Vector3 in straw:
				var off: Vector3 = to_pane * p - glass.get_center()
				if absf(off.x) < glass.size.x * 0.5 and off.z > 0.0:
					lowest = minf(lowest, p.y)
			assert_true(lowest > STOREY + STRAW_CLEAR, "%s: no straw hangs in front of the pane at %s (%.2f)" % [id, pane.position, lowest])
		assert_true(panes > 0, "%s has lit upper windows" % id)
		scene.free()


func test_no_two_thatched_houses_of_one_size_lie_alike() -> void:
	var seen: Dictionary[String, String] = {}
	for id: String in THATCHED:
		var verts: PackedVector3Array = _parts(BAKED % id).get(THATCH, PackedVector3Array())
		var box: AABB = _box(verts)
		# The same piece in the same position has its extreme straws in the same places.
		var foot: Vector3 = Vector3(box.get_center().x, 0.0, box.get_center().z)
		var key: String = "%.2f %.2f" % [box.size.x, box.size.z]
		var far: Vector3 = Vector3.ZERO
		for p: Vector3 in verts:
			if Vector2(p.x - foot.x, p.z - foot.z).length() > Vector2(far.x, far.z).length():
				far = p - foot
		key += " %.2f %.2f" % [far.x, far.z]
		assert_false(seen.has(key), "%s lies like %s" % [id, seen.get(key, "")])
		seen[key] = id


func test_the_straw_is_cheap_and_gets_cheaper_with_distance() -> void:
	for id: String in THATCHED:
		var mesh: ArrayMesh = load(BAKED % id) as ArrayMesh
		for s: int in range(mesh.get_surface_count()):
			if mesh.surface_get_material(s).resource_path.get_file() != THATCH + ".tres":
				continue
			assert_true(mesh.surface_get_array_index_len(s) / 3 <= TRIANGLES, "%s: %d triangles of straw" % [id, mesh.surface_get_array_index_len(s) / 3])
			var data: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), s)
			var lods: Array = data.get("lods", [])
			assert_true(lods.size() >= 1, "%s: the straw has levels of detail" % id)


func test_the_shader_finds_the_wisps_of_the_fringe() -> void:
	# the .glb turns v round: the wisps must lie above AGE_WISPS there, nothing else may, and they hang at the eave
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/house_age.gdshaderinc")
	var bound: float = code.get_slice("const float AGE_WISPS = ", 1).get_slice(";", 0).to_float()
	assert_true(bound > 0.0, "the shader names the bound")
	for id: String in THATCHED:
		var mesh: ArrayMesh = load(BAKED % id) as ArrayMesh
		for s: int in range(mesh.get_surface_count()):
			if mesh.surface_get_material(s).resource_path.get_file() != THATCH + ".tres":
				continue
			var arrays: Array = mesh.surface_get_arrays(s)
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var wisps: int = 0
			var top: float = -INF
			var lowest: float = INF
			for i: int in range(uvs.size()):
				lowest = minf(lowest, verts[i].y)
				if uvs[i].y > bound:
					wisps += 1
					top = maxf(top, verts[i].y)
			assert_true(wisps > 300, "%s: %d corners of wisps" % [id, wisps])
			assert_true(top < lowest + 1.0, "%s: wisps only at the eave (up to %.2f m above the lowest)" % [id, top - lowest])


func test_aged_houses_mark_their_windows_doors_and_plain_walls() -> void:
	var ids: Array[String] = []
	ids.append_array(THATCHED)
	ids.append_array(SHINGLED)
	for id: String in ids:
		var mesh: ArrayMesh = load(BAKED % id) as ArrayMesh
		var window: bool = false
		var door: bool = false
		var bare: int = 0
		for s: int in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(s)
			if arrays[Mesh.ARRAY_TEX_UV2] == null:
				bare += 1
				continue
			var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			for m: Vector2 in marks:
				var kind: float = absf(m.x)              # a better house: minus, see the night test
				window = window or absf(kind - 10.0) < 1.9
				door = door or absf(kind - 14.0) < 1.9
		assert_eq(bare, 0, "%s: every surface carries the mark" % id)
		assert_true(window and (door or id == OPEN_FRONT), "%s: soot knows its windows (%s) and its door (%s)" % [id, window, door])


func test_the_open_smithy_ages_outside_only() -> void:
	var mesh: ArrayMesh = load(BAKED % OPEN_FRONT) as ArrayMesh
	var room: AABB = AABB(Vector3(-2.8, 0.3, -6.8), Vector3(5.6, 2.6, 5.4))
	var inside: int = 0
	var marked: int = 0
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for i: int in range(verts.size()):
			if room.has_point(verts[i]):
				inside += 1
				marked += 1 if absf(marks[i].x) >= 1.0 else 0
	assert_true(inside > 100, "the room has furniture and a hearth (%d)" % inside)
	assert_eq(marked, 0, "nothing in the smithy's room carries a mark")


func test_only_the_inn_ages_without_a_mark() -> void:
	# Shared stone, wood and tiles also stand in the church, the ruins and rooms, and the inn's own wood and plaster on its furniture
	# and doors: every box must be tied to the inn, or each mesh ages in its own frame.
	var checked: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(MATERIALS):
		if not file.ends_with(".tres"):
			continue
		var mat: ShaderMaterial = load(MATERIALS + file) as ShaderMaterial
		if mat == null or mat.get_shader_parameter(&"age_box") == null:
			continue
		checked.append(file.get_basename())
		var at: Variant = mat.get_shader_parameter(&"age_box_at")
		assert_true(at is Vector2, "%s: its box belongs to one place" % file)
		if at is Vector2:
			var place: Vector2 = at
			assert_almost(place.distance_to(_inn_at()), 0.0, 0.01, "%s: and that is the inn" % file)
	for wanted: String in ["mat_ruin_stone", "mat_slate_roof", "mat_planks", "mat_timber", "mat_church_stone", "mat_brick",
			"mat_inn_wood_aged", "mat_inn_plaster"]:
		assert_true(checked.has(wanted), "%s ages on the inn" % wanted)
	for indoors: String in ["mat_inn_planks_aged", "mat_inn_hearth_stone", "mat_inn_iron", "mat_inn_wool", "mat_inn_sack"]:
		assert_false(FileAccess.get_file_as_string(MATERIALS + indoors + ".tres").contains("age_"), "%s stands indoors and never ages" % indoors)


func test_what_a_kit_mesh_brings_along_is_no_mark() -> void:
	# build_inn.gd appends kit meshes as they are, with a UV2 of their own: it must lie below the threshold, every real mark above.
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/house_age.gdshaderinc")
	var value: RegExMatch = RegEx.create_from_string("const float AGE_MARKED = ([0-9.]+);").search(code)
	assert_true(value != null, "the shader names its threshold")
	assert_true(code.contains("mark.x >= AGE_MARKED ||") and code.contains("if (mark.x < AGE_MARKED)"), "and both places use it")
	if value == null:
		return
	var threshold: float = value.get_string(1).to_float()
	var inn: ArrayMesh = load(INN) as ArrayMesh
	var highest: float = 0.0
	for s: int in range(inn.get_surface_count()):
		var raw: Variant = inn.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV2]
		if raw is PackedVector2Array:
			var brought: PackedVector2Array = raw
			for m: Vector2 in brought:
				highest = maxf(highest, absf(m.x))
	assert_true(highest < threshold, "the inn's shell brings UV2 up to %.2f" % highest)
	var ids: Array[String] = []
	ids.append_array(THATCHED)
	ids.append_array(SHINGLED)
	for id: String in ids:
		var mesh: ArrayMesh = load(BAKED % id) as ArrayMesh
		var least: float = INF
		for s: int in range(mesh.get_surface_count()):
			var marks: PackedVector2Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV2]
			for m: Vector2 in marks:
				if m.x != 0.0:
					least = minf(least, absf(m.x))
		assert_true(least > threshold, "%s: its marks start at %.2f" % [id, least])


func test_nothing_carried_past_the_inn_ages() -> void:
	# A held haft copies mat_timber and its origin moves with the hand: only the building's own origin may count as the inn.
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/house_age.gdshaderinc")
	assert_true(code.contains("distance(age_box_at, origin) > AGE_AT_NEAR"), "the shader compares the origin with the inn's place")
	var value: RegExMatch = RegEx.create_from_string("const float AGE_AT_NEAR = ([0-9.]+);").search(code)
	assert_true(value != null and value.get_string(1).to_float() <= 0.05, "within a few centimetres")
	# and the inn itself does stand there
	var inn: Node3D = (load("res://scenes/world/poi/poi_inn.tscn") as PackedScene).instantiate() as Node3D
	for node: Node in inn.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node.mesh != null and mesh_node.mesh.resource_path == INN:
			assert_true(mesh_node.position.is_zero_approx() and mesh_node.get_parent() == inn, "the inn's shell stands at the inn's place")
	inn.free()


func test_only_the_better_houses_wear_the_worn_materials() -> void:
	var ids: Array[String] = []
	ids.append_array(THATCHED)
	ids.append_array(SHINGLED)
	for id: String in ids:
		var names: Array[String] = []
		names.assign(_parts(BAKED % id).keys())
		if HouseShell.of(id) != null:
			if ResourceLoader.exists(ROOM % id):
				names.append_array(_parts(ROOM % id).keys())   # a forged outside leaves the kit's plaster to the room
		for kin: String in ["mat_plaster", "mat_timber"]:
			assert_eq(names.has(kin + "_worn"), SHINGLED.has(id), "%s: %s_worn only in the better houses" % [id, kin])
			assert_eq(names.has(kin), THATCHED.has(id), "%s: the plain %s only under thatch" % [id, kin])
		assert_false(names.has("mat_planks") and SHINGLED.has(id), "%s: its boards are worn too" % id)


func test_the_better_houses_age_by_day_only() -> void:
	# Their approved night is the one from before the ageing (tools/world/house_night_guard.py measures it in pictures). The bake tells the
	# shader which houses these are by the sign of the mark; the shader leaves before the first stain when the day is over.
	var ids: Array[String] = []
	ids.append_array(THATCHED)
	ids.append_array(SHINGLED)
	for id: String in ids:
		var mesh: ArrayMesh = load(BAKED % id) as ArrayMesh
		var wrong: int = 0
		for s: int in range(mesh.get_surface_count()):
			var marks: PackedVector2Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV2]
			for m: Vector2 in marks:
				wrong += 1 if (m.x > 0.0 if SHINGLED.has(id) else m.x < 0.0) else 0
		assert_eq(wrong, 0, "%s: %s" % [id, "every mark says day only" if SHINGLED.has(id) else "no mark says day only"])
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/house_age.gdshaderinc")
	var body: String = code.get_slice("float house_age(", 1)
	assert_true(body.contains("bool tiled = uv2.x < 0.0;") and body.contains("bool inn = abs(uv2.x) < AGE_MARKED;"), "the shader knows them")
	var leave: int = body.find("if (soiled <= 0.0) {\n			return 0.0;")
	assert_true(body.contains("if (tiled || inn) {") and leave > 0, "at night it leaves them")
	assert_true(leave < body.find("albedo *=") and leave < body.find("albedo = "), "before it has changed any colour")
	var hours: RegExMatch = RegEx.create_from_string("soiled = smoothstep\\([0-9.]+, [0-9.]+, g_time_of_day\\) \\* \\(1.0 - smoothstep\\([0-9.]+, ([0-9.]+), g_time_of_day").search(body)
	assert_true(hours != null and hours.get_string(1).to_float() <= 20.6, "the stains are gone when the night light is up")


func test_no_hard_edge_in_the_straw_at_a_hip() -> void:
	# uv jumps at every hip: whatever is counted along it ended there in a square dark or pale patch.
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/house_age.gdshaderinc")
	var straw: String = code.get_slice("if (age_thatch) {", 1).get_slice("} else {\n		float along", 0)
	for line: String in straw.split("\n"):
		if line.contains("nz_") and line.contains("uv") and not line.contains("float rim"):
			assert_true(line.contains("flank"), "faded at the hips: %s" % line.strip_edges().left(60))


func test_the_inn_has_lost_some_tiles() -> void:
	var kit: Mesh = null
	var scene: Node = (load(KIT_ROOF) as PackedScene).instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		kit = (node as MeshInstance3D).mesh
	scene.free()
	for s: int in range(kit.get_surface_count()):
		if kit.surface_get_material(s).resource_path.get_file() != TILES + ".tres":
			continue
		var before: Array = kit.surface_get_arrays(s)
		var after: ArrayMesh = WornTiles.worn(kit, s)
		var was: PackedInt32Array = before[Mesh.ARRAY_INDEX]
		var now: PackedInt32Array = after.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var added: int = floori(float(now.size() - was.size()) / 3.0)
		assert_true(added > 0 and added <= 120, "no tile of the sheet is cut out, a few loose ones are added (%d triangles)" % added)
		# only the lower edge of the last course moves: higher up the sheet stays closed over the loft
		var high: Dictionary[Vector3, bool] = {}
		var old_verts: PackedVector3Array = before[Mesh.ARRAY_VERTEX]
		for v: Vector3 in old_verts:
			if absf(v.x) <= WornTiles.EAVE:
				high[v.snappedf(0.001)] = true
		var new_verts: PackedVector3Array = after.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in new_verts:
			if absf(v.x) <= WornTiles.EAVE:
				high.erase(v.snappedf(0.001))
		assert_eq(high.size(), 0, "the sheet above the eave is untouched")
	for side: float in [1.0, -1.0]:
		var gone: int = 0
		for z: float in WornTiles.CROWNS:
			gone += 1 if WornTiles.shift_at(side, z) < -0.2 else 0
		assert_true(gone >= 2 and gone <= 5, "a few tiles are missing at each eave (%d)" % gone)
		for i: int in [0, 1, WornTiles.CROWNS.size() - 2, WornTiles.CROWNS.size() - 1]:
			assert_eq(WornTiles.shift_at(side, WornTiles.CROWNS[i]), 0.0, "past the gable no board closes the gap: column %d stays" % i)


func test_the_material_tools_know_the_ageing() -> void:
	# A rerun of the two tools must not wash the houses clean.
	var kit: String = FileAccess.get_file_as_string("res://tools/forge/build_kit_materials.py")
	var inn: String = FileAccess.get_file_as_string("res://tools/forge/build_inn_materials.py")
	for mat_name: String in ["mat_plaster", "mat_plaster_worn", "mat_timber", "mat_timber_worn", "mat_planks", "mat_planks_worn", "mat_ruin_stone", "mat_brick", "mat_church_stone", "mat_slate_roof"]:
		var entry: String = kit.get_slice("\"%s\":" % mat_name, 1).get_slice("\"mat_", 0)
		assert_true(entry.contains("age("), "build_kit_materials.py ages %s" % mat_name)
	for mat_name: String in ["mat_inn_wood_aged", "mat_inn_plaster"]:
		var entry: String = inn.get_slice("\"%s\":" % mat_name, 1).get_slice("\"mat_inn_", 0)
		assert_true(entry.contains("age("), "build_inn_materials.py ages %s" % mat_name)


func test_a_chimney_comes_out_of_the_straw() -> void:
	for id: String in ["poi_house_2", "poi_house_5", "poi_square_row_1", "poi_square_row_3", "poi_square_row_5", "poi_herbalist"]:
		var scene: Node = (load("res://content_src/buildings/%s.tscn" % id) as PackedScene).instantiate()
		var stack: Node3D = null
		for child: Node in scene.get_children():
			if child.has_meta(VillageBuilder.STACK_META):
				stack = child as Node3D
		assert_true(stack != null, "%s has a stack through its roof" % id)
		if stack != null:
			var roof: PackedVector3Array = _parts(BAKED % id)[THATCH]
			var beside: float = INF
			for p: Vector3 in roof:
				var off: Vector2 = Vector2(p.x - stack.position.x, p.z - stack.position.z)
				if absf(off.x) < 0.45 and absf(off.y) < 0.45:
					beside = minf(beside, p.y)
			var open_side: Vector3 = stack.basis.x.normalized() * 0.4       # the piece has no wall at the foot of this side
			var uphill: float = -INF
			var downhill: float = -INF
			for p: Vector3 in roof:
				var off: Vector2 = Vector2(p.x - stack.position.x, p.z - stack.position.z)
				if off.length() < 1.6 and off.length() > 0.8:
					var way: float = off.normalized().dot(Vector2(open_side.x, open_side.z).normalized())
					if way > 0.8:
						uphill = maxf(uphill, p.y)
					elif way < -0.8:
						downhill = maxf(downhill, p.y)
			assert_true(uphill > downhill, "%s: the chimney's open side lies in the straw (%.2f, other side %.2f)" % [id, uphill, downhill])
			assert_true(stack.position.y < beside, "%s: the stack starts below the straw (%.2f, straw %.2f)" % [id, stack.position.y, beside])
			assert_true(stack.position.y + 3.0 * stack.scale.y > _box(roof).end.y, "%s: its mouth is above the ridge" % id)
		scene.free()


func _inn_at() -> Vector2:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/pois.json"))
	for entry: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = entry
		if JsonUtil.get_string(poi, "id") == "poi_inn":
			return Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
	return Vector2.ZERO
