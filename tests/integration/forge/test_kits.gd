extends TestCase
## M0-13: the kit conversion. The test street uses at most 30 materials, every wall and floor module snaps to the 2 m
## grid and touches its neighbours within 1 cm, every shared material file loads, each tree has 3 LOD levels and a billboard,
## modules have collision on layer 1 and grass/ferns have none, and the remap covers every material of the kits.

const STREET: String = "res://scenes/arenas/test_street.tscn"
const TOL: float = 0.011
const MAX_MATERIALS: int = 30
const TREES: Array[String] = ["pine-1", "pine-2", "pine-3", "pine-4", "pine-5", "dead-tree-1", "dead-tree-2", "dead-tree-3", "dead-tree-4", "dead-tree-5",
		"pine-tall-1", "pine-tall-2", "pine-tall-3"]
const RANGES: Array[Array] = [[0.0, 25.0], [25.0, 60.0], [60.0, 110.0], [110.0, 0.0]]
const LEVEL_NODES: Array[String] = ["Lod0", "Lod1", "Lod2", "Billboard"]
const LOD_NODES: Array[String] = ["Lod0", "Lod1", "Lod2"]
const MATERIALS_DIR: String = "res://assets/forged/materials/"


class Box:
	var node: Node3D
	var kind: String
	var aabb: AABB


var _street: Node3D


func before_each() -> void:
	var ps: PackedScene = load(STREET) as PackedScene
	assert_not_null(ps, "test_street.tscn loads")
	_street = ps.instantiate() as Node3D


func after_each() -> void:
	if _street != null:
		_street.free()


static func _local_aabb(node: Node, xf: Transform3D, acc: Array[AABB]) -> void:
	var here: Transform3D = xf
	var n3: Node3D = node as Node3D
	if n3 != null:
		here = xf * n3.transform
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		acc.append(here * mi.mesh.get_aabb())
	for c: Node in node.get_children():
		_local_aabb(c, here, acc)


## World AABB (in street space) of a module placed directly under the street root.
static func _world_aabb(module: Node3D) -> AABB:
	var parts: Array[AABB] = []
	for c: Node in module.get_children():
		_local_aabb(c, Transform3D.IDENTITY, parts)
	var mesh_self: MeshInstance3D = module as MeshInstance3D
	if mesh_self != null and mesh_self.mesh != null:
		parts.append(mesh_self.mesh.get_aabb())
	var box: AABB = parts[0]
	for p: AABB in parts:
		box = box.merge(p)
	return module.transform * box


func _modules() -> Array[Box]:
	var out: Array[Box] = []
	for n: Node in _street.get_children():
		if n.is_in_group("kit_module") and n is Node3D:
			var b: Box = Box.new()
			b.node = n as Node3D
			b.kind = str(n.get_meta("module", ""))
			b.aabb = _world_aabb(b.node)
			out.append(b)
	return out


static func _on_grid(v: float, unit: float, offset: float) -> bool:
	var k: float = (v - offset) / unit
	return absf(k - roundf(k)) * unit <= TOL


func _collect_materials(node: Node, found: Dictionary) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s: int in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(s)
			if m != null:
				found[m.resource_path] = true
	for c: Node in node.get_children():
		_collect_materials(c, found)


func test_street_has_modules() -> void:
	var mods: Array[Box] = _modules()
	var walls: int = 0
	var floors: int = 0
	var roofs: int = 0
	for b: Box in mods:
		match b.kind:
			"wall":
				walls += 1
			"floor":
				floors += 1
			"roof":
				roofs += 1
	assert_true(walls >= 60, "at least 60 wall modules, got %d" % walls)
	assert_true(floors >= 30, "at least 30 floor modules, got %d" % floors)
	assert_eq(roofs, 6, "six roofs")


func test_street_uses_at_most_30_materials() -> void:
	var found: Dictionary = {}
	_collect_materials(_street, found)
	# tree scenes are instanced packed scenes: their meshes are children of the street too
	assert_true(found.size() <= MAX_MATERIALS, "street uses %d materials (max %d): %s" % [found.size(), MAX_MATERIALS, found.keys()])
	assert_true(found.size() >= 8, "sanity: at least 8 materials, got %d" % found.size())
	for k: Variant in found.keys():
		assert_true(str(k).begins_with(MATERIALS_DIR), "material is a shared file, not embedded in a kit: %s" % str(k))


func test_modules_snap_to_the_2m_grid() -> void:
	for b: Box in _modules():
		var p: Vector3 = b.node.position
		assert_true(_on_grid(p.x, 1.0, 0.0) and _on_grid(p.z, 1.0, 0.0), "%s on the 1 m lattice: %s" % [b.node.name, p])
		var x_even: bool = _on_grid(p.x, 2.0, 0.0)
		var z_even: bool = _on_grid(p.z, 2.0, 0.0)
		if b.kind == "wall":
			assert_true(x_even != z_even, "%s: wall plane on an even line, centre on an odd one: %s" % [b.node.name, p])
		elif b.kind == "floor":
			assert_true(not x_even and not z_even, "%s: floor centre on odd,odd: %s" % [b.node.name, p])
		# length of a wall or floor along its run is one module (2 m, 4 m for arches) within 1 cm
		if b.kind == "wall" or b.kind == "floor":
			var along: float = maxf(b.aabb.size.x, b.aabb.size.z) if b.kind == "wall" else b.aabb.size.x
			var module_len: float = roundf(along / 2.0) * 2.0
			assert_true(absf(along - module_len) <= TOL, "%s length %.3f is a multiple of 2 m" % [b.node.name, along])


func test_neighbouring_modules_touch() -> void:
	var mods: Array[Box] = _modules()
	var checked: int = 0
	for a: Box in mods:
		if a.kind != "wall":
			continue
		var along_x: bool = a.aabb.size.x > a.aabb.size.z
		var has_neighbour: bool = false
		for b: Box in mods:
			if b == a or b.kind != "wall":
				continue
			var b_along_x: bool = b.aabb.size.x > b.aabb.size.z
			if b_along_x != along_x:
				continue
			# collinear: same plane coordinate of the node origin, and touching ends
			var same_line: bool = absf((a.node.position.z - b.node.position.z) if along_x else (a.node.position.x - b.node.position.x)) <= TOL
			if not same_line:
				continue
			var gap: float
			if along_x:
				gap = maxf(a.node.position.x - b.node.position.x, b.node.position.x - a.node.position.x) - 2.0
			else:
				gap = maxf(a.node.position.z - b.node.position.z, b.node.position.z - a.node.position.z) - 2.0
			if absf(gap) <= TOL:
				has_neighbour = true
				break
		assert_true(has_neighbour, "%s at %s has a wall neighbour touching within 1 cm" % [a.node.name, a.node.position])
		checked += 1
	assert_true(checked >= 60, "checked %d walls" % checked)


func test_floors_tile_without_gaps() -> void:
	var floors: Array[Box] = []
	for b: Box in _modules():
		if b.kind == "floor":
			floors.append(b)
	for a: Box in floors:
		var neighbours: int = 0
		for b: Box in floors:
			if a == b:
				continue
			var dx: float = absf(a.node.position.x - b.node.position.x)
			var dz: float = absf(a.node.position.z - b.node.position.z)
			if (absf(dx - 2.0) <= TOL and dz <= TOL) or (absf(dz - 2.0) <= TOL and dx <= TOL):
				neighbours += 1
		assert_true(neighbours >= 2, "%s has at least 2 touching floor neighbours (has %d)" % [a.node.name, neighbours])


func test_shared_materials_load() -> void:
	var dir: DirAccess = DirAccess.open(MATERIALS_DIR)
	assert_not_null(dir, "materials dir")
	var n: int = 0
	for f: String in dir.get_files():
		if f.ends_with(".tres"):
			var m: Material = load(MATERIALS_DIR + f) as Material
			assert_not_null(m, f + " loads")
			n += 1
	assert_true(n >= 30, "at least 30 shared materials, got %d" % n)


func test_each_tree_has_three_lods_and_a_billboard() -> void:
	for t: String in TREES:
		var ps: PackedScene = load("res://scenes/props/nature/%s.tscn" % t) as PackedScene
		assert_not_null(ps, t + " scene loads")
		if ps == null:
			continue
		var root: Node = ps.instantiate()
		for lvl: int in 4:
			var level_name: String = LEVEL_NODES[lvl]
			var node: Node = root.get_node_or_null(NodePath(level_name))
			assert_not_null(node, "%s has %s" % [t, level_name])
			if node == null:
				continue
			var gi: GeometryInstance3D = _first_geometry(node)
			assert_not_null(gi, "%s %s has a mesh" % [t, level_name])
			if gi == null:
				continue
			var rng: Array = RANGES[lvl]
			var want_begin: float = rng[0]
			var want_end: float = rng[1]
			assert_almost(gi.visibility_range_begin, want_begin, 0.01, "%s %s begin" % [t, level_name])
			assert_almost(gi.visibility_range_end, want_end, 0.01, "%s %s end" % [t, level_name])
		var tris: Array[int] = []
		for lvl: int in 3:
			var level_node: Node = root.get_node_or_null(NodePath(LOD_NODES[lvl]))
			var gi2: GeometryInstance3D = _first_geometry(level_node) if level_node != null else null
			var mi: MeshInstance3D = gi2 as MeshInstance3D
			var count: int = 0
			if mi != null and mi.mesh != null:
				var am: ArrayMesh = mi.mesh as ArrayMesh
				for s: int in am.get_surface_count():
					count += am.surface_get_array_index_len(s) / 3
			tris.append(count)
		assert_true(tris[0] > tris[1] and tris[1] > tris[2] and tris[2] > 0, "%s triangles fall with distance: %s" % [t, tris])
		var trunk: StaticBody3D = root.get_node_or_null("Trunk") as StaticBody3D
		assert_not_null(trunk, t + " has a trunk collider")
		if trunk != null:
			assert_eq(trunk.collision_layer, 1, t + " trunk on layer 1")
		root.free()


func _first_geometry(node: Node) -> GeometryInstance3D:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		return gi
	for c: Node in node.get_children():
		var r: GeometryInstance3D = _first_geometry(c)
		if r != null:
			return r
	return null


func _has_collision(node: Node) -> bool:
	if node is CollisionShape3D:
		return true
	for c: Node in node.get_children():
		if _has_collision(c):
			return true
	return false


func test_collision_on_modules_and_none_on_foliage() -> void:
	var solid: Array[String] = ["res://assets/library/quaternius-medieval-village-megakit/models/structures/quaternius-medieval-village-megakit/lowpoly_structure_quaternius-medieval-village-megakit_wall-plaster-straight_unrigged.glb",
			"res://assets/library/quaternius-fantasy-props-megakit/models/props/quaternius-fantasy-props-megakit/lowpoly_prop_quaternius-fantasy-props-megakit_barrel_unrigged.glb"]
	for path: String in solid:
		var inst: Node = (load(path) as PackedScene).instantiate()
		assert_true(_has_collision(inst), "has collision: " + path.get_file())
		var body: StaticBody3D = _find_body(inst)
		assert_not_null(body, "static body: " + path.get_file())
		if body != null:
			assert_eq(body.collision_layer, 1, "layer 1: " + path.get_file())
		inst.free()
	var soft: Array[String] = ["res://assets/library/quaternius-stylized-nature-megakit/models/nature/quaternius-stylized-nature-megakit/lowpoly_nature_quaternius-stylized-nature-megakit_fern-1_unrigged.glb",
			"res://assets/library/quaternius-stylized-nature-megakit/models/nature/quaternius-stylized-nature-megakit/lowpoly_nature_quaternius-stylized-nature-megakit_grass-wispy-tall_unrigged.glb"]
	for path: String in soft:
		var inst2: Node = (load(path) as PackedScene).instantiate()
		assert_false(_has_collision(inst2), "no collision: " + path.get_file())
		inst2.free()


func _find_body(node: Node) -> StaticBody3D:
	var b: StaticBody3D = node as StaticBody3D
	if b != null:
		return b
	for c: Node in node.get_children():
		var r: StaticBody3D = _find_body(c)
		if r != null:
			return r
	return null


func test_remap_covers_every_kit_material() -> void:
	var rep_text: String = FileAccess.get_file_as_string("res://assets/forged/kits/report.json")
	assert_true(rep_text != "", "kits report exists")
	var parsed: Variant = JSON.parse_string(rep_text)
	assert_true(parsed is Dictionary, "report parses")
	if not (parsed is Dictionary):
		return
	var rep: Dictionary = parsed
	var foreign: Array = rep.get("foreign_materials", ["missing"])
	assert_eq(foreign.size(), 0, "no kit piece keeps a library-embedded material: %s" % [foreign.slice(0, 5)])
	var fails: Array = rep.get("grid_failures", ["missing"])
	assert_eq(fails.size(), 0, "all grid-checked pieces are on the 2 m grid: %s" % [fails.slice(0, 5)])
