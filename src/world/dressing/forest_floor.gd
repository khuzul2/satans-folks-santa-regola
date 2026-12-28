class_name ForestFloor
extends GroundLitter
## What lies and creeps on the floor of the woods: roots at the feet of the trees, beds of dead leaves, cones, moss and twigs, boughs that
## came down, brushwood (tools/forge/forest/floor.py), where tools/world/scatter_forest.py put them. Drawn as GroundLitter draws the
## village's straw and stones. Brushwood stays out of the lines on which a named stone is seen (LORE-1).

const FOREST_DATA_PATH: String = "res://content_src/world/out/forest_floor.json"
const FOREST_MESHES_PATH: String = "res://assets/forged/world/forest_floor.glb"
const FOREST_MATERIAL_PATH: String = "res://scenes/world/forest_floor.tres"
const TALL_MATERIAL_PATH: String = "res://scenes/world/forest_brush.tres"
const ROOTS_MATERIAL_PATH: String = "res://scenes/world/forest_roots.tres"
const OLD_ROOTS_MATERIAL_PATH: String = "res://scenes/world/forest_roots_old.tres"
const FOREST_CELL_M: float = 16.0
const TALL: Array[String] = ["thicket"]
const HIDES_M: float = 1.6


func _init() -> void:
	data_path = FOREST_DATA_PATH
	meshes_path = FOREST_MESHES_PATH
	cell_m = FOREST_CELL_M
	material_paths = {"": FOREST_MATERIAL_PATH, "boughs": TALL_MATERIAL_PATH, "thicket": TALL_MATERIAL_PATH, "roots": ROOTS_MATERIAL_PATH, "rootsold": OLD_ROOTS_MATERIAL_PATH}
	flat_kinds = ["bed"]


func _reach_of(t: GraphicsTuning) -> PackedFloat32Array:
	return t.forest_reach_m


func _load() -> bool:
	if not super._load():
		return false
	var clearings: Array[Vector4] = NamedStones.load_clearings()
	for cell: Vector2i in _items:
		var kept: Array = _items[cell].filter(func(item: Array) -> bool:
			return not _kinds[JsonUtil.to_int(item[0])].get_slice("_", 0) in TALL \
					or not NamedStones.cleared(clearings, Vector2(JsonUtil.to_float(item[1]), JsonUtil.to_float(item[2])), HIDES_M))
		placed -= _items[cell].size() - kept.size()
		_items[cell] = kept
	return true
