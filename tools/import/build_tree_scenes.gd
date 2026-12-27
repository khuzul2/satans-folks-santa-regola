class_name BuildTreeScenes
extends Node
## Builds scenes/props/nature/<tree>.tscn for the forged pine-1..5 (firs) and pine-tall-1..3 and for dead-tree-1..5: LOD0, LOD1, LOD2 (the dead
## trees' by Decimate) and the crossed-card billboard, each with visibility_range set per art-direction.md 9
## (LOD1 25 m, LOD2 60 m, billboard 110 m), plus a trunk collision cylinder (layer 1). Run after tools/forge/build_trees.py
## and a fresh import: python tools/gd.py tool res://tools/import/build_tree_scenes.tscn

const NATURE_LIB: String = "res://assets/library/quaternius-stylized-nature-megakit/models/nature/quaternius-stylized-nature-megakit/lowpoly_nature_quaternius-stylized-nature-megakit_%s_unrigged.glb"
const FORGED: String = "res://assets/forged/nature/%s_%s.glb"
const FORGED_TREES: Array[String] = ["pine-1", "pine-2", "pine-3", "pine-4", "pine-5", "pine-tall-1", "pine-tall-2", "pine-tall-3"]
const FORGED_LOD0: String = "res://assets/forged/nature/%s.glb"
const OUT_DIR: String = "res://scenes/props/nature/"
## Range limits in metres: [begin, end] (end 0 = no limit).
const LEVELS: Array[Array] = [[0.0, 25.0], [25.0, 60.0], [60.0, 110.0], [110.0, 0.0]]
const LEVEL_NAMES: Array[String] = ["Lod0", "Lod1", "Lod2", "Billboard"]
const MARGIN: float = 3.0
const BILLBOARD_LIVE: String = "res://assets/forged/materials/mat_billboard_tree.tres"
## Dead trees stay grey at a distance: their cards do not share the material that takes the leaf green (VIS-27).
const BILLBOARD_DEAD: String = "res://assets/forged/materials/mat_billboard_dead.tres"
## The tall pines show their trunks: on their cards the green takes the leaves alone.
const BILLBOARD_TALL: String = "res://assets/forged/materials/mat_billboard_tall.tres"
const TRUNK_HEIGHT: float = 4.0
const TRUNK_MIN_R: float = 0.15
const TRUNK_MAX_R: float = 0.9
## Low boughs and dead sticks of a fir are bark too and reach down to a walker's knees: only what stands this near its axis is trunk.
const FIR_TRUNK_REACH: float = 0.2


func _ready() -> void:
	var trees: Array[String] = []
	for i: int in range(1, 6):
		trees.append("dead-tree-%d" % i)
	trees.append_array(FORGED_TREES)
	var failed: int = 0
	for tree: String in trees:
		failed += _build(tree)
	print("[TREES] built %d scenes failed=%d" % [trees.size(), failed])
	get_tree().quit(1 if failed > 0 else 0)


func _build(tree: String) -> int:
	var forged: bool = FORGED_TREES.has(tree)
	var sources: Array[String] = [FORGED_LOD0 % tree if forged else NATURE_LIB % tree, FORGED % [tree, "lod1"], FORGED % [tree, "lod2"], FORGED % [tree, "bb"]]
	var root: Node3D = Node3D.new()
	root.name = tree
	var trunk_r: float = TRUNK_MIN_R
	var trunk_at: Vector2 = Vector2.ZERO
	for lvl: int in 4:
		var ps: PackedScene = load(sources[lvl]) as PackedScene
		if ps == null:
			push_error("tree %s: cannot load %s" % [tree, sources[lvl]])
			root.free()
			return 1
		var inst: Node = ps.instantiate()
		inst.name = LEVEL_NAMES[lvl]
		root.add_child(inst)
		inst.owner = root
		root.set_editable_instance(inst, true)
		var rng: Array = LEVELS[lvl]
		var r_begin: float = rng[0]
		var r_end: float = rng[1]
		_set_ranges(inst, r_begin, r_end)
		if lvl == 3 and billboard_material(tree) != BILLBOARD_LIVE:
			_set_material(inst, load(billboard_material(tree)) as Material)
		if lvl == 0:
			if forged:      # a pine or fir bends and stands on a flared foot: what stops a walker is the trunk from the knee to over his head
				var box: Rect2 = _trunk_box(inst, 0.5, 2.2, INF if tree.begins_with("pine-tall") else FIR_TRUNK_REACH)
				trunk_at = box.get_center()
				trunk_r = clampf(maxf(box.size.x, box.size.y) * 0.5, TRUNK_MIN_R, TRUNK_MAX_R)
			else:
				trunk_r = _trunk_radius(inst, -INF, 0.6)
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Trunk"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	body.owner = root
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.name = "Shape"
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = trunk_r
	cyl.height = TRUNK_HEIGHT
	cs.shape = cyl
	cs.position = Vector3(trunk_at.x, TRUNK_HEIGHT * 0.5, trunk_at.y)
	body.add_child(cs)
	cs.owner = root
	var packed: PackedScene = PackedScene.new()
	var err: int = packed.pack(root)
	root.free()
	if err != OK:
		push_error("tree %s: pack failed %d" % [tree, err])
		return 1
	var save_err: int = ResourceSaver.save(packed, OUT_DIR + tree + ".tscn")
	if save_err != OK:
		push_error("tree %s: save failed %d" % [tree, save_err])
		return 1
	return 0


static func billboard_material(tree: String) -> String:
	if tree.begins_with("pine-tall"):
		return BILLBOARD_TALL
	return BILLBOARD_DEAD if tree.begins_with("dead") else BILLBOARD_LIVE


func _set_material(node: Node, mat: Material) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		var mesh: ArrayMesh = mi.mesh.duplicate() as ArrayMesh
		for s: int in mesh.get_surface_count():
			mesh.surface_set_material(s, mat)
		mi.mesh = mesh
	for c: Node in node.get_children():
		_set_material(c, mat)


func _set_ranges(node: Node, begin: float, end: float) -> void:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		gi.visibility_range_begin = begin
		gi.visibility_range_end = end
		gi.visibility_range_begin_margin = MARGIN if begin > 0.0 else 0.0
		gi.visibility_range_end_margin = MARGIN if end > 0.0 else 0.0
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	for c: Node in node.get_children():
		_set_ranges(c, begin, end)


## Radius of the trunk near the ground: the widest horizontal spread of the bark between two heights.
func _trunk_radius(node: Node, from_y: float, to_y: float) -> float:
	var best: float = TRUNK_MIN_R
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		var mesh: Mesh = mi.mesh
		for s: int in mesh.get_surface_count():
			var mat: Material = mesh.surface_get_material(s)
			if mat == null or not mat.resource_path.contains("bark"):
				continue
			var arrays: Array = mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				if v.y >= from_y and v.y < to_y:
					best = maxf(best, Vector2(v.x, v.z).length())
	for c: Node in node.get_children():
		best = maxf(best, _trunk_radius(c, from_y, to_y))
	return clampf(best, TRUNK_MIN_R, TRUNK_MAX_R)


## The ground plan (x, z) of the bark between two heights, as far as `reach` from the axis.
func _trunk_box(node: Node, from_y: float, to_y: float, reach: float) -> Rect2:
	var box: Rect2 = Rect2()
	for found: Node in ([node] as Array[Node]) + node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat == null or not mat.resource_path.contains("bark"):
				continue
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var here: Vector2 = Vector2(v.x, v.z)
				if v.y >= from_y and v.y < to_y and here.length() < reach:
					box = Rect2(here, Vector2.ZERO) if box == Rect2() else box.expand(here)
	return box
