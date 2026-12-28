class_name FallenTrees
extends Node3D
## Dead trees that came down in the woods: some lie on the ground with the earth still on their roots, some lean in a neighbour's crown, a few
## of them over the road. They are the standing dead trees of scenes/props/nature, laid by the list `fallen` in the data of ForestFloor
## (tools/world/scatter_forest.py); how high the foot lies comes from the terrain. Solid up to where a walker or a rider's head reaches, in short
## pieces, so that the navigation bake leaves the way under a leaning trunk open. DressingField adds it to the world.

const TREES_PATH: String = "res://scenes/props/nature/%s.tscn"
const LEVELS: Array[String] = ["Lod0", "Lod1", "Lod2"]
const FAR_M: float = 110.0
const SHADE_BY: Dictionary[String, float] = {"Lod1": 25.0, "Lod2": 60.0}   # the trunk's shadow is cast by this level up to so many metres
const ROOTS_SHADE_M: float = 25.0
const EARTH_SHADE_M: float = 45.0
const EARTH_SHADE_BIAS: float = 0.15     # the plate's shadow from its coarse levels: every shadow map draws it again
const ROOTS_FIT_M: float = 0.30      # the trunk's radius roots and earth are made for (floor.py)
const ROOTS: Array[String] = ["roots_a", "roots_c"]
const EARTH: Array[String] = ["plate_a", "plate_b"]
const EARTH_MATERIAL_PATH: String = "res://scenes/world/forest_earth.tres"   # the forest floor's, but seen as far as the tree
const PIECE_M: float = 1.4
const SOLID_UP_TO_M: float = 3.4     # above the ground
const THIN_M: float = 0.07           # a trunk this thin stops nobody
const TAPER: float = 0.85

var trees: Array[Transform3D] = []
var solid: StaticBody3D = null

var _field: HeightField = null
var _parts: Dictionary[String, Mesh] = {}
var _sources: Dictionary[String, Node3D] = {}     # one of each standing tree, while the fallen ones are laid


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	build()


func build() -> void:
	if solid != null:
		return
	_field = HeightField.shared()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ForestFloor.FOREST_DATA_PATH))
	if _field == null or not parsed is Dictionary:
		push_error("FallenTrees: cannot read %s (run tools/world/scatter_forest.py)" % ForestFloor.FOREST_DATA_PATH)
		return
	var scene: Node = (load(ForestFloor.FOREST_MESHES_PATH) as PackedScene).instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		if str(node.name) in ROOTS or str(node.name) in EARTH:
			_parts[str(node.name)] = (node as MeshInstance3D).mesh
	scene.free()
	var bark: Material = load(ForestFloor.ROOTS_MATERIAL_PATH) as Material
	var soil: Material = load(EARTH_MATERIAL_PATH) as Material
	solid = StaticBody3D.new()
	solid.name = "Solid"
	solid.collision_layer = Layers.WORLD
	solid.collision_mask = 0
	add_child(solid)
	var data: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(data, "fallen"):
		var item: Array = entry
		_lay(item, bark, soil)
	for source: Node3D in _sources.values():
		source.free()
	_sources.clear()


func _lay(item: Array, bark: Material, soil: Material) -> void:
	var tree_name: String = str(item[0])
	if not _sources.has(tree_name):
		_sources[tree_name] = (load(TREES_PATH % tree_name) as PackedScene).instantiate() as Node3D
	var source: Node3D = _sources[tree_name]
	var trunk: CylinderShape3D = (source.get_node("Trunk/Shape") as CollisionShape3D).shape as CylinderShape3D
	var size: float = JsonUtil.to_float(item[6])
	var radius: float = trunk.radius * size
	var down: bool = str(item[7]) == "down"
	var at: Transform3D = pose(_field, item, radius, down)
	trees.append(at)
	var root: Node3D = Node3D.new()
	root.name = "Fallen%d" % trees.size()
	add_child(root)
	root.transform = at
	var begin: float = 0.0
	var shade_from: float = 0.0
	var tall: float = 0.0
	for level: String in LEVELS:
		var from: MeshInstance3D = VegetationField._first_mesh(source.get_node(level))
		var show: MeshInstance3D = _show(root, from.mesh, VegetationField._relative_transform(from, source))
		show.visibility_range_begin = begin
		show.visibility_range_end = FAR_M if level == LEVELS[-1] else from.visibility_range_end
		show.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if SHADE_BY.has(level):
			_shade(root, from.mesh, show.transform, SHADE_BY[level]).visibility_range_begin = shade_from
			shade_from = SHADE_BY[level]
		begin = show.visibility_range_end
		tall = maxf(tall, (show.transform * from.mesh.get_aabb()).end.y)
	var fit: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * trunk.radius / ROOTS_FIT_M), Vector3.ZERO)
	var which: int = trees.size() % 2
	var roots: MeshInstance3D = _show(root, _parts[ROOTS[which]], fit)
	roots.material_override = bark
	var earth: MeshInstance3D = _show(root, _parts[EARTH[which]], fit)
	earth.material_override = soil
	for part: MeshInstance3D in [roots, earth] as Array[MeshInstance3D]:
		part.visibility_range_end = FAR_M
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shade(root, roots.mesh, fit, ROOTS_SHADE_M)
	_shade(root, earth.mesh, fit, EARTH_SHADE_M).lod_bias = EARTH_SHADE_BIAS
	_make_solid(at, radius, tall * size)


## The tree's own frame in the world: its foot on the ground, its trunk pointing where the item says.
static func pose(field: HeightField, item: Array, radius: float, down: bool) -> Transform3D:
	var way: float = deg_to_rad(JsonUtil.to_float(item[3]))
	var slope: float = deg_to_rad(JsonUtil.to_float(item[4]))
	var along: Vector3 = Vector3(cos(way) * cos(slope), sin(slope), sin(way) * cos(slope))
	var side: Vector3 = Vector3(-sin(way), 0.0, cos(way))
	var frame: Basis = Basis(along, deg_to_rad(JsonUtil.to_float(item[5]))) * Basis(side, along, side.cross(along))
	var x: float = JsonUtil.to_float(item[1])
	var z: float = JsonUtil.to_float(item[2])
	var foot: Vector3 = Vector3(x, field.height_at(x, z) + radius * (0.7 if down else 0.2), z)
	return Transform3D(frame.scaled_local(Vector3.ONE * JsonUtil.to_float(item[6])), foot)


func _show(root: Node3D, mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var show: MeshInstance3D = MeshInstance3D.new()
	show.mesh = mesh
	show.transform = at
	root.add_child(show)
	return show


## A mesh drawn for the shadows alone, up to `end` metres.
func _shade(root: Node3D, mesh: Mesh, at: Transform3D, end: float) -> MeshInstance3D:
	var shade: MeshInstance3D = _show(root, mesh, at)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.visibility_range_end = end
	return shade


func _make_solid(at: Transform3D, radius: float, tall: float) -> void:
	var along: Vector3 = at.basis.y.normalized()
	var frame: Basis = at.basis.orthonormalized()
	_piece(Transform3D(frame, at.origin - along * radius * 0.6), radius * 3.6, radius * 1.4)
	var s: float = 0.0
	while s < tall:
		var thick: float = radius * (1.0 - TAPER * (s + PIECE_M * 0.5) / tall)
		var mid: Vector3 = at.origin + along * (s + PIECE_M * 0.5)
		if thick < THIN_M or mid.y - thick - _field.height_at(mid.x, mid.z) > SOLID_UP_TO_M:
			return
		_piece(Transform3D(frame, mid), thick, PIECE_M)
		s += PIECE_M


func _piece(at: Transform3D, radius: float, long: float) -> void:
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = radius
	shape.height = long
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	holder.transform = at
	solid.add_child(holder)
