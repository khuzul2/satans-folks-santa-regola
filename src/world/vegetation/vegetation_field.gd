class_name VegetationField
extends Node3D
## Runtime vegetation of the slice (M1-11, architecture.md 8.1): the scattered cells of
## content_src/world/out/vegetation.json as MultiMeshInstance3D, one per species per LOD per 16 m cell.
## Trees keep the LOD ranges authored in scenes/props/nature/<tree>.tscn (25 / 60 / 110 m, billboard after);
## the billboard fades out at recipe lod_ranges.billboard_end (inside the fog). Rocks and ferns and grass are
## a single level with their own visibility end. Trunks and rocks get one StaticBody3D per cell with one
## collider per instance (static: cheaper to keep than to stream, 2 k shapes). A boulder (recipe `collision_hull`) gets the
## convex hull of its mesh, because no cylinder follows a broad, irregular rock. The other single meshes get a cylinder
## with height and centre from the mesh AABB (recipe `collision_height` overrides), trees the one of their scene's Trunk/Shape.
## Tree levels LOD1, LOD2 and Billboard, and the single-level rocks, ferns and grass, are built in coarse 32 m cells
## (COARSE_SIZE; recipe `coarse_size` overrides); LOD0 and the colliders stay in 16 m cells. Godot measures
## visibility_range to the centre of a node's AABB, so a coarse cell switches as a whole: an instance's switch
## distance is off by up to its distance from the cell centre (<= 22 m in a 32 m cell, ~11 m in a 16 m cell).
## Consequences, chosen on purpose: LOD0's 25 m switch stays within ~11 m; LOD1 begins COARSE_BEGIN_SHIFT (the offset of
## a 16 m cell centre inside its 32 m cell) before 25 m so there is never a hole where LOD0 has gone and LOD1 has not
## come (<= 11 m of overlap); LOD1, LOD2 and the billboard share cells, so 60 m and 110 m are exact for each pair (the
## pair swaps as a whole, up to 22 m off for an instance); ferns, grass and rocks pop by cell (ground cover, 38-130 m).
## A tree with the recipe key `light_shadow` casts the shadow of its LOD1 mesh, drawn for the shadow alone, where LOD0 stands: its
## levels are the same boughs with fewer faces, and lamps and sun draw every shadow again.
## A single mesh with the recipe key `far_meshes` (the old bare trees) gives way to lighter ones with distance, in the same 32 m cells.
## The player's Graphics level stretches the distances between a tree's levels (GraphicsTuning.tree_range), also on the nodes
## already built; the billboard's far end and the single-level species stay.
## A species with the recipe key `sight_radius` (the firs) has low boughs that hide who stands behind them: two upright faces crossed in the
## trunk, that far to each side at scale 1 and as high as the trunk's body, on the layer Layers.SIGHT. Eyes stop there; bodies and things pass
## and meet the thin trunk alone. Faces and not a solid, so that whoever stands in the boughs is hidden by the trunk's far side only.
## A single mesh with the recipe key `others` (fallen logs, heaps of branches) comes in more shapes, one to a square; one with `lies` leans
## with the ground under it instead of standing upright. An entry is a path, or {mesh, far_meshes} where the shape has levels of its own (the pollards).
## Delivered as scenes/world/poi/poi_vegetation.tscn (PlaceLoader puts its origin on the ground at (0, 0);
## data holds absolute world coordinates, so children are offset by the node's global position).

const RECIPE_PATH: String = "res://content_src/world/vegetation.json"
const DATA_PATH: String = "res://content_src/world/out/vegetation.json"
const LEVEL_NODES: Array[String] = ["Lod0", "Lod1", "Lod2", "Billboard"]
const MISTED_FROM_M: float = 150.0   # single-level species drawn this far or further: the gnarled trees and pollards
const FLOATS_PER_INSTANCE: int = 12
const OTHER_NAME: String = "%s~%d"   # species, which of its other shapes
const ROUND_META: StringName = &"round_solid"   # on a convex shape that stands in the open like a trunk: a boulder (read by the navigation bake)
const TRUNK_HEIGHT: float = 4.0
const LIES_M: float = 0.9   # the ground is measured at least this far to each side of what lies on it
const RIM: float = 1.35                  # a forged boulder reaches this far from its middle at scale 1
const MOST_SUNK: float = 0.45            # of the rim: a boulder never goes under altogether
## Coarse cell size in metres for tree levels 2 and 3 (LEVEL_NODES) and for single-level species.
const COARSE_SIZE: float = 32.0
## A 16 m cell centre lies at most this far from the centre of the 32 m cell that holds it (8 * sqrt(2)).
const COARSE_BEGIN_SHIFT: float = 11.4

## Species name -> {kind, levels: Array[{mesh, xform, begin, begin_margin, end, end_margin, shadows}], radius, height}
var species: Dictionary = {}
var cells: Dictionary[Vector2i, Node3D] = {}
var instance_total: int = 0
var multimesh_total: int = 0
var collider_total: int = 0
var tree_total: int = 0
var billboard_end: float = 270.0
## Recipe lod_ranges.scale shortens every tree level's begin/end together (R2-V performance pass).
var lod_scale: float = 1.0
var _clearings: Array[Vector4] = []    # sight lines to the named stones: nothing grows or lies in them
var _lean_of: PackedFloat32Array = PackedFloat32Array()
var _tree_levels: Dictionary[MultiMeshInstance3D, Dictionary] = {}   # node -> its level, ranges at tree_range 1
var _recipe: Dictionary = {}
var _shape_cache: Dictionary = {}
var _positions: Dictionary = {}  # species -> PackedVector3Array of world positions
var _coarse: Dictionary = {}     # "species|level|cx|cz" -> {species, level, key, list: Array[Transform3D]}
var coarse_node: Node3D = null
var collider_max_height: Dictionary = {}  # species -> tallest collider cylinder (tests)


func _ready() -> void:
	build()
	Settings.graphics_changed.connect(_apply_tree_ranges)


## Builds every cell. Safe to call once; a second call does nothing.
func build() -> void:
	if not cells.is_empty():
		return
	var recipe_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECIPE_PATH))
	var data_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not recipe_parsed is Dictionary or not data_parsed is Dictionary:
		push_error("VegetationField: cannot read %s or %s (run tools/world/scatter_vegetation.tscn)" % [RECIPE_PATH, DATA_PATH])
		return
	_recipe = recipe_parsed
	var data: Dictionary = data_parsed
	billboard_end = JsonUtil.get_float(JsonUtil.get_dict(_recipe, "lod_ranges"), "billboard_end", 270.0)
	lod_scale = JsonUtil.get_float(JsonUtil.get_dict(_recipe, "lod_ranges"), "scale", 1.0)
	_clearings = NamedStones.load_clearings()
	var names: Array = JsonUtil.get_array(data, "species")
	var infos: Dictionary = JsonUtil.get_dict(_recipe, "species")
	for n: Variant in names:
		var info: Dictionary = JsonUtil.get_dict(infos, str(n))
		_load_species(str(n), info)
		var others: Array = JsonUtil.get_array(info, "others")
		for k: int in range(others.size()):
			var shape: Dictionary = info.duplicate()
			if others[k] is Dictionary:
				var own: Dictionary = others[k]                    # a tree brings its own lighter levels
				shape.merge(own, true)
			else:
				shape["mesh"] = others[k]
			_load_species(OTHER_NAME % [n, k + 1], shape)
	var origin: Vector3 = global_position if is_inside_tree() else position
	for entry: Variant in JsonUtil.get_array(data, "cells"):
		_build_cell(entry, names, origin)
	_build_coarse()


func _load_species(species_name: String, info: Dictionary) -> void:
	var kind: String = JsonUtil.get_string(info, "kind")
	var levels: Array[Dictionary] = []
	var radius: float = JsonUtil.get_float(info, "collision_radius", 0.0)
	var height: float = TRUNK_HEIGHT
	var shape_offset: Vector3 = Vector3(0.0, height * 0.5, 0.0)
	var hull: PackedVector3Array = PackedVector3Array()   # recipe `collision_hull`: at scale 1
	if kind == "tree":
		var packed: PackedScene = load(JsonUtil.get_string(info, "scene")) as PackedScene
		if packed == null:
			push_error("VegetationField: cannot load %s" % species_name)
			return
		var root: Node3D = packed.instantiate() as Node3D
		for level_name: String in LEVEL_NODES:
			var holder: Node3D = root.get_node_or_null(level_name) as Node3D
			var mi: MeshInstance3D = _first_mesh(holder)
			if mi == null:
				continue
			var end: float = mi.visibility_range_end
			if level_name == "Billboard":
				end = billboard_end
			levels.append({
				"mesh": mi.mesh,
				"xform": _relative_transform(mi, root),
				"begin": mi.visibility_range_begin * lod_scale,
				"begin_margin": mi.visibility_range_begin_margin,
				"end": end if level_name == "Billboard" else end * lod_scale,
				"end_margin": 10.0 if level_name == "Billboard" else mi.visibility_range_end_margin,
				"shadows": level_name == "Lod0",
				"tree": true,
				"slot": LEVEL_NODES.find(level_name),
			})
			if level_name == "Lod1" and JsonUtil.get_bool(info, "light_shadow", false):
				levels[0]["shadows"] = false
				levels[0]["shadow_mesh"] = mi.mesh
				levels[0]["shadow_xform"] = _relative_transform(mi, root)
		var shape_node: CollisionShape3D = root.get_node_or_null("Trunk/Shape") as CollisionShape3D
		if shape_node != null:
			var cyl: CylinderShape3D = shape_node.shape as CylinderShape3D
			if cyl != null:
				radius = cyl.radius
				height = cyl.height
				shape_offset = _relative_transform(shape_node, root).origin
		root.free()
	else:
		var packed_mesh: PackedScene = load(JsonUtil.get_string(info, "mesh")) as PackedScene
		if packed_mesh == null:
			push_error("VegetationField: cannot load mesh of %s" % species_name)
			return
		var mesh_root: Node3D = packed_mesh.instantiate() as Node3D
		var mi2: MeshInstance3D = _first_mesh(mesh_root)
		if mi2 != null:
			var box: AABB = _relative_transform(mi2, mesh_root) * mi2.mesh.get_aabb()
			height = box.size.y
			shape_offset = box.get_center()
			if JsonUtil.get_bool(info, "collision_hull", false):
				var in_root: Transform3D = _relative_transform(mi2, mesh_root)
				hull = in_root * mi2.mesh.create_convex_shape(true, false).points
			if info.has("collision_height"):
				height = JsonUtil.get_float(info, "collision_height", height)
				shape_offset.y = box.position.y + height * 0.5
			var visible_end: float = JsonUtil.get_float(info, "visible_end", 60.0)
			# a tree of one level that is drawn far off stands in the foot mist like the others (LOOK-1)
			levels.append({
				"mesh": FarHaze.misted_mesh(mi2.mesh) if visible_end >= MISTED_FROM_M else mi2.mesh,
				"xform": _relative_transform(mi2, mesh_root),
				"begin": 0.0,
				"begin_margin": 0.0,
				"end": visible_end,
				"end_margin": 4.0,
				"shadows": kind == "rock" and JsonUtil.get_bool(info, "shadow", true),
				"slot": 0,
			})
			_add_far_meshes(levels, JsonUtil.get_array(info, "far_meshes"), JsonUtil.get_bool(info, "own_shadow", false))
			if not JsonUtil.get_array(info, "far_meshes").is_empty():
				shape_offset = Vector3(0.0, shape_offset.y, 0.0)     # an old tree's crown reaches further to one side: its trunk stands on the axis
		mesh_root.free()
	species[species_name] = {"kind": kind, "levels": levels, "radius": radius, "height": height, "offset": shape_offset,
			"lean": JsonUtil.get_float(info, "lean_deg"), "hull": hull, "lies": JsonUtil.get_bool(info, "lies", false), "others": JsonUtil.get_array(info, "others").size(), "sight_radius": JsonUtil.get_float(info, "sight_radius", 0.0)}


## Recipe key `far_meshes` of a single mesh: [[path, from this many metres on], ...], lighter meshes that take over with distance. The first of
## them casts the shadow of the near one too, unless `own_shadow` is set: a few single trees save a node each that way (the pollards).
func _add_far_meshes(levels: Array[Dictionary], far: Array, own_shadow: bool) -> void:
	for i: int in range(far.size()):
		var entry: Array = far[i]
		var packed: PackedScene = load(str(entry[0])) as PackedScene
		if packed == null:
			push_error("VegetationField: cannot load %s" % str(entry[0]))
			return
		var root: Node3D = packed.instantiate() as Node3D
		var mi: MeshInstance3D = _first_mesh(root)
		var level: Dictionary = levels[-1].duplicate()
		level["mesh"] = FarHaze.misted_mesh(mi.mesh)
		level["xform"] = _relative_transform(mi, root)
		level["begin"] = JsonUtil.to_float(entry[1])
		level["slot"] = LEVEL_NODES.size() - 1 if i == far.size() - 1 else i + 1
		level["shadows"] = i == 0
		root.free()
		for near: Dictionary in [levels[-1], level] as Array[Dictionary]:
			near["tree"] = true                                # the player's Graphics level stretches these distances like the other trees'
		levels[-1]["end"] = level["begin"]
		levels[-1]["end_margin"] = 0.0
		if i == 0 and not own_shadow:
			levels[0]["shadows"] = false
			levels[0]["shadow_mesh"] = level["mesh"]
			levels[0]["shadow_xform"] = level["xform"]
		levels.append(level)


static func _first_mesh(node: Node) -> MeshInstance3D:
	if node == null:
		return null
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		return mi
	for child: Node in node.get_children():
		var found: MeshInstance3D = _first_mesh(child)
		if found != null:
			return found
	return null


## Transform of `node` relative to `root` (both outside the tree), through the parent chain.
static func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var current: Node3D = node
	while current != null and current != root:
		t = current.transform * t
		current = current.get_parent() as Node3D
	return t


## Recipe species key `lean_deg`: how far a tree of it leans at most. Which way and how far comes from its place, so the data
## file needs no more numbers and trunk, picture card and collider lean alike.
static func lean_at(at: Vector3, most_deg: float) -> Basis:
	if most_deg <= 0.0:
		return Basis.IDENTITY
	var mixed: int = posmod(roundi(at.x * 100.0) * 7919 + roundi(at.z * 100.0) * 104729, 1000003)
	var way: float = TAU * float(mixed % 997) / 997.0
	return Basis(Vector3(cos(way), 0.0, sin(way)), deg_to_rad(most_deg) * sqrt(float(mixed % 89) / 88.0))


## The most a tree leans, for each species of the data file.
func _leans(names: Array) -> PackedFloat32Array:
	if _lean_of.size() != names.size():
		_lean_of.clear()
		for species_name: Variant in names:
			var info: Dictionary = species.get(str(species_name), {})
			var most: float = info.get("lean", 0.0)
			_lean_of.append(most)
	return _lean_of


func _build_cell(entry: Variant, names: Array, origin: Vector3) -> void:
	var cell: Dictionary = entry
	var key: Vector2i = Vector2i(JsonUtil.get_int(cell, "cx"), JsonUtil.get_int(cell, "cz"))
	var node: Node3D = Node3D.new()
	node.name = "c_%d_%d" % [key.x, key.y]
	add_child(node)
	cells[key] = node
	var data: Array = JsonUtil.get_array(cell, "d")
	var per_species: Dictionary = {}
	var leans: PackedFloat32Array = _leans(names)
	var i: int = 0
	while i + 5 < data.size():
		var sid: int = JsonUtil.to_int(data[i])
		var list: Array = per_species.get(sid, [])
		var at: Vector3 = Vector3(JsonUtil.to_float(data[i + 1]), JsonUtil.to_float(data[i + 2]), JsonUtil.to_float(data[i + 3]))
		if _in_sight_line(str(names[sid]), at, JsonUtil.to_float(data[i + 5])):
			i += 6
			continue
		list.append(Transform3D(lean_at(at, leans[sid]) * Basis(Vector3.UP, JsonUtil.to_float(data[i + 4])).scaled(Vector3.ONE * JsonUtil.to_float(data[i + 5])),
				at - origin))
		per_species[sid] = list
		i += 6
	var body: StaticBody3D = null
	var boughs: StaticBody3D = null
	for sid_key: Variant in per_species.keys():
		var sid: int = sid_key
		var species_name: String = str(names[sid])
		if not species.has(species_name):
			continue
		var info: Dictionary = species[species_name]
		var placed: Array = per_species[sid]
		instance_total += placed.size()
		var world_list: PackedVector3Array = _positions.get(species_name, PackedVector3Array())
		for pl: Variant in placed:
			var pxf: Transform3D = pl
			world_list.append(pxf.origin + origin)
		_positions[species_name] = world_list
		var radius: float = info["radius"]
		if info["lies"]:
			var hull: PackedVector3Array = info["hull"]
			_lay_down(placed, origin, radius, 0.0 if hull.is_empty() else RIM)
		var shape_name: String = _shape_in(species_name, placed)
		var shape: Dictionary = species[shape_name]
		_add_multimeshes(node, shape_name, shape, placed)
		var kind: String = info["kind"]
		if (kind == "tree" or kind == "rock") and radius > 0.0:
			if body == null:
				body = StaticBody3D.new()
				body.name = "Trunks"
				body.collision_layer = Layers.WORLD
				body.collision_mask = 0
				node.add_child(body)
			_add_colliders(body, shape_name, shape, placed)
			if kind == "tree":
				tree_total += placed.size()
			var sight: float = JsonUtil.get_float(info, "sight_radius", 0.0)
			if sight > 0.0:
				if boughs == null:
					boughs = StaticBody3D.new()
					boughs.name = "Boughs"
					boughs.collision_layer = Layers.SIGHT
					boughs.collision_mask = 0
					node.add_child(boughs)
				_add_boughs(boughs, sight, info, placed)


## Leans what lies on the ground with it: a trunk, and a boulder too, whose downhill side would hang in the air if it stood upright (P3-89).
func _lay_down(placed: Array, origin: Vector3, radius: float, rim: float) -> void:
	var field: HeightField = HeightField.shared()
	for i: int in range(placed.size()):
		var at: Transform3D = placed[i]
		var x: float = at.origin.x + origin.x
		var z: float = at.origin.z + origin.z
		var far: float = maxf(LIES_M, radius * at.basis.get_scale().x)
		var up: Vector3 = Vector3(field.height_at(x - far, z) - field.height_at(x + far, z), 2.0 * far,
				field.height_at(x, z - far) - field.height_at(x, z + far)).normalized()
		var leant: Transform3D = Transform3D(Basis(Quaternion(Vector3.UP, up)) * at.basis, at.origin)
		if rim > 0.0:
			leant.origin.y -= _hangs_over(leant.origin + origin, up, rim * at.basis.get_scale().x)
		placed[i] = leant


## How far the ground falls away under the rim of a boulder, `rim` metres from its middle, that leans with the slope: on the edge
## of a bank the slope alone does not say it.
static func _hangs_over(at: Vector3, up: Vector3, rim: float) -> float:
	var over: float = 0.0
	for k: int in range(8):
		var side: Vector2 = Vector2.from_angle(TAU * k / 8.0) * rim
		var plane: float = at.y - (up.x * side.x + up.z * side.y) / up.y
		over = maxf(over, plane - HeightField.shared().height_at(at.x + side.x, at.z + side.y))
	return minf(over, rim * MOST_SUNK)


## The shape a species has in a cell. One for all of a coarse square, so that more shapes are not drawn in more goes.
func _shape_in(species_name: String, placed: Array) -> String:
	var others: int = species[species_name]["others"]
	if others == 0:
		return species_name
	var at: Transform3D = placed[0]
	var k: int = posmod(floori(at.origin.x / COARSE_SIZE) * 7919 + floori(at.origin.z / COARSE_SIZE) * 104729, 1000003) % (others + 1)
	return species_name if k == 0 else OTHER_NAME % [species_name, k]


## True for a plant or rock that would stand between a named stone and the way it is seen from (LORE-1).
func _in_sight_line(species_name: String, at: Vector3, scale_value: float) -> bool:
	if _clearings.is_empty() or not species.has(species_name):
		return false
	var info: Dictionary = species[species_name]
	var kind: String = info["kind"]
	var footprint: float = JsonUtil.get_float(JsonUtil.get_dict(JsonUtil.get_dict(_recipe, "species"), species_name), "footprint", 0.8)
	var hides: float = NamedStones.screen_m(species_name, kind, footprint, scale_value)
	return hides > 0.0 and NamedStones.cleared(_clearings, Vector2(at.x, at.z), hides)


## Cell size in metres of level `slot` of a species of `kind`; 0 = the 16 m cell.
func _coarse_size(kind: String, slot: int) -> float:
	if kind == "tree" and slot < 1:
		return 0.0
	return JsonUtil.get_float(_recipe, "coarse_size", COARSE_SIZE)


func _build_coarse() -> void:
	if _coarse.is_empty():
		return
	coarse_node = Node3D.new()
	coarse_node.name = "Coarse"
	add_child(coarse_node)
	var keys: Array = _coarse.keys()
	keys.sort()
	for k: Variant in keys:
		var entry: Dictionary = _coarse[k]
		var species_name: String = entry["species"]
		var info: Dictionary = species[species_name]
		var raw: Array = info["levels"]
		var li: int = entry["level"]
		var level: Dictionary = raw[li]
		var key: Vector2i = entry["key"]
		var list: Array = entry["list"]
		var shifted: Dictionary = level.duplicate()
		if info["kind"] == "tree" and li == 1:
			shifted["shift"] = COARSE_BEGIN_SHIFT
		_add_level(coarse_node, "%s_L%d_%d_%d" % [species_name, li, key.x, key.y], shifted, list)


func _add_multimeshes(node: Node3D, species_name: String, info: Dictionary, placed: Array) -> void:
	var raw: Array = info["levels"]
	for li: int in range(raw.size()):
		var lv: Dictionary = raw[li]
		var slot: int = lv["slot"]
		var kind: String = info["kind"]
		var size: float = _coarse_size(kind, slot)
		if size > 0.0:
			for t: Variant in placed:
				var placed_xf: Transform3D = t
				var ck: Vector2i = Vector2i(floori(placed_xf.origin.x / size), floori(placed_xf.origin.z / size))
				var id: String = "%s|%d|%d|%d" % [species_name, li, ck.x, ck.y]
				if not _coarse.has(id):
					_coarse[id] = {"species": species_name, "level": li, "key": ck, "list": []}
				var entry: Dictionary = _coarse[id]
				var coarse_list: Array = entry["list"]
				coarse_list.append(placed_xf)
			continue
		var level: Dictionary = raw[li]
		_add_level(node, "%s_L%d" % [species_name, li], level, placed)


## A level, and where a lighter mesh casts its shadow, that one, drawn for the shadow alone.
func _add_level(node: Node3D, node_name: String, level: Dictionary, placed: Array) -> void:
	_add_level_multimesh(node, node_name, level, placed)
	if level.has("shadow_mesh"):
		var caster: Dictionary = level.duplicate()
		caster["mesh"] = level["shadow_mesh"]
		caster["xform"] = level["shadow_xform"]
		caster["shadows"] = true
		caster["shadows_only"] = true
		_add_level_multimesh(node, node_name + "_Shadow", caster, placed)


func _add_level_multimesh(node: Node3D, node_name: String, level: Dictionary, placed: Array) -> void:
	var xform: Transform3D = level["xform"]
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(placed.size() * FLOATS_PER_INSTANCE)
	var o: int = 0
	for t: Variant in placed:
		var placed_xf: Transform3D = t
		var m: Transform3D = placed_xf * xform
		var b: Basis = m.basis
		var p: Vector3 = m.origin
		buffer[o] = b.x.x
		buffer[o + 1] = b.y.x
		buffer[o + 2] = b.z.x
		buffer[o + 3] = p.x
		buffer[o + 4] = b.x.y
		buffer[o + 5] = b.y.y
		buffer[o + 6] = b.z.y
		buffer[o + 7] = p.y
		buffer[o + 8] = b.x.z
		buffer[o + 9] = b.y.z
		buffer[o + 10] = b.z.z
		buffer[o + 11] = p.z
		o += FLOATS_PER_INSTANCE
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = level["mesh"]
	mm.instance_count = placed.size()
	mm.buffer = buffer
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	if level.get("tree", false):
		_tree_levels[mmi] = level
	_set_range(mmi, level)
	mmi.visibility_range_begin_margin = level["begin_margin"]
	mmi.visibility_range_end_margin = level["end_margin"]
	var shadows: bool = level["shadows"]
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if level.get("shadows_only", false):
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	# The far trees of the slice stand in the foot mist (LOOK-1). The billboard level only: a nearer level may use the same
	# picture, and it keeps its own material.
	var slot: int = level.get("slot", -1)
	if slot == LEVEL_NODES.find("Billboard") and mm.mesh.get_surface_count() == 1:
		var own: Material = mm.mesh.surface_get_material(0)
		if own != null and own.resource_path in [FarHaze.BILLBOARD_MATERIAL, FarHaze.BILLBOARD_TALL_MATERIAL, FarHaze.BILLBOARD_DEAD_MATERIAL]:
			mmi.material_override = FarHaze.billboard_material(own.resource_path)
	node.add_child(mmi)
	multimesh_total += 1


## Begin and end of `level` at the player's Graphics level. The coarse shift is in metres and comes off afterwards.
func _set_range(mmi: MultiMeshInstance3D, level: Dictionary) -> void:
	var begin: float = level["begin"]
	var end: float = level["end"]
	if level.get("tree", false):
		var k: float = GraphicsQuality.tuning().tree_range[Settings.graphics_level]
		var shift: float = level.get("shift", 0.0)
		begin = maxf(0.0, begin * k - shift)
		var slot: int = level["slot"]
		if slot != LEVEL_NODES.find("Billboard"):
			end *= k
	mmi.visibility_range_begin = begin
	mmi.visibility_range_end = end


func _apply_tree_ranges() -> void:
	for mmi: MultiMeshInstance3D in _tree_levels:
		_set_range(mmi, _tree_levels[mmi])


func _add_colliders(body: StaticBody3D, species_name: String, info: Dictionary, placed: Array) -> void:
	var radius: float = info["radius"]
	var height: float = info["height"]
	var offset: Vector3 = info["offset"]
	var hull: PackedVector3Array = info["hull"]
	for t: Variant in placed:
		var xf: Transform3D = t
		var s: float = xf.basis.get_scale().x
		# shapes are shared between instances of nearly the same size; a hull is never smaller than the stone it stands for
		var steps: int = roundi(s * 20.0) if hull.is_empty() else ceili(s * 20.0 - 0.001)
		var col: CollisionShape3D = CollisionShape3D.new()
		col.basis = xf.basis.orthonormalized()
		var shape_height: float = height * steps / 20.0
		if hull.is_empty():
			var shape_key: int = (steps * 1000 + roundi(radius * 100.0)) * 1000 + roundi(height * 10.0)
			if not _shape_cache.has(shape_key):
				var cylinder: CylinderShape3D = CylinderShape3D.new()
				cylinder.radius = radius * steps / 20.0
				cylinder.height = shape_height
				_shape_cache[shape_key] = cylinder
			col.shape = _shape_cache[shape_key]
			col.position = xf.origin + xf.basis * offset
		else:
			var hull_key: String = "%s|%d" % [species_name, steps]
			if not _shape_cache.has(hull_key):
				var convex: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
				convex.points = Transform3D(Basis.from_scale(Vector3.ONE * (steps / 20.0)), Vector3.ZERO) * hull
				convex.set_meta(ROUND_META, true)
				_shape_cache[hull_key] = convex
			col.shape = _shape_cache[hull_key]
			col.position = xf.origin            # the hull's points are in the rock's own frame
		var tallest: float = collider_max_height.get(species_name, 0.0)
		collider_max_height[species_name] = maxf(tallest, shape_height)
		body.add_child(col)
		collider_total += 1


func _add_boughs(body: StaticBody3D, radius: float, info: Dictionary, placed: Array) -> void:
	var height: float = info["height"]
	var offset: Vector3 = info["offset"]
	for t: Variant in placed:
		var xf: Transform3D = t
		var steps: int = roundi(xf.basis.get_scale().x * 20.0)
		var key: String = "boughs|%.2f|%d" % [radius, steps]
		if not _shape_cache.has(key):
			var out: float = radius * steps / 20.0
			var up: Vector3 = Vector3.UP * height * steps / 40.0
			var faces: PackedVector3Array = PackedVector3Array()
			for side: Vector3 in [Vector3.RIGHT * out, Vector3.BACK * out] as Array[Vector3]:
				faces.append_array([-side - up, side - up, side + up, -side - up, side + up, -side + up])
			var cross: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
			cross.backface_collision = true
			cross.set_faces(faces)
			_shape_cache[key] = cross
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = _shape_cache[key]
		col.basis = xf.basis.orthonormalized()
		col.position = xf.origin + xf.basis * offset
		body.add_child(col)


## World-space positions of every instance of species whose name starts with `prefix` (tests and tools).
func positions_of(prefix: String) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for species_name: Variant in _positions.keys():
		if str(species_name).begins_with(prefix):
			var list: PackedVector3Array = _positions[species_name]
			out.append_array(list)
	return out
