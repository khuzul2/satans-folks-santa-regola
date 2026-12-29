class_name VillageProps
extends RefCounted
## The forged things of the village (tools/forge/props) that stand in for the crude ones of the library kits and of make_dressing_props:
## barrels, crates, buckets, wood, sacks. Placing and collision stay as the kit's piece has them; only what one sees is another mesh.
## Used by the bake of the buildings (tools/world/bake_buildings.gd) and by DressingField.

const DIR: String = "res://assets/forged/props/village/%s.glb"
## End of the old piece's path (without .glb or .tscn) -> the forged thing.
const STANDS_IN: Dictionary[String, String] = {
	"_barrel-apples_unrigged": "barrel_apples",
	"_barrel_unrigged": "barrel",
	"_bucket-wooden-1_unrigged": "bucket",
	"_bucket-metal_unrigged": "bucket",
	"_stool_unrigged": "stool",
	"_crate-wooden_unrigged": "crate",
	"_farm-crate-apple_unrigged": "crate_apples",
	"_farm-crate-carrot_unrigged": "crate_roots",
	"_farm-crate-empty_unrigged": "crate_empty",
	"_vase-2_unrigged": "crock",
	"_vase-4_unrigged": "crock",
	"_pot-1_unrigged": "pot",
	"_bag_unrigged": "sack_one",
	"_market-stand-1_unrigged": "market_stall",
	"_stall-cart-empty_unrigged": "stall_cart",
	"_prop-wagon_unrigged": "wagon",
	"_hay-bale_unrigged": "hay_bundle",
	"village_well_unrigged": "well",
	"_rope-1_unrigged": "rope_coil",
	"_rope-2_unrigged": "rope_coil",
	"_rope-3_unrigged": "rope_coil",
	"/firewood_stack": "firewood_stack",
	"/firewood_stack_big": "firewood_stack_big",
	"/log_pile": "log_pile",
	"/woodshed": "woodshed",
	"/stump_1": "stump_1",
	"/stump_2": "stump_2",
	"/sacks": "sacks",
	"/sack_one": "sack_one",
	"/plank_stack": "plank_stack",
	"/boards_leaning": "boards_leaning",
	"/tool_spade": "tool_spade",
	"/inn_bucket": "bucket",
	"/cart_broken": "cart_broken",
	"/wheelbarrow": "wheelbarrow",
	"/hen_coop": "hen_coop",
	"/wattle_fence_a": "wattle_fence_a",
	"/wattle_fence_b": "wattle_fence_b",
	"/wattle_fence_broken": "wattle_fence_broken",
	"/wattle_fence_end": "wattle_fence_end",
	"/straw_heap": "straw_heap",
	"/straw_patch": "straw_patch",
	"/straw_clump": "straw_clump",
	"/pillory": "pillory",
	"/garden_bed": "garden_bed",
	"/cabbage_rows": "cabbage_rows",
	"/bean_poles": "bean_poles",
	"/nettles": "nettles",
	"/midden": "midden",
	"/laundry_line": "laundry_line",
	"/tool_rake": "tool_rake",
	"/tool_pitchfork": "tool_pitchfork",
	"/sign_inn": "sign_inn",
	"/sign_smith": "sign_smith",
	"/milestone": "milestone",
	"/coal_heap": "coal_heap",
	"/chamber_pot": "chamber_pot",
	"/crockery_shards": "crockery_shards",
	"/wall_pegs": "wall_pegs",
	"_bench_unrigged": "bench_long",
	"/stile": "stile",
	"/hanging_bundles": "herb_bundles",
	"/drying_rack": "drying_rack",
	"_prop-wooden-fence-single_unrigged": "rail_fence",
	"/straw_floor": "straw_patch",
	"_candle-1_unrigged": "candle_end",
	"/tallow_stub": "candle_end",
	"_candle-stick_unrigged": "candle_stick",
	"_candle-stick-triple_unrigged": "candle_triple",
	"_mug_unrigged": "tankard",
	"/inn_mug": "tankard",
	"_table-plate_unrigged": "trencher",
	"/inn_table_plate": "trencher",
	"_bottle-1_unrigged": "flask",
	"_potion-1_unrigged": "salve_jar",
	"_potion-2_unrigged": "drug_jar",
	"_small-bottles-1_unrigged": "phials",
	"_cauldron_unrigged": "cauldron",
	"_table-large_unrigged": "tavern_table",
	"_cabinet_unrigged": "tavern_cabinet",
	"_bookcase-2_unrigged": "tavern_shelves",
	"_workbench_unrigged": "work_table",
	"_crate-metal_unrigged": "strongbox",
	"_anvil_unrigged": "anvil_bare",
	"_chain-coil_unrigged": "chain_coil",
	"/rubble": "rubble",
}
## The same for the forest's dead wood and stones (tools/forge/forest), which wear the forest's own materials.
const FOREST: Dictionary[String, String] = {
	"_pebble-round-1_unrigged": "res://assets/forged/nature/forest-stone-1.glb",
	"_pebble-round-3_unrigged": "res://assets/forged/nature/forest-stone-1.glb",
	"_pebble-square-2_unrigged": "res://assets/forged/nature/forest-stone-1.glb",
	"_pebble-square-4_unrigged": "res://assets/forged/nature/forest-stone-1.glb",
	"/fallen_log_1": "res://assets/forged/nature/forest-log-1.glb",
	"/fallen_log_2": "res://assets/forged/nature/forest-log-2.glb",
	"/branch_pile": "res://assets/forged/nature/forest-branches-1.glb",
}
const TROUGH: String = "res://scenes/world/props/village_trough.tscn"      # the forged one with its water

static var _meshes: Dictionary[String, Mesh] = {}


## The scene to show for the piece at `path`: the forged thing's, or `path` itself where none stands in.
static func scene_for(path: String) -> String:
	var name: String = path.get_basename()
	if name.ends_with("/dressing/trough"):
		return TROUGH
	for end: String in STANDS_IN:
		if name.ends_with(end):
			return DIR % STANDS_IN[end]
	for end: String in FOREST:
		if name.ends_with(end):
			return FOREST[end]
	return path


## The forged mesh that stands in for the piece at `path`, null where there is none.
static func mesh_for(path: String) -> Mesh:
	var scene: String = scene_for(path)
	return null if scene == path else _mesh_in(scene)


## The forged thing called `thing`.
static func mesh_for_name(thing: String) -> Mesh:
	return _mesh_in(DIR % thing)


static func _mesh_in(scene: String) -> Mesh:
	if not _meshes.has(scene):
		var root: Node = (load(scene) as PackedScene).instantiate()
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			_meshes[scene] = (node as MeshInstance3D).mesh
		root.free()
	return _meshes[scene]
