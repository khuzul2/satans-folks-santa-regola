extends TestCase
## The floor of the woods (ForestFloor, FallenTrees): every kind the data names has a mesh and its own material, roots lie at the foot of a tree,
## what is drawn follows the ground and stops nobody, and the dead trees that came down leave the roads free and are solid only where one can
## bump into them. (That the committed file is what the recipe builds: python tools/world/scatter_forest.py --check.)

const EYE: Vector3 = Vector3(0.0, 90.0, 300.0)       # the forest road
const CONTROL: String = "res://assets/forged/world/ground_ctl.png"
const WALKER_M: float = 2.2          # nothing hangs lower than this over a road
const ROOT_KINDS: Array[String] = ["roots", "rootsold"]

var _was: int = 1
var _made: Array[Node] = []


func before_each() -> void:
	_was = Settings.graphics_level
	Settings.graphics_level = 1


func after_each() -> void:
	Settings.graphics_level = _was
	for node: Node in _made:
		node.free()
	_made.clear()


func test_every_kind_has_a_mesh_and_a_material_of_its_own() -> void:
	var floor_of: ForestFloor = _floor()
	var scene: Node = (load(ForestFloor.FOREST_MESHES_PATH) as PackedScene).instantiate()
	for kind: Variant in JsonUtil.get_array(_data(), "kinds"):
		assert_not_null(scene.get_node_or_null(str(kind)), "forest_floor.glb has %s" % kind)
	scene.free()
	floor_of.show_round(EYE)
	var looks: Dictionary[String, Material] = {}
	for piece: MultiMeshInstance3D in _pieces(floor_of):
		looks[piece.name.get_slice("_", 0)] = piece.material_override
	assert_true(looks.has("bed") and looks.has("roots") and looks.has("thicket"), "round the forest road: %s" % [looks.keys()])
	assert_eq(looks["roots"].resource_path, ForestFloor.ROOTS_MATERIAL_PATH, "roots have bark")
	assert_eq(looks["thicket"].resource_path, ForestFloor.TALL_MATERIAL_PATH, "brushwood bows down where it ends")
	assert_eq(looks["bed"].resource_path, ForestFloor.FOREST_MATERIAL_PATH, "leaves sink into the ground")


func test_roots_lie_at_the_foot_of_a_tree() -> void:
	var stands: Dictionary[Vector2i, bool] = {}
	var wood: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VegetationField.DATA_PATH))
	for entry: Variant in JsonUtil.get_array(wood, "cells"):
		var cell: Dictionary = entry
		var d: Array = JsonUtil.get_array(cell, "d")
		for i: int in range(0, d.size(), 6):
			stands[_key(JsonUtil.to_float(d[i + 1]), JsonUtil.to_float(d[i + 3]))] = true
	var data: Dictionary = _data()
	var kinds: Array = JsonUtil.get_array(data, "kinds")
	var roots: int = 0
	var alone: int = 0
	for entry: Variant in JsonUtil.get_array(data, "items"):
		var item: Array = entry
		if str(kinds[JsonUtil.to_int(item[0])]).get_slice("_", 0) in ROOT_KINDS:
			roots += 1
			alone += 0 if stands.has(_key(JsonUtil.to_float(item[1]), JsonUtil.to_float(item[2]))) else 1
	assert_true(roots > 500, "%d trees with roots" % roots)
	assert_eq(alone, 0, "roots without a tree: scatter_forest.py has to run again")


func test_the_floor_lies_on_the_ground_and_stops_nobody() -> void:
	var floor_of: ForestFloor = _floor()
	floor_of.show_round(EYE)
	var field: HeightField = HeightField.shared()
	var off: int = 0
	var seen: int = 0
	for piece: MultiMeshInstance3D in _pieces(floor_of):
		var cell: Node3D = piece.get_parent() as Node3D
		assert_eq(piece.layers, WorldEnvironmentController.SMALL_THINGS_LAYER, "%s: sun and moon draw no shadow of it" % piece.name)
		for i: int in range(piece.multimesh.instance_count):
			var at: Vector3 = cell.position + piece.multimesh.get_instance_transform(i).origin
			seen += 1
			off += 1 if absf(at.y - field.height_at(at.x, at.z)) > 0.005 else 0
	assert_true(seen > 100, "%d patches round the forest road" % seen)
	assert_eq(off, 0, "patches off the ground")
	assert_true(floor_of.find_children("*", "CollisionObject3D", true, false).is_empty(), "nothing of it is solid")


func test_fallen_trees_leave_the_roads_free() -> void:
	var fallen: FallenTrees = _fallen()
	var control: Image = (load(CONTROL) as Texture2D).get_image()
	if control.is_compressed():
		control.decompress()
	var field: HeightField = HeightField.shared()
	var over: int = 0
	var low: PackedStringArray = PackedStringArray()
	for at: Transform3D in fallen.trees:
		var along: Vector3 = at.basis.y.normalized()
		var crosses: bool = false
		for k: int in range(0, 44):
			var p: Vector3 = at.origin + along * 0.25 * k
			var edge: float = control.get_pixel(clampi(roundi(p.x + 511.5), 0, 1023), clampi(roundi(p.z + 511.5), 0, 1023)).r * 8.0 - 3.0
			if edge > 0.0:
				continue
			crosses = true
			if p.y - 0.4 - field.height_at(p.x, p.z) < WALKER_M:
				low.append("(%.0f, %.0f)" % [p.x, p.z])
		over += 1 if crosses else 0
	assert_true(fallen.trees.size() > 40, "%d trees came down" % fallen.trees.size())
	assert_true(over >= 2, "%d hang over a road" % over)
	assert_true(low.is_empty(), "a trunk lies across a road at %s" % ", ".join(low))


func test_a_fallen_tree_is_solid_where_one_can_bump_into_it() -> void:
	var fallen: FallenTrees = _fallen()
	assert_eq(fallen.solid.collision_layer, Layers.WORLD, "it is a thing of the world")
	var field: HeightField = HeightField.shared()
	var high: int = 0
	var pieces: Array[Node] = fallen.solid.get_children()
	for node: Node in pieces:
		var piece: CollisionShape3D = node as CollisionShape3D
		var thick: float = (piece.shape as CylinderShape3D).radius
		high += 1 if piece.position.y - thick - field.height_at(piece.position.x, piece.position.z) > FallenTrees.SOLID_UP_TO_M else 0
	assert_true(pieces.size() > fallen.trees.size() * 3, "%d pieces for %d trees" % [pieces.size(), fallen.trees.size()])
	assert_eq(high, 0, "pieces nobody can reach")


func _key(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 100.0), roundi(z * 100.0))


func _floor() -> ForestFloor:
	var out: ForestFloor = ForestFloor.new()
	_add(out)
	out.set_process(false)
	return out


func _fallen() -> FallenTrees:
	var out: FallenTrees = FallenTrees.new()
	_add(out)
	return out


func _add(node: Node) -> void:
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	_made.append(node)


func _pieces(floor_of: ForestFloor) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for cell: Node in floor_of.get_children():
		for child: Node in cell.get_children():
			out.append(child as MultiMeshInstance3D)
	return out


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ForestFloor.FOREST_DATA_PATH))
