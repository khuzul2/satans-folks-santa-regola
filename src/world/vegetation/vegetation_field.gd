class_name VegetationField
extends Node3D
## Runtime vegetation of the slice (M1-11, architecture.md 8.1): the scattered cells of
## content_src/world/out/vegetation.json as MultiMeshInstance3D, one per species per LOD per 16 m cell.
## Trees keep the LOD ranges authored in scenes/props/nature/<tree>.tscn (25 / 60 / 110 m, billboard after);
## the billboard fades out at recipe lod_ranges.billboard_end (inside the fog). Rocks and ferns and grass are
## a single level with their own visibility end. Trunks and rocks get one StaticBody3D per cell with one
## cylinder per instance (static: cheaper to keep than to stream, 2 k shapes).
## Delivered as scenes/world/poi/poi_vegetation.tscn (PlaceLoader puts its origin on the ground at (0, 0);
## data holds absolute world coordinates, so children are offset by the node's global position).

const RECIPE_PATH: String = "res://content_src/world/vegetation.json"
const DATA_PATH: String = "res://content_src/world/out/vegetation.json"
const LEVEL_NODES: Array[String] = ["Lod0", "Lod1", "Lod2", "Billboard"]
const FLOATS_PER_INSTANCE: int = 12
const TRUNK_HEIGHT: float = 4.0

## Species name -> {kind, levels: Array[{mesh, xform, begin, begin_margin, end, end_margin, shadows}], radius, height}
var species: Dictionary = {}
var cells: Dictionary[Vector2i, Node3D] = {}
var instance_total: int = 0
var multimesh_total: int = 0
var collider_total: int = 0
var tree_total: int = 0
var billboard_end: float = 270.0
var _recipe: Dictionary = {}
var _shape_cache: Dictionary = {}
var _positions: Dictionary = {}  # species -> PackedVector3Array of world positions


func _ready() -> void:
	build()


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
	var names: Array = JsonUtil.get_array(data, "species")
	var infos: Dictionary = JsonUtil.get_dict(_recipe, "species")
	for n: Variant in names:
		_load_species(str(n), JsonUtil.get_dict(infos, str(n)))
	var origin: Vector3 = global_position if is_inside_tree() else position
	for entry: Variant in JsonUtil.get_array(data, "cells"):
		_build_cell(entry, names, origin)


func _load_species(species_name: String, info: Dictionary) -> void:
	var kind: String = JsonUtil.get_string(info, "kind")
	var levels: Array[Dictionary] = []
	var radius: float = JsonUtil.get_float(info, "collision_radius", 0.0)
	var height: float = TRUNK_HEIGHT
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
				"begin": mi.visibility_range_begin,
				"begin_margin": mi.visibility_range_begin_margin,
				"end": end,
				"end_margin": 10.0 if level_name == "Billboard" else mi.visibility_range_end_margin,
				"shadows": level_name == "Lod0" or level_name == "Lod1",
			})
		var shape_node: CollisionShape3D = root.get_node_or_null("Trunk/Shape") as CollisionShape3D
		if shape_node != null:
			var cyl: CylinderShape3D = shape_node.shape as CylinderShape3D
			if cyl != null:
				radius = cyl.radius
				height = cyl.height
		root.free()
	else:
		var packed_mesh: PackedScene = load(JsonUtil.get_string(info, "mesh")) as PackedScene
		if packed_mesh == null:
			push_error("VegetationField: cannot load mesh of %s" % species_name)
			return
		var mesh_root: Node3D = packed_mesh.instantiate() as Node3D
		var mi2: MeshInstance3D = _first_mesh(mesh_root)
		if mi2 != null:
			levels.append({
				"mesh": mi2.mesh,
				"xform": _relative_transform(mi2, mesh_root),
				"begin": 0.0,
				"begin_margin": 0.0,
				"end": JsonUtil.get_float(info, "visible_end", 60.0),
				"end_margin": 4.0,
				"shadows": kind == "rock",
			})
		mesh_root.free()
	species[species_name] = {"kind": kind, "levels": levels, "radius": radius, "height": height}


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


func _build_cell(entry: Variant, names: Array, origin: Vector3) -> void:
	var cell: Dictionary = entry
	var key: Vector2i = Vector2i(JsonUtil.get_int(cell, "cx"), JsonUtil.get_int(cell, "cz"))
	var node: Node3D = Node3D.new()
	node.name = "c_%d_%d" % [key.x, key.y]
	add_child(node)
	cells[key] = node
	var data: Array = JsonUtil.get_array(cell, "d")
	var per_species: Dictionary = {}
	var i: int = 0
	while i + 5 < data.size():
		var sid: int = JsonUtil.to_int(data[i])
		var list: Array = per_species.get(sid, [])
		list.append(Transform3D(
				Basis(Vector3.UP, JsonUtil.to_float(data[i + 4])).scaled(Vector3.ONE * JsonUtil.to_float(data[i + 5])),
				Vector3(JsonUtil.to_float(data[i + 1]), JsonUtil.to_float(data[i + 2]), JsonUtil.to_float(data[i + 3])) - origin))
		per_species[sid] = list
		i += 6
	var body: StaticBody3D = null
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
		_add_multimeshes(node, species_name, info, placed)
		var kind: String = info["kind"]
		var radius: float = info["radius"]
		if (kind == "tree" or kind == "rock") and radius > 0.0:
			if body == null:
				body = StaticBody3D.new()
				body.name = "Trunks"
				body.collision_layer = Layers.WORLD
				body.collision_mask = 0
				node.add_child(body)
			_add_colliders(body, info, placed)
			if kind == "tree":
				tree_total += placed.size()


func _add_multimeshes(node: Node3D, species_name: String, info: Dictionary, placed: Array) -> void:
	var levels: Array[Dictionary] = []
	var raw: Array = info["levels"]
	for lv: Variant in raw:
		var d: Dictionary = lv
		levels.append(d)
	for li: int in range(levels.size()):
		var level: Dictionary = levels[li]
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
		mmi.name = "%s_L%d" % [species_name, li]
		mmi.multimesh = mm
		mmi.visibility_range_begin = level["begin"]
		mmi.visibility_range_begin_margin = level["begin_margin"]
		mmi.visibility_range_end = level["end"]
		mmi.visibility_range_end_margin = level["end_margin"]
		var shadows: bool = level["shadows"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mmi)
		multimesh_total += 1


func _add_colliders(body: StaticBody3D, info: Dictionary, placed: Array) -> void:
	var radius: float = info["radius"]
	var height: float = info["height"]
	for t: Variant in placed:
		var xf: Transform3D = t
		var s: float = xf.basis.get_scale().x
		var shape_key: int = roundi(s * 20.0) * 1000 + roundi(radius * 100.0)
		var shape: CylinderShape3D = null
		if _shape_cache.has(shape_key):
			shape = _shape_cache[shape_key]
		else:
			shape = CylinderShape3D.new()
			shape.radius = radius * roundi(s * 20.0) / 20.0
			shape.height = height * roundi(s * 20.0) / 20.0
			_shape_cache[shape_key] = shape
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = shape
		col.position = xf.origin + Vector3(0.0, shape.height * 0.5, 0.0)
		body.add_child(col)
		collider_total += 1


## World-space positions of every instance of species whose name starts with `prefix` (tests and tools).
func positions_of(prefix: String) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for species_name: Variant in _positions.keys():
		if str(species_name).begins_with(prefix):
			var list: PackedVector3Array = _positions[species_name]
			out.append_array(list)
	return out
